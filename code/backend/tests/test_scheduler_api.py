"""Integration tests for the Scheduler API on a real (disposable, local) PostgreSQL with the 0003 triggers."""

from datetime import datetime, timedelta, timezone
from uuid import UUID

import sqlalchemy as sa

BASE = "/api/v1/scheduler"


def monday():
    """A Monday at least a week ahead, so nothing is clipped by 'now'."""
    today = datetime.now(timezone.utc).date()
    return today + timedelta(days=(7 - today.weekday()) % 7 + 7)


def at(hour, minute=0, days=0):
    day = monday() + timedelta(days=days)
    return datetime(day.year, day.month, day.day, hour, minute, tzinfo=timezone.utc)


def z(value):
    return value.isoformat().replace("+00:00", "Z")


def when(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


def window_range():
    return {"start": z(at(0)), "end": z(at(0, days=1))}


def call(api, method, path, body=None, expect=200, headers=None, params=None):
    response = api.client.request(method, path, json=body, params=params, headers=headers or api.headers)
    assert response.status_code == expect, f"{method} {path} -> {response.status_code}: {response.text}"
    return response.json() if response.content else None


def get(api, path, **kwargs):
    return call(api, "GET", path, **kwargs)


def post(api, path, body, expect=201, **kwargs):
    return call(api, "POST", path, body, expect=expect, **kwargs)


def by_title(items):
    return {item["title"]: item for item in items}


def span(item):
    return when(item["start_at"]), when(item["end_at"])


def task_body(title, minutes, **extra):
    return {"title": title, "task_type": "FLEXIBLE", "estimated_duration_minutes": minutes,
            "category": "STUDY", "priority": 3} | extra


def admin_sql(api, statement, **params):
    with api.database.admin.begin() as connection:
        connection.execute(sa.text(statement), params)


def seed(api, *, weekly=False, flexible=True):
    """Monday availability 09-17 UTC, a lecture 11-13, a fixed meeting 15-16, and optionally Task A (2h) and B (1h)."""
    ids = {}
    post(api, BASE + "/availability-windows", {"weekday": 0, "start_time": "09:00:00", "end_time": "17:00:00", "timezone": "UTC"})
    if weekly:  # 13:00-15:00 in Cairo (UTC+2 in winter) is 11:00-13:00 UTC
        event = post(api, "/api/v1/events", {
            "title": "Lecture", "category": "STUDY", "recurrence_type": "WEEKLY",
            "recurrence_first_date": monday().isoformat(), "recurrence_start_time": "13:00:00",
            "recurrence_end_time": "15:00:00", "recurrence_end_day_offset": 0,
            "recurrence_timezone": "Africa/Cairo", "weekday": 1})
    else:
        event = post(api, "/api/v1/events", {"title": "Lecture", "category": "STUDY",
                                             "start_at": z(at(11)), "end_at": z(at(13))})
    ids["lecture"] = event["event_id"]
    fixed = post(api, "/api/v1/tasks", {"title": "Fixed meeting", "task_type": "FIXED", "estimated_duration_minutes": 60,
                                        "category": "MEETING", "priority": 3,
                                        "fixed_start_at": z(at(15)), "fixed_end_at": z(at(16))})
    ids["fixed"] = fixed["task_id"]
    if flexible:
        ids["a"] = post(api, "/api/v1/tasks", task_body("Task A", 120))["task_id"]
        ids["b"] = post(api, "/api/v1/tasks", task_body("Task B", 60))["task_id"]
    return ids


def test_availability_endpoint_subtracts_commitments(api):
    seed(api, flexible=False)
    data = get(api, BASE + "/availability", params=window_range())
    assert [(when(s["start_at"]), when(s["end_at"])) for s in data["slots"]] == [
        (at(9), at(11)), (at(13), at(15)), (at(16), at(17))]
    assert data["total_available_minutes"] == 300


def test_availability_totals_count_overlapping_minutes_once(api):
    for start, end in (("09:00:00", "12:00:00"), ("10:00:00", "13:00:00")):
        post(api, BASE + "/availability-windows", {
            "weekday": 0, "start_time": start, "end_time": end, "timezone": "UTC",
        })
    result = get(api, BASE + "/availability", params=window_range())
    assert result["total_available_minutes"] == 240
    preview = post(api, BASE + "/generate/preview", window_range(), expect=200)
    assert preview["statistics"]["available_minutes"] == 240
    assert preview["statistics"]["unused_minutes"] == 240


def test_preview_builds_a_schedule_and_saves_nothing(api):
    seed(api)
    preview = post(api, BASE + "/generate/preview", window_range(), expect=200)
    assert preview["is_publishable"] is True and preview["issues"] == []
    assert [i["title"] for i in preview["items"]] == ["Task A", "Lecture", "Task B", "Fixed meeting"]
    assert api.client.get(BASE + "/current", headers=api.headers).status_code == 404


def test_generate_then_read_current_daily_weekly_and_statistics(api):
    seed(api)
    created = post(api, BASE + "/generate", window_range())
    assert created["version_number"] == 1 and created["status"] == "PUBLISHED"
    current = get(api, BASE + "/current")
    assert current["version"]["origin"] == "GENERATED" and current["unscheduled"] == []
    items = by_title(current["items"])
    assert set(items) == {"Task A", "Lecture", "Task B", "Fixed meeting"}
    assert span(items["Task A"]) == (at(9), at(11))
    assert span(items["Task B"]) == (at(13), at(14))
    assert items["Lecture"]["is_locked"] and items["Fixed meeting"]["is_locked"] and not items["Task A"]["is_locked"]
    daily = get(api, BASE + "/daily", params={"date": monday().isoformat()})
    assert len(daily["items"]) == 4 and daily["timezone"] == "UTC"
    weekly = get(api, BASE + "/weekly", params={"week_start": monday().isoformat()})
    assert [len(day["items"]) for day in weekly["days"]] == [4, 0, 0, 0, 0, 0, 0]
    stats = get(api, BASE + "/statistics")
    assert (stats["scheduled_tasks"], stats["unscheduled_tasks"], stats["total_scheduled_minutes"],
            stats["committed_minutes"], stats["available_minutes"], stats["unused_minutes"]) == (2, 0, 180, 180, 480, 120)


def test_weekly_event_in_another_timezone_is_expanded_and_saved(api):
    seed(api, weekly=True)
    post(api, BASE + "/generate", window_range())
    items = by_title(get(api, BASE + "/current")["items"])
    assert span(items["Lecture"]) == (at(11), at(13))
    assert items["Lecture"]["event_occurrence_date"] == monday().isoformat()
    conflicts = get(api, BASE + "/conflicts")
    assert conflicts["has_blocking"] is False and conflicts["issues"] == []


def test_regenerate_needs_a_schedule_and_generate_works_only_once(api):
    seed(api)
    call(api, "POST", BASE + "/regenerate", window_range(), expect=409)
    for path in ("/current", "/conflicts", "/statistics"):
        assert api.client.get(BASE + path, headers=api.headers).status_code == 404
    post(api, BASE + "/generate", window_range())
    call(api, "POST", BASE + "/generate", window_range(), expect=409)


def test_task_that_cannot_fit_is_listed_as_unscheduled(api):
    seed(api, flexible=False)
    post(api, "/api/v1/tasks", task_body("Huge task", 600))
    post(api, "/api/v1/tasks", task_body("Small task", 30))
    post(api, BASE + "/generate", window_range())
    current = get(api, BASE + "/current")
    assert [(u["title"], u["reason_code"]) for u in current["unscheduled"]] == [("Huge task", "NO_SLOT_LONG_ENOUGH")]
    assert "Small task" in by_title(current["items"])


def test_splittable_task_is_saved_as_two_sessions(api):
    seed(api, flexible=False)
    task_id = post(api, "/api/v1/tasks", task_body("Split task", 150))["task_id"]
    admin_sql(api, "INSERT INTO public.task_requirements (task_id, user_id, can_split, minimum_session_minutes) "
                   "VALUES (:task, :user, true, 30)", task=UUID(task_id), user=api.users[0])
    post(api, BASE + "/generate", window_range())
    sessions = sorted(span(i) for i in get(api, BASE + "/current")["items"] if i["title"] == "Split task")
    assert sessions == [(at(9), at(11)), (at(13), at(13, 30))]
    assert get(api, BASE + "/current")["unscheduled"] == []


def test_overlapping_commitments_block_generation(api):
    seed(api)
    post(api, "/api/v1/events", {"title": "Clashing lecture", "category": "STUDY",
                                 "start_at": z(at(12)), "end_at": z(at(14))})
    preview = post(api, BASE + "/generate/preview", window_range(), expect=200)
    assert preview["is_publishable"] is False and preview["statistics"]["conflicts_count"] >= 1
    blocked = api.client.post(BASE + "/generate", json=window_range(), headers=api.headers)
    assert blocked.status_code == 409 and "blocking conflict" in blocked.json()["error"]["message"]


def test_manual_edits_then_regenerate_keep_locked_placements(api):
    seed(api)
    post(api, BASE + "/generate", window_range())
    items = by_title(get(api, BASE + "/current")["items"])

    moved = call(api, "PATCH", BASE + "/items/" + items["Task B"]["id"],
                 {"start_at": z(at(16)), "explanation": "Prefer the late slot"})
    assert moved["version"]["version_number"] == 2 and moved["version"]["origin"] == "MANUAL"
    items = by_title(moved["items"])
    assert span(items["Task B"]) == (at(16), at(17))

    locked = call(api, "POST", BASE + f"/items/{items['Task A']['id']}/lock", {"explanation": "Keep the morning"})
    assert locked["version"]["version_number"] == 3
    items = by_title(locked["items"])
    assert items["Task A"]["is_locked"] is True

    call(api, "POST", BASE + f"/items/{items['Lecture']['id']}/lock", {"explanation": "x"}, expect=422)
    call(api, "PATCH", BASE + "/items/" + items["Task A"]["id"],
         {"start_at": z(at(13)), "explanation": "x"}, expect=422)  # locked items cannot move

    post(api, "/api/v1/tasks", task_body("Task C", 30))
    regenerated = post(api, BASE + "/regenerate", window_range())
    assert regenerated["version_number"] == 4
    items = by_title(get(api, BASE + "/current")["items"])
    assert set(items) == {"Task A", "Task B", "Task C", "Lecture", "Fixed meeting"}
    assert items["Task A"]["is_locked"] and span(items["Task A"]) == (at(9), at(11))

    unlocked = call(api, "POST", BASE + f"/items/{items['Task A']['id']}/unlock", {"explanation": "Free it again"})
    assert unlocked["version"]["version_number"] == 5
    assert by_title(unlocked["items"])["Task A"]["is_locked"] is False


def test_completed_task_keeps_its_placement_on_regenerate(api):
    ids = seed(api)
    post(api, BASE + "/generate", window_range())
    admin_sql(api, "INSERT INTO public.task_outcomes (user_id, task_id, outcome, occurred_at, client_key) "
                   "VALUES (:user, :task, 'COMPLETED', now(), gen_random_uuid())",
              user=api.users[0], task=UUID(ids["a"]))
    post(api, BASE + "/regenerate", window_range())
    items = get(api, BASE + "/current")["items"]
    task_a = [i for i in items if i["title"] == "Task A"]
    assert len(task_a) == 1 and span(task_a[0]) == (at(9), at(11))
    assert len(items) == 4


def test_conflicts_report_changes_made_after_generation(api):
    seed(api)
    post(api, BASE + "/generate", window_range())
    clean = get(api, BASE + "/conflicts")
    assert clean["has_blocking"] is False and clean["issues"] == []
    post(api, "/api/v1/events", {"title": "Surprise meeting", "category": "MEETING",
                                 "start_at": z(at(13, 30)), "end_at": z(at(14, 30))})
    found = get(api, BASE + "/conflicts")
    assert found["has_blocking"] is True
    assert {"OVERLAPS_COMMITMENT", "NEW_COMMITMENT"} <= {i["code"] for i in found["issues"]}


def test_validate_checks_proposals_against_real_commitments(api):
    ids = seed(api)
    ok = post(api, BASE + "/validate", {"items": [{"kind": "TASK", "task_id": ids["a"],
                                                    "start_at": z(at(9)), "end_at": z(at(10))}]}, expect=200)
    assert ok == {"is_valid": True, "issues": []}
    bad = post(api, BASE + "/validate", {"items": [
        {"kind": "TASK", "task_id": ids["a"], "start_at": z(at(11, 30)), "end_at": z(at(12, 30))},
        {"kind": "TASK", "task_id": ids["fixed"], "start_at": z(at(16)), "end_at": z(at(17))}]}, expect=200)
    found = {(i["item_index"], i["code"]) for i in bad["issues"]}
    assert bad["is_valid"] is False
    assert (0, "OVERLAPS_COMMITMENT") in found and (1, "FIXED_TASK_MOVED") in found


def test_validate_rejects_a_placement_outside_a_hard_window(api):
    post(api, BASE + "/availability-windows", {
        "weekday": 0, "start_time": "09:00:00", "end_time": "12:00:00", "timezone": "UTC",
    })
    task = post(api, "/api/v1/tasks", task_body("Hard availability", 60))
    invalid = post(api, BASE + "/validate", {"items": [{
        "kind": "TASK", "task_id": task["task_id"], "start_at": z(at(13)), "end_at": z(at(14)),
    }]}, expect=200)
    assert invalid["is_valid"] is False
    assert [(issue["severity"], issue["code"]) for issue in invalid["issues"]] == [
        ("ERROR", "OUTSIDE_AVAILABILITY"),
    ]
    post(api, BASE + "/generate", window_range())
    item_id = get(api, BASE + "/current")["items"][0]["id"]
    call(api, "PATCH", BASE + f"/items/{item_id}", {"start_at": z(at(13)), "explanation": "Move outside window"}, expect=409)


def test_availability_windows_crud_and_validation(api):
    created = post(api, BASE + "/availability-windows",
                   {"weekday": 2, "start_time": "10:00:00", "end_time": "14:00:00", "timezone": "Africa/Cairo"})
    path = BASE + "/availability-windows/" + created["id"]
    assert [w["id"] for w in get(api, BASE + "/availability-windows")["items"]] == [created["id"]]
    assert call(api, "PATCH", path, {"end_time": "18:00:00"})["end_time"] == "18:00:00"
    call(api, "PATCH", path, {"start_time": "18:00:00"}, expect=422)  # start == end after merge
    post(api, BASE + "/availability-windows",
         {"weekday": 7, "start_time": "09:00:00", "end_time": "10:00:00", "timezone": "UTC"}, expect=422)
    call(api, "DELETE", path, expect=204)
    assert api.client.get(path, headers=api.headers).status_code == 404


def test_other_users_see_and_change_nothing(api):
    seed(api)
    post(api, BASE + "/generate", window_range())
    mine = by_title(get(api, BASE + "/current")["items"])
    other = {"Authorization": "Bearer " + api.signer.token(api.users[1])}
    assert api.client.get(BASE + "/current", headers=other).status_code == 404
    assert api.client.get(BASE + "/daily", params={"date": monday().isoformat()}, headers=other).json()["items"] == []
    assert api.client.get(BASE + "/availability-windows", headers=other).json()["items"] == []
    assert api.client.patch(BASE + "/items/" + mine["Task A"]["id"], headers=other,
                            json={"start_at": z(at(13)), "explanation": "x"}).status_code == 404
    assert api.client.post(BASE + "/generate/preview", json=window_range(), headers=other).json()["items"] == []
