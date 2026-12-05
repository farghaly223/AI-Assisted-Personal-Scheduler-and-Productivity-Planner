"""Edge cases on the real local PostgreSQL: adjacent windows, DST transitions, concurrency, volume."""

import threading
import time

import pytest

from tests.test_scheduler_api import (
    BASE, admin_sql, at, by_title, get, post, seed, span, task_body, window_range, z)


def add_window(api, weekday, start, end, timezone="UTC"):
    return post(api, BASE + "/availability-windows",
                {"weekday": weekday, "start_time": start, "end_time": end, "timezone": timezone})


def add_bulk_tasks(api, count):
    for weekday in range(7):
        add_window(api, weekday, "08:00:00", "20:00:00")
    admin_sql(api, "INSERT INTO public.tasks (user_id, title, task_type, estimated_duration_minutes, category, priority, deadline) "
                   "SELECT :user, 'Bulk ' || i, 'FLEXIBLE', 30, 'STUDY', 3, now() + interval '60 days' + i * interval '1 hour' "
                   "FROM generate_series(1, CAST(:count AS integer)) AS i", user=api.users[0], count=count)


def test_task_cannot_cross_two_adjacent_availability_windows(api):
    add_window(api, 0, "09:00:00", "12:00:00")
    add_window(api, 0, "12:00:00", "17:00:00")
    post(api, "/api/v1/tasks", task_body("Long task", 240))
    post(api, BASE + "/generate", window_range())
    items = by_title(get(api, BASE + "/current")["items"])
    assert span(items["Long task"]) == (at(12), at(16))


def weekly_event(first_date, start, end, weekday):
    return {"title": "Late lecture", "category": "STUDY", "recurrence_type": "WEEKLY",
            "recurrence_first_date": first_date, "recurrence_start_time": start, "recurrence_end_time": end,
            "recurrence_end_day_offset": 0, "recurrence_timezone": "Africa/Cairo", "weekday": weekday}


def test_weekly_event_on_a_dst_gap_day_does_not_break_generation(api):
    # Egypt: on Friday 2027-04-30 clocks jump from 00:00 to 01:00, so 00:30 does not exist that day.
    add_window(api, 4, "08:00:00", "16:00:00")
    post(api, "/api/v1/events", weekly_event("2027-04-16", "00:30:00", "02:30:00", 5))
    post(api, "/api/v1/tasks", task_body("Study", 60))
    post(api, BASE + "/generate", {"start": "2027-04-29T00:00:00Z", "end": "2027-05-01T00:00:00Z"})
    assert [i["title"] for i in get(api, BASE + "/current")["items"]] == ["Study"]


def test_weekly_event_on_a_dst_fold_day_does_not_break_generation(api):
    # Egypt: on Thursday 2027-10-28 clocks go back from 24:00 to 23:00, so 23:15 happens twice.
    add_window(api, 3, "08:00:00", "16:00:00")
    post(api, "/api/v1/events", weekly_event("2027-10-21", "23:15:00", "23:45:00", 4))
    post(api, "/api/v1/tasks", task_body("Study", 60))
    post(api, BASE + "/generate", {"start": "2027-10-28T00:00:00Z", "end": "2027-10-29T00:00:00Z"})
    assert [i["title"] for i in get(api, BASE + "/current")["items"]] == ["Study"]


def test_two_simultaneous_generates_create_exactly_one_schedule(api):
    seed(api)
    statuses = []

    def run():
        statuses.append(api.client.post(BASE + "/generate", json=window_range(), headers=api.headers).status_code)

    threads = [threading.Thread(target=run) for _ in range(2)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    assert sorted(statuses) == [201, 409]
    assert get(api, BASE + "/current")["version"]["version_number"] == 1


@pytest.mark.parametrize("count", [20, 60])
def test_generation_time_for_realistic_task_counts(api, count):
    add_bulk_tasks(api, count)
    started = time.perf_counter()
    created = post(api, BASE + "/generate", {"start": z(at(0)), "end": z(at(0, days=14))})
    elapsed = time.perf_counter() - started
    print(f"\nGENERATE {count} TASKS: {elapsed:.1f}s ({elapsed / count * 1000:.0f} ms per task)")
    assert created["statistics"]["scheduled_tasks"] == count and created["statistics"]["unscheduled_tasks"] == 0
    assert elapsed < 120


def test_more_than_the_planning_limit_defers_the_latest_deadlines(api):
    add_bulk_tasks(api, 70)
    created = post(api, BASE + "/generate", {"start": z(at(0)), "end": z(at(0, days=14))})
    assert created["statistics"]["scheduled_tasks"] == 60 and created["statistics"]["unscheduled_tasks"] == 10
    assert {u["reason_code"] for u in created["unscheduled"]} == {"PLANNING_LIMIT"}
    current = get(api, BASE + "/current")
    assert len([i for i in current["items"] if i["kind"] == "TASK"]) == 60
    assert len(current["unscheduled"]) == 10