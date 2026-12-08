"""Attention module API contracts (inputs and outputs)."""

from datetime import UTC, date, datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AfterValidator, AwareDatetime, Field, model_validator

from app.core.schemas import Contract, ZoneName, nonblank

AttentionLevel = Literal["LOW", "MEDIUM", "HIGH"]
AttentionTrend = Literal["IMPROVING", "STABLE", "DECLINING"]
FocusSessionStatus = Literal["PLANNED", "IN_PROGRESS", "COMPLETED", "CANCELLED", "ABANDONED"]
TaskPriority = Literal["LOW", "MEDIUM", "HIGH", "URGENT"]
DetectedPattern = Literal["PROLONGED_FOCUS", "ATTENTION_DROP", "HIGH_DISTRACTION", "NORMAL"]


class FocusSessionStart(Contract):
    planned_duration_minutes: int = Field(gt=0, le=480)
    task_id: UUID | None = None
    schedule_item_id: UUID | None = None
    client_session_key: UUID


class FocusSessionEnd(Contract):
    status: Literal["COMPLETED", "CANCELLED", "ABANDONED"] = "COMPLETED"


class FocusSessionRead(Contract):
    id: UUID
    user_id: UUID
    start_time: datetime | None = None
    end_time: datetime | None = None
    duration_minutes: int | None = None
    planned_duration_minutes: int | None = None
    task_id: UUID | None = None
    schedule_item_id: UUID | None = None
    status: FocusSessionStatus
    created_at: datetime


class DistractionCreate(Contract):
    focus_session_id: UUID
    start_at: AwareDatetime
    end_at: AwareDatetime
    app_package: Annotated[str, Field(max_length=255), AfterValidator(nonblank)] | None = None
    detection_source: Annotated[str, Field(max_length=100), AfterValidator(nonblank)] = "mobile_tracker"
    detector_version: Annotated[str, Field(max_length=100), AfterValidator(nonblank)] = "v1.0"
    confidence: float | None = Field(default=0.9, ge=0.0, le=1.0)
    client_key: UUID

    @model_validator(mode="after")
    def check_time_order(self) -> "DistractionCreate":
        try:
            self.start_at = self.start_at.astimezone(UTC)
            self.end_at = self.end_at.astimezone(UTC)
        except OverflowError:
            raise ValueError("Distraction timestamps exceed supported UTC dates") from None
        if self.end_at <= self.start_at:
            raise ValueError("end_at must be strictly after start_at")
        return self


class DistractionReview(Contract):
    status: Literal["CONFIRMED", "IGNORED"]


class DistractionRead(Contract):
    id: UUID
    focus_session_id: UUID
    start_at: datetime
    end_at: datetime
    app_package: str | None = None
    confidence: float | None = None
    status: str


class ScreenTimeMetrics(Contract):
    daily_usage_minutes: int = Field(default=0, ge=0, le=1440)
    unlock_count: int = Field(default=0, ge=0, le=1000)
    app_switches: int = Field(default=0, ge=0, le=2000)
    night_usage_minutes: int = Field(default=0, ge=0, le=600)


class AttentionFactors(Contract):
    screen_time_factor: float = Field(ge=0.0, le=1.0)
    completion_rate_factor: float = Field(ge=0.0, le=1.0)
    skip_rate_factor: float = Field(ge=0.0, le=1.0)
    continuous_focus_minutes: int = Field(ge=0)
    distraction_penalty: float = Field(ge=0.0, le=40.0)


class FocusRecommendation(Contract):
    recommended_focus_minutes: int = Field(ge=10, le=120)
    recommended_break_minutes: int = Field(ge=3, le=30)
    shortened_due_to_drop: bool
    task_priority: TaskPriority
    attention_level: AttentionLevel
    suggested_activity: str | None = None
    reason: str
    updated_at: datetime


class AttentionCalculateRequest(Contract):
    target_date: date
    timezone: ZoneName = "Africa/Cairo"
    task_priority: TaskPriority = "MEDIUM"
    screen_time: ScreenTimeMetrics | None = None
    questionnaire_baseline_score: int | None = Field(
        default=None,
        ge=0,
        le=100,
        description="Optional baseline score (0-100) from SAS/IAT questionnaire (Section 2.4 [13], [14])",
    )
    calculation_key: UUID


class AttentionEngineOutput(Contract):
    attention_score: int = Field(ge=0, le=100)
    attention_level: AttentionLevel
    confidence_score: float = Field(ge=0.0, le=1.0)
    current_focus_capacity: AttentionLevel
    average_focus_duration: int = Field(ge=0)
    distraction_count: int = Field(ge=0)
    distraction_duration: int = Field(ge=0)
    focus_completion_rate: float = Field(ge=0.0, le=1.0)
    skip_rate: float = Field(ge=0.0, le=1.0)
    continuous_focus_minutes: int = Field(ge=0)
    prolonged_low_attention: bool = False
    attention_trend: AttentionTrend
    detected_patterns: list[DetectedPattern] = Field(default_factory=list)
    factors: AttentionFactors | None = None
    recommendation: FocusRecommendation | None = None


class AttentionScoreRead(AttentionEngineOutput):
    id: UUID
    user_id: UUID
    target_date: date
    timezone: str
    status: str
    explanation: str
    calculated_at: datetime


class AttentionHistoryPoint(Contract):
    target_date: date
    attention_score: int = Field(ge=0, le=100)
    attention_level: AttentionLevel
    average_focus_duration: int = Field(ge=0)
    distraction_count: int = Field(ge=0)
    focus_completion_rate: float = Field(ge=0.0, le=1.0)
    attention_trend: AttentionTrend


class AttentionHistoryResponse(Contract):
    daily_trend: AttentionTrend
    weekly_trend: AttentionTrend
    weekly_average_score: float = Field(ge=0.0, le=100.0)
    records: list[AttentionHistoryPoint]
