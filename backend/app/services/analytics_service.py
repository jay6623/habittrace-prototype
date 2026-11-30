"""
Analytics aggregation — queries tasks + executions from Supabase
and returns chart-ready data for the frontend.
"""

from __future__ import annotations

from collections import defaultdict
from collections.abc import Mapping
from datetime import date, datetime, timedelta, timezone
from typing import Any

from supabase import Client

HIGH_PRIORITY_IMPORTANCE = 4
_MAX_DURATION_MIN = 720
_MIN_SCHEDULE_RESOLVED = 10
_MIN_SCHEDULE_BUCKET_SAMPLES = 3
_MIN_SCHEDULE_QUALIFYING_BUCKETS = 2

# (low_inclusive, high_exclusive_or_None, label)
_DAILY_LOAD_BUCKETS: tuple[tuple[int, int | None, str], ...] = (
    (0, 120, "Under 2h"),
    (120, 240, "2–4h"),
    (240, 360, "4–6h"),
    (360, 480, "6–8h"),
    (480, None, "8h+"),
)
_GAP_BUCKETS: tuple[tuple[int, int | None, str], ...] = (
    (0, 15, "Under 15 min"),
    (15, 30, "15–30 min"),
    (30, 60, "30–60 min"),
    (60, 120, "1–2h"),
    (120, None, "Over 2h"),
)
_ACCUM_BUCKETS: tuple[tuple[int, int | None, str], ...] = (
    (0, 1, "0 min before"),
    (1, 61, "1–60 min before"),
    (61, 121, "1–2h before"),
    (121, 181, "2–3h before"),
    (181, 241, "3–4h before"),
    (241, None, "4h+ before"),
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _hour_from_time_str(time_str: str) -> int:
    """Parse a time string like '2:00 PM' or '14:00' into a 0-23 integer hour."""
    s = time_str.strip().upper()
    try:
        if "AM" in s or "PM" in s:
            for fmt in ("%I:%M %p", "%I:%M%p"):
                try:
                    from datetime import datetime

                    return datetime.strptime(s, fmt).hour
                except ValueError:
                    continue
        # 24-hour
        return int(s.split(":")[0])
    except Exception:
        return 12


def _hour_bucket(hour: int) -> str:
    if 6 <= hour < 9:
        return "6-9 AM"
    if 9 <= hour < 12:
        return "9-12 PM"
    if 12 <= hour < 15:
        return "12-3 PM"
    if 15 <= hour < 18:
        return "3-6 PM"
    if 18 <= hour < 21:
        return "6-9 PM"
    return "9-12 AM"


def _period_to_days(period: str) -> int:
    return {"week": 7, "month": 30, "3months": 90}.get(period, 7)


def _parse_timestamp(value: Any) -> datetime | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    try:
        parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed


def _actual_duration_minutes(execution: Mapping[str, Any]) -> float | None:
    """Prefer reported active_minutes; else elapsed start→end. Never invent duration."""
    if execution.get("active_minutes") is not None:
        try:
            minutes = float(execution["active_minutes"])
        except (TypeError, ValueError):
            return None
        if 1 <= minutes <= _MAX_DURATION_MIN:
            return minutes
        return None
    started = _parse_timestamp(execution.get("actual_start_time"))
    ended = _parse_timestamp(execution.get("actual_end_time"))
    if started is None or ended is None or ended < started:
        return None
    minutes = (ended - started).total_seconds() / 60
    if 1 <= minutes <= _MAX_DURATION_MIN:
        return minutes
    return None


def _latest_finished_by_task(executions: list[Mapping[str, Any]]) -> dict[str, Mapping[str, Any]]:
    """Keep each plan's most recent finished execution (task_status set)."""
    latest: dict[str, Mapping[str, Any]] = {}
    for row in executions:
        task_id = str(row.get("task_id") or "")
        if not task_id or row.get("task_status") is None:
            continue
        key = (str(row.get("created_at") or ""), str(row.get("id") or ""))
        current = latest.get(task_id)
        if current is None or key > (
            str(current.get("created_at") or ""),
            str(current.get("id") or ""),
        ):
            latest[task_id] = row
    return latest


def _task_was_started(execution: Mapping[str, Any] | None) -> bool | None:
    """True/False when evidence exists; None when start/not-start cannot be determined."""
    if execution is None:
        return None
    outcome = execution.get("outcome_status")
    if outcome == "not_started":
        return False
    if outcome in {"completed", "partial", "abandoned"}:
        return True
    if execution.get("task_status") == "success":
        return True
    if execution.get("actual_start_time"):
        return True
    if execution.get("stopped_early") is True:
        return True
    try:
        if execution.get("active_minutes") is not None and float(execution["active_minutes"]) > 0:
            return True
    except (TypeError, ValueError):
        pass
    # Legacy failed row with no start evidence — unknown, not "not started".
    return None


def _rate(numerator: int, denominator: int) -> float | None:
    if denominator <= 0:
        return None
    return round(numerator / denominator * 100, 1)


def _planned_start_minutes(value: Any) -> int | None:
    """Parse stored start times like '2:00 PM' / '14:30' into minutes from midnight."""
    if not isinstance(value, str):
        return None
    text = value.strip().upper()
    for fmt in ("%I:%M %p", "%I:%M%p", "%I %p", "%H:%M", "%H:%M:%S"):
        try:
            parsed = datetime.strptime(text, fmt)
            return parsed.hour * 60 + parsed.minute
        except ValueError:
            continue
    return None


def _planned_duration(task: Mapping[str, Any]) -> int:
    try:
        minutes = int(task.get("planned_duration_min") or 0)
    except (TypeError, ValueError):
        return 0
    return max(0, minutes)


def _bucket_label(value: int, buckets: tuple[tuple[int, int | None, str], ...]) -> str:
    for low, high, label in buckets:
        if value >= low and (high is None or value < high):
            return label
    return buckets[-1][2]


def _bucket_stats(events: list[tuple[str, bool]]) -> list[dict[str, Any]]:
    """events: (bucket_label, is_success). Preserve first-seen label order."""
    order: list[str] = []
    totals: dict[str, int] = defaultdict(int)
    successes: dict[str, int] = defaultdict(int)
    for label, ok in events:
        if label not in totals:
            order.append(label)
        totals[label] += 1
        if ok:
            successes[label] += 1
    return [
        {
            "label": label,
            "sample_count": totals[label],
            "success_rate": _rate(successes[label], totals[label]),
        }
        for label in order
    ]


def _best_bucket_suggestion(
    buckets: list[dict[str, Any]],
    *,
    kind: str,
    title: str,
    detail_template: str,
) -> dict[str, str] | None:
    eligible = [
        b
        for b in buckets
        if int(b.get("sample_count") or 0) >= _MIN_SCHEDULE_BUCKET_SAMPLES
        and b.get("success_rate") is not None
    ]
    if len(eligible) < 1:
        return None
    best = max(
        eligible,
        key=lambda b: (float(b["success_rate"]), int(b["sample_count"]), str(b["label"])),
    )
    return {
        "kind": kind,
        "title": title,
        "value_label": str(best["label"]),
        "detail": detail_template.format(
            label=best["label"],
            rate=best["success_rate"],
            n=best["sample_count"],
        ),
    }


def _trend_labels_and_dates(period: str):
    """Return (labels, iso_dates) pairs for the given period."""
    from datetime import datetime

    today = date.today()
    if period == "week":
        days = [(today - timedelta(days=i)) for i in range(6, -1, -1)]
        labels = [d.strftime("%a") for d in days]
        iso = [d.isoformat() for d in days]
    elif period == "month":
        # 4 week buckets ending today
        labels, iso = [], []
        for i in range(3, -1, -1):
            start = today - timedelta(weeks=i + 1)
            labels.append(f"Week {4 - i}")
            iso.append(start.isoformat())  # representative date per bucket
        iso = None  # handled separately below
        return labels, None
    else:  # 3months
        labels = []
        iso = []
        for i in range(2, -1, -1):
            m = (today.month - i - 1) % 12 + 1
            y = today.year if today.month - i > 0 else today.year - 1
            from datetime import datetime

            labels.append(datetime(y, m, 1).strftime("%b"))
            iso.append(datetime(y, m, 1).date().isoformat())
    return labels, iso


# ---------------------------------------------------------------------------
# Service
# ---------------------------------------------------------------------------


class AnalyticsService:
    def __init__(self, db: Client) -> None:
        self.db = db

    def get_summary(self, user_id: str, period: str = "week") -> dict:
        days = _period_to_days(period)
        since = (date.today() - timedelta(days=days - 1)).isoformat()

        # Fetch data
        tasks: list[dict] = (
            self.db.table("tasks")
            .select("*")
            .eq("user_id", user_id)
            .gte("planned_date", since)
            .execute()
        ).data

        execs: list[dict] = (
            self.db.table("executions")
            .select("*")
            .eq("user_id", user_id)
            .gte("created_at", since)
            .execute()
        ).data

        # ── Basic stats ─────────────────────────────────────────────────
        total = len(tasks)
        success_count = sum(1 for t in tasks if t.get("task_status") == "success")
        failed_tasks = [t for t in tasks if t.get("task_status") == "failed"]

        success_rate = (success_count / total * 100) if total > 0 else 0.0
        total_planned_mins = sum(t.get("planned_duration_min", 0) for t in tasks)
        avg_importance = (sum(t.get("importance", 0) for t in tasks) / total) if total > 0 else 0.0
        # Only reported counts: a null interruption_count is unknown, not zero.
        reported_interruptions = [
            int(e["interruption_count"]) for e in execs if e.get("interruption_count") is not None
        ]
        avg_interruptions = (
            sum(reported_interruptions) / len(reported_interruptions)
            if reported_interruptions
            else None
        )

        # ── Failure by category ─────────────────────────────────────────
        failure_by_category: dict[str, int] = defaultdict(int)
        for t in failed_tasks:
            failure_by_category[t.get("task_category", "Other")] += 1

        most_failed_category = (
            max(failure_by_category, key=failure_by_category.get) if failure_by_category else "N/A"
        )

        # ── Failure by reason ───────────────────────────────────────────
        failure_by_reason: dict[str, int] = defaultdict(int)
        for e in execs:
            if e.get("task_status") == "failed" and e.get("failure_reason"):
                failure_by_reason[e["failure_reason"]] += 1

        # ── Success by hour of day ──────────────────────────────────────
        hour_stats: dict[str, dict] = defaultdict(lambda: {"success": 0, "total": 0})
        for t in tasks:
            hour = _hour_from_time_str(t.get("planned_start_time", "12:00 PM"))
            bucket = _hour_bucket(hour)
            hour_stats[bucket]["total"] += 1
            if t.get("task_status") == "success":
                hour_stats[bucket]["success"] += 1

        success_by_hour = {
            bucket: round(v["success"] / v["total"] * 100, 1) if v["total"] > 0 else 0.0
            for bucket, v in hour_stats.items()
        }
        best_time = max(success_by_hour, key=success_by_hour.get) if success_by_hour else "N/A"

        # ── Execution trend (per day for week, simplified for longer) ───
        execution_trend = self._build_trend(tasks, period)

        return {
            "period": period,
            "total_tasks": total,
            "success_rate": round(success_rate, 1),
            "total_planned_minutes": total_planned_mins,
            "avg_importance": round(avg_importance, 1),
            "avg_interruptions": (
                round(avg_interruptions, 1) if avg_interruptions is not None else None
            ),
            "most_failed_category": most_failed_category,
            "best_time_of_day": best_time,
            "failure_by_category": dict(failure_by_category),
            "failure_by_reason": dict(failure_by_reason),
            "execution_trend": execution_trend,
            "success_by_hour": success_by_hour,
        }

    def _build_trend(self, tasks: list[dict], period: str) -> list[dict]:
        """Build per-period planned vs completed trend."""
        today = date.today()

        if period == "week":
            days = [(today - timedelta(days=i)) for i in range(6, -1, -1)]
            result = []
            for d in days:
                day_tasks = [t for t in tasks if t.get("planned_date") == d.isoformat()]
                planned = sum(t.get("planned_duration_min", 0) for t in day_tasks)
                completed = sum(
                    t.get("planned_duration_min", 0)
                    for t in day_tasks
                    if t.get("task_status") == "success"
                )
                total = len(day_tasks)
                success_rate = (
                    (sum(1 for t in day_tasks if t.get("task_status") == "success") / total * 100)
                    if total > 0
                    else 0.0
                )
                result.append(
                    {
                        "label": d.strftime("%a"),
                        "planned_mins": planned,
                        "completed_mins": completed,
                        "success_rate": round(success_rate, 1),
                    }
                )
            return result

        elif period == "month":
            result = []
            for week_num in range(4):
                end = today - timedelta(weeks=week_num)
                start = end - timedelta(days=6)
                week_tasks = [
                    t
                    for t in tasks
                    if start.isoformat() <= (t.get("planned_date") or "") <= end.isoformat()
                ]
                planned = sum(t.get("planned_duration_min", 0) for t in week_tasks)
                completed = sum(
                    t.get("planned_duration_min", 0)
                    for t in week_tasks
                    if t.get("task_status") == "success"
                )
                total = len(week_tasks)
                sr = (
                    (sum(1 for t in week_tasks if t.get("task_status") == "success") / total * 100)
                    if total > 0
                    else 0.0
                )
                result.insert(
                    0,
                    {
                        "label": f"Week {4 - week_num}",
                        "planned_mins": planned,
                        "completed_mins": completed,
                        "success_rate": round(sr, 1),
                    },
                )
            return result

        else:  # 3months
            result = []
            for i in range(2, -1, -1):
                month_date = date(today.year, today.month, 1) - timedelta(days=i * 30)
                month_tasks = [
                    t
                    for t in tasks
                    if (t.get("planned_date") or "").startswith(month_date.strftime("%Y-%m"))
                ]
                planned = sum(t.get("planned_duration_min", 0) for t in month_tasks)
                completed = sum(
                    t.get("planned_duration_min", 0)
                    for t in month_tasks
                    if t.get("task_status") == "success"
                )
                total = len(month_tasks)
                sr = (
                    (sum(1 for t in month_tasks if t.get("task_status") == "success") / total * 100)
                    if total > 0
                    else 0.0
                )
                result.append(
                    {
                        "label": month_date.strftime("%b"),
                        "planned_mins": planned,
                        "completed_mins": completed,
                        "success_rate": round(sr, 1),
                    }
                )
            return result

    def get_category_performance(self, user_id: str, period: str = "week") -> dict:
        """Per-category read-only stats for the Insights table (same period window as summary)."""
        days = _period_to_days(period)
        since = (date.today() - timedelta(days=days - 1)).isoformat()

        tasks: list[dict] = (
            self.db.table("tasks")
            .select("*")
            .eq("user_id", user_id)
            .gte("planned_date", since)
            .execute()
        ).data or []

        task_ids = [str(t["id"]) for t in tasks if t.get("id")]
        execs: list[dict] = []
        if task_ids:
            execs = (
                self.db.table("executions")
                .select("*")
                .eq("user_id", user_id)
                .in_("task_id", task_ids)
                .execute()
            ).data or []

        latest = _latest_finished_by_task(execs)
        by_category: dict[str, list[dict]] = defaultdict(list)
        for task in tasks:
            category = str(task.get("task_category") or "Other")
            by_category[category].append(task)

        rows: list[dict] = []
        for category in sorted(by_category):
            category_tasks = by_category[category]
            resolved = 0
            success = 0
            start_known = 0
            started = 0
            duration_errors: list[float] = []
            high_priority_resolved = 0
            high_priority_success = 0

            for task in category_tasks:
                status = task.get("task_status")
                if status in {"success", "failed"}:
                    resolved += 1
                    if status == "success":
                        success += 1

                importance = int(task.get("importance") or 0)
                if importance >= HIGH_PRIORITY_IMPORTANCE and status in {"success", "failed"}:
                    high_priority_resolved += 1
                    if status == "success":
                        high_priority_success += 1

                execution = latest.get(str(task.get("id") or ""))
                started_flag = _task_was_started(execution)
                if started_flag is not None:
                    start_known += 1
                    if started_flag:
                        started += 1

                if status == "success" and execution is not None:
                    actual = _actual_duration_minutes(execution)
                    planned = task.get("planned_duration_min")
                    if actual is not None and planned is not None:
                        try:
                            planned_min = float(planned)
                        except (TypeError, ValueError):
                            continue
                        if planned_min > 0:
                            duration_errors.append(actual - planned_min)

            rows.append(
                {
                    "category": category,
                    "total_tasks": len(category_tasks),
                    "success_rate": _rate(success, resolved),
                    "start_rate": _rate(started, start_known),
                    "avg_duration_error_min": (
                        round(sum(duration_errors) / len(duration_errors), 1)
                        if duration_errors
                        else None
                    ),
                    "high_priority_success_rate": _rate(
                        high_priority_success, high_priority_resolved
                    ),
                    "resolved_count": resolved,
                    "start_sample_count": start_known,
                    "duration_error_sample_count": len(duration_errors),
                    "high_priority_count": high_priority_resolved,
                }
            )

        # Prefer categories with more plans; tie-break alphabetically (already sorted).
        rows.sort(key=lambda row: (-int(row["total_tasks"]), str(row["category"])))
        return {"period": period, "categories": rows}

    def get_schedule_load_analysis(self, user_id: str, period: str = "week") -> dict:
        """Read-only schedule load/structure success patterns for Insights charts."""
        days = _period_to_days(period)
        since = (date.today() - timedelta(days=days - 1)).isoformat()

        tasks: list[dict] = (
            self.db.table("tasks")
            .select("*")
            .eq("user_id", user_id)
            .gte("planned_date", since)
            .execute()
        ).data or []

        by_day: dict[str, list[dict]] = defaultdict(list)
        for task in tasks:
            day = str(task.get("planned_date") or "")
            if day:
                by_day[day].append(task)

        total_scheduled = sum(_planned_duration(t) for t in tasks)
        total_completed_scheduled = sum(
            _planned_duration(t) for t in tasks if t.get("task_status") == "success"
        )

        daily_load_events: list[tuple[str, bool]] = []
        gap_events: list[tuple[str, bool]] = []
        position_events: list[tuple[str, bool]] = []
        accum_events: list[tuple[str, bool]] = []
        resolved_count = 0

        # Stable empty chart skeletons so the UI can always render axes.
        daily_order = [label for _, _, label in _DAILY_LOAD_BUCKETS]
        gap_order = ["First of day", *[label for _, _, label in _GAP_BUCKETS]]
        position_order = ["1st", "2nd", "3rd", "4th", "5th+"]
        accum_order = [label for _, _, label in _ACCUM_BUCKETS]

        for day in sorted(by_day):
            day_tasks = sorted(
                by_day[day],
                key=lambda t: (
                    _planned_start_minutes(t.get("planned_start_time"))
                    if _planned_start_minutes(t.get("planned_start_time")) is not None
                    else 10**9,
                    str(t.get("id") or ""),
                ),
            )
            day_scheduled = sum(_planned_duration(t) for t in day_tasks)
            day_load_label = _bucket_label(day_scheduled, _DAILY_LOAD_BUCKETS)

            previous_end: int | None = None
            accumulated = 0
            for index, task in enumerate(day_tasks):
                status = task.get("task_status")
                if status not in {"success", "failed"}:
                    # Still advance schedule geometry using planned times/durations.
                    start = _planned_start_minutes(task.get("planned_start_time"))
                    duration = _planned_duration(task)
                    if start is not None:
                        previous_end = start + duration
                    accumulated += duration
                    continue

                resolved_count += 1
                ok = status == "success"
                daily_load_events.append((day_load_label, ok))

                position_label = position_order[index] if index < 4 else "5th+"
                position_events.append((position_label, ok))

                accum_label = _bucket_label(accumulated, _ACCUM_BUCKETS)
                accum_events.append((accum_label, ok))

                start = _planned_start_minutes(task.get("planned_start_time"))
                duration = _planned_duration(task)
                if start is None:
                    accumulated += duration
                    continue
                if previous_end is None:
                    gap_events.append(("First of day", ok))
                else:
                    gap = max(0, start - previous_end)
                    gap_events.append((_bucket_label(gap, _GAP_BUCKETS), ok))
                previous_end = start + duration
                accumulated += duration

        def _ordered_buckets(order: list[str], events: list[tuple[str, bool]]) -> list[dict]:
            stats = {row["label"]: row for row in _bucket_stats(events)}
            return [
                stats.get(label, {"label": label, "sample_count": 0, "success_rate": None})
                for label in order
            ]

        by_daily = _ordered_buckets(daily_order, daily_load_events)
        by_gap = _ordered_buckets(gap_order, gap_events)
        by_position = _ordered_buckets(position_order, position_events)
        by_accum = _ordered_buckets(accum_order, accum_events)

        suggestions: list[dict[str, str]] = []
        qualifying_buckets = sum(
            1
            for series in (by_daily, by_gap, by_position)
            for row in series
            if int(row["sample_count"]) >= _MIN_SCHEDULE_BUCKET_SAMPLES
        )
        available = (
            resolved_count >= _MIN_SCHEDULE_RESOLVED
            and qualifying_buckets >= _MIN_SCHEDULE_QUALIFYING_BUCKETS
        )
        reason: str | None = None
        if not available:
            reason = (
                "Not enough resolved scheduling history in this period yet. "
                f"Record at least {_MIN_SCHEDULE_RESOLVED} outcomes across varied day loads "
                "and gaps to unlock reliable suggestions."
            )
        else:
            for suggestion in (
                _best_bucket_suggestion(
                    by_daily,
                    kind="daily_workload",
                    title="Suggested daily workload",
                    detail_template=(
                        "Days with {label} of planned work succeeded at {rate}% "
                        "(n={n}). Prefer keeping scheduled load near this range."
                    ),
                ),
                _best_bucket_suggestion(
                    by_gap,
                    kind="scheduling_buffer",
                    title="Suggested scheduling buffer",
                    detail_template=(
                        "Plans with a {label} gap beforehand succeeded at {rate}% "
                        "(n={n}). Leave at least that much buffer when stacking tasks."
                    ),
                ),
                _best_bucket_suggestion(
                    by_position,
                    kind="task_position",
                    title="Preferred task position",
                    detail_template=(
                        "The {label} plan of the day succeeded at {rate}% "
                        "(n={n}). Put demanding work in that slot when you can."
                    ),
                ),
            ):
                if suggestion is not None:
                    suggestions.append(suggestion)
            if not suggestions:
                available = False
                reason = (
                    "Scheduling patterns are still too thin to recommend a workload, "
                    "buffer, or task position."
                )

        return {
            "period": period,
            "available": available,
            "reason": reason,
            "resolved_task_count": resolved_count,
            "day_count": len(by_day),
            "total_scheduled_minutes": total_scheduled,
            "total_completed_scheduled_minutes": total_completed_scheduled,
            "by_daily_planned_hours": by_daily,
            "by_gap_minutes": by_gap,
            "by_task_position": by_position,
            "by_accumulated_minutes": by_accum,
            "suggestions": suggestions if available else [],
        }

    def get_plan_health(self, user_id: str) -> dict:
        """Return aggregate predicted health for today's tasks (used by schedule-checker)."""
        today = date.today().isoformat()
        tasks: list[dict] = (
            self.db.table("tasks")
            .select("*")
            .eq("user_id", user_id)
            .eq("planned_date", today)
            .execute()
        ).data

        if not tasks:
            return {
                "overall_success_probability": 0.0,
                "task_count": 0,
                "risks": [],
            }

        # Check for common risk patterns
        risks = []
        late_tasks = [
            t for t in tasks if _hour_from_time_str(t.get("planned_start_time", "12:00")) >= 21
        ]
        if late_tasks:
            risks.append(
                {
                    "level": "high",
                    "title": "Late-night tasks",
                    "detail": f"{len(late_tasks)} task(s) planned after 9 PM — high failure risk",
                }
            )

        long_tasks = [t for t in tasks if t.get("planned_duration_min", 0) > 90]
        if long_tasks:
            risks.append(
                {
                    "level": "medium",
                    "title": "Very long tasks",
                    "detail": f"{len(long_tasks)} task(s) over 90 min — consider splitting",
                }
            )

        low_energy = [
            t
            for t in tasks
            if t.get("energy_level", 3) <= 2 and t.get("planned_duration_min", 0) > 45
        ]
        if low_energy:
            risks.append(
                {
                    "level": "medium",
                    "title": "Low energy + long task",
                    "detail": f"{len(low_energy)} task(s) flagged as low energy but long duration",
                }
            )

        total_mins = sum(t.get("planned_duration_min", 0) for t in tasks)
        if total_mins > 8 * 60:
            risks.append(
                {
                    "level": "low",
                    "title": "High daily load",
                    "detail": f"{total_mins} min planned — that's a very full day",
                }
            )

        # Rough heuristic probability based on task properties
        # (real probability comes from POST /predict per task)
        avg_energy = sum(t.get("energy_level", 3) for t in tasks) / len(tasks)
        has_late = len(late_tasks) > 0
        raw_prob = 0.65 + (avg_energy - 3) * 0.05 - (0.10 if has_late else 0)
        raw_prob = max(0.2, min(0.95, raw_prob))

        task_summaries = [
            {
                "id": t.get("id", ""),
                "title": t.get("title", ""),
                "task_category": t.get("task_category", "Other"),
                "task_status": t.get("task_status", "pending"),
                "planned_start_time": t.get("planned_start_time", ""),
                "planned_duration_min": t.get("planned_duration_min", 0),
                "predicted_success": None,  # filled in by route with ML
            }
            for t in tasks
        ]

        return {
            "overall_success_probability": round(raw_prob, 2),
            "task_count": len(tasks),
            "risks": risks,
            "tasks": task_summaries,
        }
