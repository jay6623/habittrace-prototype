from __future__ import annotations

from datetime import UTC, datetime

import pytest
from pydantic import ValidationError

from app.dependencies.ai_services import get_time_preview_service
from app.schemas.time_preview import TimePreviewCreate, TimePreviewResponse
from app.services.time_preview_service import TimePreviewService

from .conftest import USER_ID


class Tasks:
    def __init__(self, rows=None):
        self.rows = rows or []
        self.reads = []

    def list_for_user(self, user_id, date_filter):
        self.reads.append((user_id, date_filter))
        return [row for row in self.rows if row["planned_date"] == date_filter]


class Model:
    is_ready = True

    def __init__(self):
        self.calls = []

    def predict_many(self, plans):
        self.calls.append(plans)
        return [
            {"success_probability": 0.9 if "T11:" in p["planned_start"] else 0.6} for p in plans
        ]


class Personalization:
    def build_profile(self, user_id):
        assert user_id == USER_ID
        return object()

    def apply(self, base, plan, profile):
        return {**base, "personalization": {"applied": True, "sample_count": 12}}


class Calendar:
    def list_busy_events(self, user_id, start, end):
        assert user_id == str(USER_ID)
        return []


def body(**overrides):
    return TimePreviewCreate.model_validate(
        {
            "title": "Read a chapter",
            "category": "Study",
            "duration_minutes": 30,
            "earliest_start": "2099-01-05T09:00:00+00:00",
            "latest_end": "2099-01-05T12:00:00+00:00",
            "slot_interval_minutes": 15,
            **overrides,
        }
    )


def test_empty_schedule_previews_without_a_saved_task_and_batches_model():
    tasks, model = Tasks(), Model()
    response = TimePreviewResponse.model_validate(
        TimePreviewService(tasks, model, Personalization(), Calendar()).preview(USER_ID, body())
    )
    assert len(response.candidates) == 8
    assert response.candidates[0].start.hour == 11
    assert response.candidates[0].personalized is True
    assert len(model.calls) == 1
    assert model.calls[0][0]["daily_planned_minutes"] == 30
    assert tasks.reads == [(str(USER_ID), "2099-01-04"), (str(USER_ID), "2099-01-05")]
    assert not response.warnings


def test_existing_and_overnight_tasks_keep_fifteen_minute_buffer():
    tasks = Tasks(
        [
            {
                "planned_date": "2099-01-04",
                "planned_start_time": "11:00 PM",
                "planned_duration_min": 660,
                "task_status": "pending",
            },
            {
                "planned_date": "2099-01-05",
                "planned_start_time": "11:00 AM",
                "planned_duration_min": 30,
                "task_status": "pending",
            },
        ]
    )
    result = TimePreviewService(tasks, Model(), Personalization(), Calendar()).preview(
        USER_ID, body()
    )
    starts = {str(c["start"])[11:16] for c in result["candidates"]}
    assert starts == {"10:15"}


def test_external_events_and_calendar_failure_are_explicit():
    class BusyCalendar(Calendar):
        def list_busy_events(self, *args):
            return [{"start": "2099-01-05T08:00:00Z", "end": "2099-01-05T12:00:00Z"}]

    assert (
        TimePreviewService(Tasks(), Model(), Personalization(), BusyCalendar()).preview(
            USER_ID, body()
        )["candidates"]
        == []
    )

    class BrokenCalendar(Calendar):
        def list_busy_events(self, *args):
            raise RuntimeError("Unavailable")

    result = TimePreviewService(Tasks(), Model(), Personalization(), BrokenCalendar()).preview(
        USER_ID, body()
    )
    assert result["candidates"]
    assert "Google Calendar" in result["warnings"][0]


def test_no_model_still_returns_free_times_without_inventing_scores():
    model = Model()
    model.is_ready = False
    result = TimePreviewService(Tasks(), model, Personalization(), Calendar()).preview(
        USER_ID, body()
    )
    assert result["candidates"][0]["start"] == "2099-01-05T09:00:00+00:00"
    assert all(c["success_probability"] is None for c in result["candidates"])
    assert "AI ranking" in result["warnings"][0]
    assert model.calls == []


def test_past_times_and_too_long_plans_are_not_offered():
    service = TimePreviewService(Tasks(), Model(), Personalization(), Calendar())
    result = service.preview(USER_ID, body(), now=datetime(2099, 1, 5, 11, 5, tzinfo=UTC))
    assert all(str(c["start"])[11:16] >= "11:15" for c in result["candidates"])
    assert not service.preview(USER_ID, body(duration_minutes=240))["candidates"]
    assert not service.preview(USER_ID, body(), now=datetime(2099, 1, 6, tzinfo=UTC))["candidates"]


def test_dst_search_uses_real_instants():
    result = TimePreviewService(Tasks(), Model(), Personalization(), Calendar()).preview(
        USER_ID,
        body(
            earliest_start="2026-03-08T01:00:00-07:00",
            latest_end="2026-03-08T04:00:00-06:00",
            timezone_name="America/Denver",
        ),
        now=datetime(2026, 3, 7, tzinfo=UTC),
    )
    assert all(str(c["start"])[11:13] != "02" for c in result["candidates"])
    for candidate in result["candidates"]:
        start, end = (
            datetime.fromisoformat(candidate["start"]),
            datetime.fromisoformat(candidate["end"]),
        )
        assert (end - start).total_seconds() == 30 * 60


def test_request_validation_rejects_invalid_window_and_fields():
    for values in (
        {"duration_minutes": 0},
        {"title": "  "},
        {"timezone_name": "bad/tz"},
        {"latest_end": "2099-01-04T12:00:00Z"},
        {"latest_end": "2099-01-06T12:00:00Z"},
    ):
        with pytest.raises(ValidationError):
            body(**values)


def test_preview_features_are_compatible_with_the_real_v2_model():
    from app.services.ai_v2_ml_service import AIV2MLService

    model = AIV2MLService()
    model.load()
    result = TimePreviewService(Tasks(), model, Personalization(), Calendar()).preview(
        USER_ID, body()
    )
    assert result["candidates"]
    assert not result["warnings"]
    assert all(0 <= c["success_probability"] <= 1 for c in result["candidates"])


def test_preview_route_uses_verified_user_without_plan_id(authenticated_client):
    class Service:
        def preview(self, user_id, request):
            assert user_id == USER_ID
            assert request.title == "Read a chapter"
            return {"candidates": [], "warnings": []}

    from app.main import app

    app.dependency_overrides[get_time_preview_service] = lambda: Service()
    response = authenticated_client.post(
        "/api/v2/ai/time-recommendations/preview", json=body().model_dump(mode="json")
    )
    assert response.status_code == 200
    assert response.json() == {"candidates": [], "warnings": []}


def test_preview_requires_authentication(client):
    response = client.post(
        "/api/v2/ai/time-recommendations/preview", json=body().model_dump(mode="json")
    )
    assert response.status_code == 401
