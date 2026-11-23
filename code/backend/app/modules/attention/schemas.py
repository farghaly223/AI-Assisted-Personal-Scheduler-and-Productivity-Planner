"""Attention module API contracts (inputs and outputs)."""

from datetime import date, datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AfterValidator, Field, model_validator

from app.core.schemas import Contract, ZoneName, nonblank

AttentionLevel = Literal["LOW", "MEDIUM", "HIGH"]
AttentionTrend = Literal["IMPROVING", "STABLE", "DECLINING"]
FocusSessionStatus = Literal["PLANNED", "IN_PROGRESS", "COMPLETED", "CANCELLED", "ABANDONED"]
TaskPriority = Literal["LOW", "MEDIUM", "HIGH", "URGENT"]
DetectedPattern = Literal["PROLONGED_FOCUS", "ATTENTION_DROP", "HIGH_DISTRACTION", "NORMAL"]


# --- 1. Focus Session Contracts ---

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


# --- 2. Distraction & Pattern Detection Contracts ---

class DistractionCreate(Contract):
    focus_session_id: UUID
    start_at: datetime
    end_at: datetime
    app_package: Annotated[str, Field(max_length=255), AfterValidator(nonblank)] | None = None
    detection_source: Annotated[str, Field(max_length=100), AfterValidator(nonblank)] = "mobile_tracker"
    detector_version: Annotated[str, Field(max_length=100), AfterValidator(nonblank)] = "v1.0"
    confidence: float | None = Field(default=0.9, ge=0.0, le=1.0)
    client_key: UUID

    @model_validator(mode="after")
    def check_time_order(self) -> "DistractionCreate":
        if self.end_at <= self.start_at:
            raise ValueError("end_at must be strictly after start_at")
        return self


class DistractionRead(Contract):
    id: UUID
    focus_session_id: UUID
    start_at: datetime
    end_at: datetime
    app_package: str | None = None
    confidence: float | None = None
    status: str


# --- 3. Recommendations Contracts ---

class FocusRecommendation(Contract):
    recommended_focus_minutes: int = Field(ge=10, le=120)
    recommended_break_minutes: int = Field(ge=3, le=30)
    shortened_due_to_drop: bool
    task_priority: TaskPriority
    attention_level: AttentionLevel
    reason: str
    updated_at: datetime


# --- 4. Attention Calculation Request, Core Output & History Contracts ---

class AttentionCalculateRequest(Contract):
    target_date: date
    timezone: ZoneName = "Africa/Cairo"
    task_priority: TaskPriority = "MEDIUM"
    calculation_key: UUID


class AttentionEngineOutput(Contract):
    """Exact output contract consumed by Scheduler, Decision Engine, and Dynamic Rescheduling."""
    attention_score: int = Field(ge=0, le=100)
    attention_level: AttentionLevel
    confidence_score: float = Field(ge=0.0, le=1.0)
    current_focus_capacity: AttentionLevel
    average_focus_duration: int = Field(ge=0)
    distraction_count: int = Field(ge=0)
    distraction_duration: int = Field(ge=0)
    focus_completion_rate: float = Field(ge=0.0, le=1.0)
    attention_trend: AttentionTrend
    detected_patterns: list[DetectedPattern] = Field(default_factory=list)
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