"""Generate unsaved candidates without inserting tasks, AI snapshots, or predictions."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from math import ceil
from uuid import UUID

from ..schemas.ai_prediction import AIPredictRequest, prediction_payload
from ..schemas.time_preview import TimePreviewCreate
from ..utils.timezone import as_local, get_timezone
from .ai_time_recommendation_service import AITimeRecommendationService
from .ai_v2_ml_service import AIV2MLService
from .google_calendar_service import GoogleCalendarService
from .personalization_service import PersonalizationService
from .task_service import TaskService

UTC = timezone.utc


class TimePreviewService:
    def __init__(
        self,
        tasks: TaskService,
        model: AIV2MLService,
        personalization: PersonalizationService,
        calendar: GoogleCalendarService,
    ) -> None:
        self.tasks = tasks
        self.model = model
        self.personalization = personalization
        self.calendar = calendar

    def preview(
        self, user_id: UUID, body: TimePreviewCreate, *, now: datetime | None = None
    ) -> dict:
        now = now or datetime.now(UTC)
        day = as_local(body.earliest_start, body.timezone_name).date()
        tz = get_timezone(body.timezone_name)
        warnings: list[str] = []
        schedule: list[dict] = []
        # Include the previous date so an overnight plan can block the morning.
        for date_filter in (day - timedelta(days=1), day):
            for task in self.tasks.list_for_user(str(user_id), date_filter.isoformat()):
                if task.get("task_status") == "failed":
                    continue
                clock = str(task["planned_start_time"]).strip().upper()
                for pattern in ("%H:%M:%S", "%H:%M", "%I:%M %p", "%I:%M%p"):
                    try:
                        parsed = datetime.strptime(clock, pattern).time()
                        break
                    except ValueError:
                        continue
                else:
                    raise ValueError("An existing plan has an invalid start time")
                start = datetime.combine(date_filter, parsed, tzinfo=tz).astimezone(UTC)
                schedule.append(
                    {
                        "planned_start": start.isoformat(),
                        "planned_duration_minutes": int(task["planned_duration_min"]),
                    }
                )
        busy = list(schedule)
        try:
            for event in self.calendar.list_busy_events(
                str(user_id), body.earliest_start, body.latest_end
            ):
                start = datetime.fromisoformat(str(event["start"]).replace("Z", "+00:00"))
                end = datetime.fromisoformat(str(event["end"]).replace("Z", "+00:00"))
                busy.append(
                    {
                        "planned_start": start.isoformat(),
                        "planned_duration_minutes": ceil((end - start).total_seconds() / 60),
                    }
                )
        except Exception:
            warnings.append(
                "Google Calendar could not be checked. Review external events before saving."
            )

        plans: list[dict] = []
        candidates: list[dict] = []
        # Walk UTC instants to avoid inventing local times during DST transitions.
        current = body.earliest_start.astimezone(UTC)
        end = body.latest_end.astimezone(UTC)
        duration = timedelta(minutes=body.duration_minutes)
        while current + duration <= end:
            # A task stores a local clock without a fold marker. Do not offer the
            # second occurrence of an ambiguous fall-back time that it cannot preserve.
            if (
                current.astimezone(tz).fold == 0
                and current > now
                and not AITimeRecommendationService._conflicts(
                    current, current + duration, busy, body.minimum_buffer_minutes
                )
            ):
                local_start = current.astimezone(tz)
                plan = prediction_payload(
                    AIPredictRequest(
                        title=body.title,
                        category=body.category,
                        planned_start=local_start,
                        planned_duration_minutes=body.duration_minutes,
                        importance=body.importance,
                        required_energy=body.energy_level,
                        required_focus=body.focus_level,
                        current_energy=body.energy_level,
                        current_focus=body.focus_level,
                        timezone_name=body.timezone_name,
                    )
                )
                plan.update(AITimeRecommendationService._schedule_context(current, plan, schedule))
                plans.append(plan)
                candidates.append(
                    {
                        "start": local_start.isoformat(),
                        "end": (current + duration).astimezone(tz).isoformat(),
                        "success_probability": None,
                        "personalized": False,
                        "history_samples": 0,
                    }
                )
            current += timedelta(minutes=body.slot_interval_minutes)

        if plans:
            try:
                if not self.model.is_ready:
                    raise RuntimeError("Model unavailable")
                results = self.model.predict_many(plans)
                if len(results) != len(plans):
                    raise RuntimeError("Incomplete scoring batch")
                profile = self.personalization.build_profile(user_id)
                for candidate, plan, base in zip(candidates, plans, results, strict=True):
                    result = self.personalization.apply(base, plan, profile)
                    candidate.update(
                        {
                            "success_probability": result["success_probability"],
                            "personalized": result["personalization"]["applied"],
                            "history_samples": result["personalization"]["sample_count"],
                        }
                    )
            except Exception:
                # A failed model/history read must not hide otherwise usable times.
                for candidate in candidates:
                    candidate.update(
                        success_probability=None, personalized=False, history_samples=0
                    )
                warnings.append(
                    "AI ranking is unavailable. Available times are shown in time order."
                )
        candidates.sort(
            key=lambda item: (
                -(item["success_probability"] if item["success_probability"] is not None else 0),
                item["start"],
            )
        )
        return {
            "candidates": [
                {**candidate, "rank": index + 1} for index, candidate in enumerate(candidates[:8])
            ],
            "warnings": warnings,
        }
