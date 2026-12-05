from datetime import date, datetime, time, timezone
from types import SimpleNamespace
from uuid import uuid4
from zoneinfo import ZoneInfo

from app.modules.scheduler.algorithms.busy_calculator import calculate_busy_blocks
from app.modules.scheduler.algorithms.time_intervals import resolve_local_time

CAIRO = ZoneInfo("Africa/Cairo")


def test_missing_and_repeated_local_times_are_detected():
    assert resolve_local_time(date(2027, 4, 30), time(0, 30), CAIRO) is None    # spring-forward gap
    assert resolve_local_time(date(2027, 10, 28), time(23, 30), CAIRO) is None  # fall-back repeat


def test_normal_local_times_resolve_with_the_right_offset():
    assert resolve_local_time(date(2027, 4, 30), time(12, 0), CAIRO) == datetime(2027, 4, 30, 9, 0, tzinfo=timezone.utc)
    assert resolve_local_time(date(2027, 10, 29), time(12, 0), CAIRO) == datetime(2027, 10, 29, 10, 0, tzinfo=timezone.utc)


def test_weekly_occurrence_inside_a_dst_change_is_skipped():
    event = SimpleNamespace(event_id=uuid4(), recurrence_type="WEEKLY", start_at=None, end_at=None,
                            recurrence_first_date=date(2027, 4, 16), recurrence_until_date=None,
                            recurrence_start_time=time(0, 30), recurrence_end_time=time(2, 30),
                            recurrence_end_day_offset=0, recurrence_timezone="Africa/Cairo")
    blocks = calculate_busy_blocks([event], [], datetime(2027, 4, 22, tzinfo=timezone.utc),
                                   datetime(2027, 5, 1, tzinfo=timezone.utc))
    assert [b.occurrence_date for b in blocks] == [date(2027, 4, 23)]  # 30 April does not exist at 00:30