"""Unit tests for Insights schedule load & structure analysis (read-only)."""

from __future__ import annotations

from datetime import date, timedelta
from types import SimpleNamespace
from uuid import uuid4

from app.services.analytics_service import (
    AnalyticsService,
    _MIN_SCHEDULE_RESOLVED,
    _bucket_label,
    _planned_start_minutes,
    _DAILY_LOAD_BUCKETS,
    _GAP_BUCKETS,
)


USER = str(uuid4())
TODAY = date.today()


class _Rows:
    def __init__(self, tables):
        self.tables = tables

    def table(self, name):
        rows = self.tables.get(name, [])

        class Query:
            def __getattr__(self, _name):
                return lambda *args, **kwargs: self

            def execute(self):
                return SimpleNamespace(data=rows)

        return Query()


def _task(
    *,
    day: date,
    start: str,
    duration: int,
    status: str = "success",
    task_id: str | None = None,
) -> dict:
    return {
        "id": task_id or str(uuid4()),
        "user_id": USER,
        "title": "Plan",
        "task_category": "Work",
        "task_status": status,
        "planned_date": day.isoformat(),
        "planned_start_time": start,
        "planned_duration_min": duration,
        "importance": 3,
    }


def test_planned_start_minutes_parses_common_formats():
    assert _planned_start_minutes("9:00 AM") == 9 * 60
    assert _planned_start_minutes("2:30 PM") == 14 * 60 + 30
    assert _planned_start_minutes("14:15") == 14 * 60 + 15
    assert _planned_start_minutes("not-a-time") is None


def test_bucket_label_edges():
    assert _bucket_label(0, _DAILY_LOAD_BUCKETS) == "Under 2h"
    assert _bucket_label(120, _DAILY_LOAD_BUCKETS) == "2–4h"
    assert _bucket_label(500, _DAILY_LOAD_BUCKETS) == "8h+"
    assert _bucket_label(10, _GAP_BUCKETS) == "Under 15 min"
    assert _bucket_label(90, _GAP_BUCKETS) == "1–2h"


def test_schedule_load_empty_period():
    result = AnalyticsService(_Rows({"tasks": []})).get_schedule_load_analysis(USER, "week")
    assert result["period"] == "week"
    assert result["available"] is False
    assert result["resolved_task_count"] == 0
    assert result["total_scheduled_minutes"] == 0
    assert result["total_completed_scheduled_minutes"] == 0
    assert result["suggestions"] == []
    assert result["reason"]
    assert all(b["sample_count"] == 0 for b in result["by_daily_planned_hours"])


def test_schedule_load_distinguishes_scheduled_vs_completed_and_geometry():
    day = TODAY
    # Day load = 60+60+30 = 150 → 2–4h bucket
    t1 = _task(day=day, start="9:00 AM", duration=60, status="success")
    t2 = _task(day=day, start="10:30 AM", duration=60, status="failed")  # 30 min gap after 10:00
    t3 = _task(day=day, start="1:00 PM", duration=30, status="success")  # after 11:30 → 90 min gap
    pending = _task(day=day, start="4:00 PM", duration=45, status="pending")

    result = AnalyticsService(
        _Rows({"tasks": [t1, t2, t3, pending]})
    ).get_schedule_load_analysis(USER, "week")

    assert result["total_scheduled_minutes"] == 195  # includes pending
    assert result["total_completed_scheduled_minutes"] == 90  # only successes' planned mins
    assert result["resolved_task_count"] == 3
    assert result["day_count"] == 1

    by_load = {b["label"]: b for b in result["by_daily_planned_hours"]}
    assert by_load["2–4h"]["sample_count"] == 3
    assert by_load["2–4h"]["success_rate"] == 66.7

    by_gap = {b["label"]: b for b in result["by_gap_minutes"]}
    assert by_gap["First of day"]["sample_count"] == 1
    assert by_gap["First of day"]["success_rate"] == 100.0
    # t1 ends 10:00, t2 starts 10:30 → 30 min gap lands in 30–60 (high exclusive buckets)
    assert by_gap["30–60 min"]["sample_count"] == 1
    assert by_gap["30–60 min"]["success_rate"] == 0.0
    assert by_gap["1–2h"]["sample_count"] == 1
    assert by_gap["1–2h"]["success_rate"] == 100.0

    by_pos = {b["label"]: b for b in result["by_task_position"]}
    assert by_pos["1st"]["success_rate"] == 100.0
    assert by_pos["2nd"]["success_rate"] == 0.0
    assert by_pos["3rd"]["success_rate"] == 100.0

    by_accum = {b["label"]: b for b in result["by_accumulated_minutes"]}
    assert by_accum["0 min before"]["sample_count"] == 1
    assert by_accum["1–60 min before"]["sample_count"] == 1  # 60 before t2
    assert by_accum["1–2h before"]["sample_count"] == 1  # 120 before t3


def test_schedule_load_suggestions_require_sufficient_history():
    # Only a few resolved tasks → charts fill, suggestions stay off.
    tasks = [
        _task(day=TODAY - timedelta(days=i), start="9:00 AM", duration=60, status="success")
        for i in range(4)
    ]
    result = AnalyticsService(_Rows({"tasks": tasks})).get_schedule_load_analysis(USER, "week")
    assert result["resolved_task_count"] == 4
    assert result["resolved_task_count"] < _MIN_SCHEDULE_RESOLVED
    assert result["available"] is False
    assert result["suggestions"] == []
    assert "Not enough" in (result["reason"] or "")


def test_schedule_load_suggestions_when_history_is_rich():
    tasks: list[dict] = []
    # 12 light mornings that succeed (60 min / day → Under 2h), first position.
    for i in range(12):
        tasks.append(
            _task(
                day=TODAY - timedelta(days=i),
                start="9:00 AM",
                duration=60,
                status="success",
            )
        )
    # 12 heavy days that mostly fail (6h scheduled), later position with tight gaps.
    for i in range(12):
        day = TODAY - timedelta(days=20 + i)
        tasks.append(_task(day=day, start="8:00 AM", duration=120, status="failed"))
        tasks.append(_task(day=day, start="10:00 AM", duration=120, status="failed"))  # 0 gap
        tasks.append(_task(day=day, start="12:00 PM", duration=120, status="success"))

    result = AnalyticsService(_Rows({"tasks": tasks})).get_schedule_load_analysis(USER, "3months")
    assert result["resolved_task_count"] >= _MIN_SCHEDULE_RESOLVED
    assert result["available"] is True
    kinds = {s["kind"] for s in result["suggestions"]}
    assert "daily_workload" in kinds
    assert "scheduling_buffer" in kinds
    assert "task_position" in kinds
    workload = next(s for s in result["suggestions"] if s["kind"] == "daily_workload")
    assert workload["value_label"] == "Under 2h"


def test_schedule_load_route_requires_auth(client):
    response = client.get("/analytics/schedule-load?period=week")
    assert response.status_code == 401
