"""Unit tests for Insights category performance aggregation (read-only)."""

from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import uuid4

import pytest

from app.services.analytics_service import (
    AnalyticsService,
    _actual_duration_minutes,
    _rate,
    _task_was_started,
)


USER = str(uuid4())
TODAY = date.today()


class _Rows:
    """Minimal query stub: filters are accepted; execute() returns the table rows."""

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


def _iso(hours_ago: float = 0) -> str:
    return (datetime.now(timezone.utc) - timedelta(hours=hours_ago)).isoformat()


def _task(
    *,
    category: str = "Study",
    status: str = "success",
    importance: int = 3,
    planned: int = 60,
    task_id: str | None = None,
    planned_date: str | None = None,
) -> dict:
    return {
        "id": task_id or str(uuid4()),
        "user_id": USER,
        "title": f"{category} plan",
        "task_category": category,
        "task_status": status,
        "importance": importance,
        "planned_duration_min": planned,
        "planned_date": planned_date or TODAY.isoformat(),
        "planned_start_time": "9:00 AM",
    }


def _exec(
    task_id: str,
    *,
    task_status: str = "success",
    outcome_status: str | None = "completed",
    active_minutes: int | None = None,
    actual_start: str | None = None,
    actual_end: str | None = None,
    stopped_early: bool = False,
) -> dict:
    return {
        "id": str(uuid4()),
        "task_id": task_id,
        "user_id": USER,
        "task_status": task_status,
        "outcome_status": outcome_status,
        "active_minutes": active_minutes,
        "actual_start_time": actual_start,
        "actual_end_time": actual_end,
        "stopped_early": stopped_early,
        "created_at": _iso(),
    }


def test_rate_handles_empty_denominator():
    assert _rate(0, 0) is None
    assert _rate(1, 2) == 50.0


def test_actual_duration_prefers_active_minutes():
    assert _actual_duration_minutes({"active_minutes": 42}) == 42.0
    assert _actual_duration_minutes({"active_minutes": 0}) is None
    assert _actual_duration_minutes({"active_minutes": None}) is None


def test_actual_duration_falls_back_to_start_end():
    start = datetime(2026, 1, 1, 10, 0, tzinfo=timezone.utc)
    end = datetime(2026, 1, 1, 10, 45, tzinfo=timezone.utc)
    assert (
        _actual_duration_minutes(
            {
                "active_minutes": None,
                "actual_start_time": start.isoformat(),
                "actual_end_time": end.isoformat(),
            }
        )
        == 45.0
    )
    assert (
        _actual_duration_minutes(
            {
                "active_minutes": None,
                "actual_start_time": start.isoformat(),
                "actual_end_time": None,
            }
        )
        is None
    )


@pytest.mark.parametrize(
    ("execution", "expected"),
    [
        (None, None),
        ({"outcome_status": "not_started", "task_status": "failed"}, False),
        ({"outcome_status": "completed", "task_status": "success"}, True),
        ({"outcome_status": "partial", "task_status": "failed"}, True),
        ({"outcome_status": "abandoned", "task_status": "failed"}, True),
        ({"outcome_status": None, "task_status": "success"}, True),
        ({"outcome_status": None, "task_status": "failed", "active_minutes": 10}, True),
        ({"outcome_status": None, "task_status": "failed"}, None),
    ],
)
def test_task_was_started(execution, expected):
    assert _task_was_started(execution) is expected


def test_category_performance_aggregates_metrics():
    study_ok = _task(category="Study", status="success", importance=5, planned=60)
    study_miss = _task(category="Study", status="failed", importance=2, planned=30)
    work_ok = _task(category="Work", status="success", importance=4, planned=40)
    work_pending = _task(category="Work", status="pending", importance=3, planned=20)

    execs = [
        _exec(study_ok["id"], active_minutes=75),  # +15 error
        _exec(
            study_miss["id"],
            task_status="failed",
            outcome_status="not_started",
            active_minutes=0,
        ),
        _exec(
            work_ok["id"],
            active_minutes=None,
            actual_start=_iso(2),
            actual_end=_iso(1.5),  # 30 min actual → −10 vs planned 40
        ),
    ]

    result = AnalyticsService(
        _Rows({"tasks": [study_ok, study_miss, work_ok, work_pending], "executions": execs})
    ).get_category_performance(USER, "week")

    assert result["period"] == "week"
    by_cat = {row["category"]: row for row in result["categories"]}

    study = by_cat["Study"]
    assert study["total_tasks"] == 2
    assert study["resolved_count"] == 2
    assert study["success_rate"] == 50.0
    assert study["start_rate"] == 50.0  # 1 started, 1 not_started
    assert study["avg_duration_error_min"] == 15.0
    assert study["duration_error_sample_count"] == 1
    assert study["high_priority_success_rate"] == 100.0
    assert study["high_priority_count"] == 1

    work = by_cat["Work"]
    assert work["total_tasks"] == 2
    assert work["success_rate"] == 100.0  # 1 resolved success; pending excluded
    assert work["start_rate"] == 100.0
    assert work["avg_duration_error_min"] == -10.0
    assert work["high_priority_success_rate"] == 100.0


def test_category_performance_nulls_when_samples_missing():
    pending = _task(category="Other", status="pending")
    failed_unknown = _task(category="Other", status="failed", importance=1)
    # Legacy failed execution with no start evidence → start_rate unknown for that row;
    # only one known start sample from... none. And no completed duration samples.
    execs = [
        _exec(
            failed_unknown["id"],
            task_status="failed",
            outcome_status=None,
            active_minutes=None,
            actual_start=None,
            actual_end=None,
        )
    ]

    result = AnalyticsService(
        _Rows({"tasks": [pending, failed_unknown], "executions": execs})
    ).get_category_performance(USER, "week")

    row = result["categories"][0]
    assert row["category"] == "Other"
    assert row["total_tasks"] == 2
    assert row["success_rate"] == 0.0  # 0/1 resolved
    assert row["start_rate"] is None
    assert row["avg_duration_error_min"] is None
    assert row["high_priority_success_rate"] is None
    assert row["duration_error_sample_count"] == 0


def test_category_performance_empty_period():
    result = AnalyticsService(_Rows({"tasks": [], "executions": []})).get_category_performance(
        USER, "month"
    )
    assert result == {"period": "month", "categories": []}


def test_category_performance_uses_latest_finished_execution():
    task = _task(category="Fitness/Health", status="success", planned=50)
    older = _exec(task["id"], active_minutes=20)
    older["created_at"] = _iso(10)
    newer = _exec(task["id"], active_minutes=65)
    newer["created_at"] = _iso(1)

    result = AnalyticsService(
        _Rows({"tasks": [task], "executions": [older, newer]})
    ).get_category_performance(USER, "week")

    row = result["categories"][0]
    assert row["avg_duration_error_min"] == 15.0  # 65 − 50 from the newer execution
    assert row["duration_error_sample_count"] == 1


def test_category_performance_route_requires_auth(client):
    response = client.get("/analytics/category-performance?period=week")
    assert response.status_code == 401
