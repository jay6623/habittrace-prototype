"""Read-only time search for a plan that has not been saved yet."""

from __future__ import annotations

from datetime import datetime, timedelta

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from ..utils.timezone import as_local, get_timezone
from .ai_time_recommendation import TimeRecommendationCreate


class TimePreviewCreate(TimeRecommendationCreate):
    title: str = Field(min_length=1, max_length=200)
    category: str = Field(min_length=1, max_length=100)
    duration_minutes: int = Field(ge=5, le=720)
    importance: int = Field(default=3, ge=1, le=5)
    energy_level: int = Field(default=3, ge=1, le=5)
    focus_level: int = Field(default=3, ge=1, le=5)
    timezone_name: str = "UTC"

    @field_validator("title", "category")
    @classmethod
    def nonblank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("must not be blank")
        return value.strip()

    @field_validator("timezone_name")
    @classmethod
    def valid_timezone(cls, value: str) -> str:
        get_timezone(value)
        return value

    @model_validator(mode="after")
    def single_day(self) -> TimePreviewCreate:
        start = as_local(self.earliest_start, self.timezone_name)
        end = as_local(self.latest_end, self.timezone_name)
        if start.date() != end.date() or end - start > timedelta(days=1):
            raise ValueError("Search within one local date at a time")
        return self


class TimePreviewCandidate(BaseModel):
    start: datetime
    end: datetime
    rank: int
    success_probability: float | None = Field(default=None, ge=0, le=1)
    personalized: bool = False
    history_samples: int = 0


class TimePreviewResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")
    candidates: list[TimePreviewCandidate]
    warnings: list[str]
