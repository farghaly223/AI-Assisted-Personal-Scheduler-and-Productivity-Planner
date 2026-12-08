"""Attention module API endpoints."""

from datetime import date
from uuid import UUID

from fastapi import APIRouter, Query

from app.core.dependencies import SessionDep
from app.core.errors import ERROR_RESPONSES
from app.modules.attention import service
from app.modules.attention.schemas import (
    AttentionCalculateRequest,
    AttentionEngineOutput,
    AttentionHistoryResponse,
    AttentionScoreRead,
    DistractionCreate,
    DistractionRead,
    DistractionReview,
    FocusRecommendation,
    FocusSessionEnd,
    FocusSessionRead,
    FocusSessionStart,
    TaskPriority,
)

router = APIRouter(
    prefix="/attention",
    tags=["Attention"],
    responses=ERROR_RESPONSES,
)


@router.post(
    "/focus-sessions",
    response_model=FocusSessionRead,
    status_code=201,
    summary="Start a focus session",
)
def start_session(payload: FocusSessionStart, session: SessionDep):
    return FocusSessionRead.model_validate(service.start_focus_session(session, payload))


@router.patch(
    "/focus-sessions/{session_id}/end",
    response_model=FocusSessionRead,
    summary="End an active focus session",
)
def end_session(session_id: UUID, payload: FocusSessionEnd, session: SessionDep):
    return FocusSessionRead.model_validate(service.end_focus_session(session, session_id, payload))


@router.post(
    "/distractions",
    response_model=DistractionRead,
    status_code=201,
    summary="Log an inferred distraction during a focus session",
)
def log_distraction(payload: DistractionCreate, session: SessionDep):
    return DistractionRead.model_validate(service.log_distraction_event(session, payload))


@router.patch(
    "/distractions/{distraction_id}",
    response_model=DistractionRead,
    summary="Confirm or ignore an own distraction event",
    description="Requires bearer token. Records an explicit review while preserving detection evidence.",
)
def review_distraction(distraction_id: UUID, payload: DistractionReview, session: SessionDep):
    return DistractionRead.model_validate(service.review_distraction_event(session, distraction_id, payload))


@router.post(
    "/calculate",
    response_model=AttentionScoreRead,
    status_code=201,
    summary="Calculate attention score, detect patterns, and refresh recommendations",
)
def calculate_attention(payload: AttentionCalculateRequest, session: SessionDep):
    return service.calculate_and_store_attention(session, payload)


@router.get(
    "/current",
    response_model=AttentionEngineOutput,
    summary="Get formatted attention output for Scheduler & Decision Engine",
)
def get_attention_output(
    session: SessionDep,
    target_date: date | None = Query(default=None, description="Optional target date (YYYY-MM-DD)"),
    task_priority: TaskPriority = Query(default="MEDIUM", description="Task priority for recommendation sizing"),
):
    return service.get_latest_attention_output(session, target_date, task_priority)


@router.get(
    "/recommendations",
    response_model=FocusRecommendation,
    summary="Get focus session and break recommendations based on current attention",
)
def get_recommendations(
    session: SessionDep,
    task_priority: TaskPriority = Query(default="MEDIUM", description="Task priority (LOW, MEDIUM, HIGH, URGENT)"),
):
    return service.get_focus_recommendation(session, task_priority)


@router.get(
    "/history",
    response_model=AttentionHistoryResponse,
    summary="Get historical attention records with daily and weekly trends",
)
def get_history(
    session: SessionDep,
    days: int = Query(default=14, ge=1, le=90, description="Number of past days to retrieve"),
):
    return service.get_attention_history(session, days)
