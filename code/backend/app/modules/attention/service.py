"""Attention module calculation engine and database operations."""

from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal
from uuid import UUID
from zoneinfo import ZoneInfo

import sqlalchemy as sa
from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.modules.attention.focus import FocusSession
from app.modules.attention.models import AttentionScore, DistractionEvent
from app.modules.attention.schemas import (
    AttentionCalculateRequest,
    AttentionEngineOutput,
    AttentionHistoryPoint,
    AttentionHistoryResponse,
    AttentionLevel,
    AttentionScoreRead,
    AttentionTrend,
    DetectedPattern,
    DistractionCreate,
    FocusRecommendation,
    FocusSessionEnd,
    FocusSessionStart,
    TaskPriority,
)
from app.modules.user.services.profiles import ensure_profile

CALCULATION_VERSION = "attention_engine_v1.1"

# Documented & configurable thresholds for pattern detection and recommendations
ATTENTION_RULES: dict[str, int | float] = {
    "high_score_threshold": 70,
    "medium_score_threshold": 40,
    "prolonged_focus_minutes": 45,
    "high_distraction_count": 3,
    "significant_drop_delta": 15,
    "trend_delta": 5,
    "deep_focus_benchmark_minutes": 45.0,
}


def _classify_level(score: int) -> AttentionLevel:
    """Matches StateMachine and AD2 diagram thresholds: >=70 HIGH, 40..69 MEDIUM, <40 LOW."""
    if score >= ATTENTION_RULES["high_score_threshold"]:
        return "HIGH"
    if score >= ATTENTION_RULES["medium_score_threshold"]:
        return "MEDIUM"
    return "LOW"


def _detect_patterns(
    *,
    score: int,
    prev_score: float | None,
    avg_focus_minutes: int,
    distraction_count: int,
) -> list[DetectedPattern]:
    patterns: list[DetectedPattern] = []
    if avg_focus_minutes >= ATTENTION_RULES["prolonged_focus_minutes"]:
        patterns.append("PROLONGED_FOCUS")
    if prev_score is not None and (prev_score - score) >= ATTENTION_RULES["significant_drop_delta"]:
        patterns.append("ATTENTION_DROP")
    if distraction_count >= ATTENTION_RULES["high_distraction_count"]:
        patterns.append("HIGH_DISTRACTION")
    return patterns or ["NORMAL"]


def _build_recommendation(
    *,
    score: int,
    level: AttentionLevel,
    patterns: list[DetectedPattern],
    task_priority: TaskPriority = "MEDIUM",
    updated_at: datetime | None = None,
) -> FocusRecommendation:
    base_focus = {"HIGH": 45, "MEDIUM": 30, "LOW": 20}[level]
    base_break = {"HIGH": 10, "MEDIUM": 7, "LOW": 5}[level]

    priority_bonus = {"LOW": -5, "MEDIUM": 0, "HIGH": 5, "URGENT": 10}[task_priority]
    recommended_focus = max(15, min(90, base_focus + priority_bonus))
    recommended_break = base_break

    shortened = "ATTENTION_DROP" in patterns or level == "LOW"
    if "ATTENTION_DROP" in patterns:
        recommended_focus = max(15, int(round(recommended_focus * 0.7)))
        recommended_break = min(15, recommended_break + 3)
        reason = (
            f"Focus session shortened to {recommended_focus} min due to a significant attention drop "
            f"(score {score}/100) for {task_priority} priority task."
        )
    elif level == "LOW":
        recommended_focus = min(recommended_focus, 20)
        reason = (
            f"Short {recommended_focus}-minute micro-focus session recommended due to LOW attention "
            f"({score}/100) with a {recommended_break}-minute recovery break."
        )
    elif "PROLONGED_FOCUS" in patterns:
        recommended_break = min(20, recommended_break + 5)
        reason = (
            f"Prolonged focus detected; {recommended_focus}-minute session paired with an extended "
            f"{recommended_break}-minute break to prevent fatigue."
        )
    else:
        reason = (
            f"Standard {recommended_focus}-minute focus block and {recommended_break}-minute break "
            f"calibrated for {level} attention ({score}/100) and {task_priority} priority."
        )

    return FocusRecommendation(
        recommended_focus_minutes=recommended_focus,
        recommended_break_minutes=recommended_break,
        shortened_due_to_drop=shortened,
        task_priority=task_priority,
        attention_level=level,
        reason=reason,
        updated_at=updated_at or datetime.now(UTC),
    )


def start_focus_session(session: Session, payload: FocusSessionStart) -> FocusSession:
    profile = ensure_profile(session)
    existing = session.scalar(
        sa.select(FocusSession).where(
            FocusSession.user_id == profile.id,
            FocusSession.client_session_key == payload.client_session_key,
        )
    )
    if existing:
        return existing

    active = session.scalar(
        sa.select(FocusSession).where(
            FocusSession.user_id == profile.id,
            FocusSession.status == "IN_PROGRESS",
        )
    )
    if active:
        raise HTTPException(status_code=409, detail="An active focus session is already in progress.")

    now = datetime.now(UTC)
    row = FocusSession(
        user_id=profile.id,
        start_time=now,
        planned_duration_minutes=payload.planned_duration_minutes,
        task_id=payload.task_id,
        schedule_item_id=payload.schedule_item_id,
        client_session_key=payload.client_session_key,
        status="IN_PROGRESS",
    )
    session.add(row)
    session.flush()
    return row


def end_focus_session(session: Session, session_id: UUID, payload: FocusSessionEnd) -> FocusSession:
    profile = ensure_profile(session)
    row = session.scalar(
        sa.select(FocusSession).where(
            FocusSession.id == session_id,
            FocusSession.user_id == profile.id,
        )
    )
    if not row:
        raise HTTPException(status_code=404, detail="Focus session not found.")
    if row.status != "IN_PROGRESS":
        raise HTTPException(status_code=409, detail=f"Cannot end session in status {row.status}.")

    now = datetime.now(UTC)
    if row.start_time and now <= row.start_time:
        now = row.start_time + timedelta(seconds=1)

    row.end_time = now
    row.status = payload.status
    if row.start_time:
        elapsed_minutes = max(1, round((now - row.start_time).total_seconds() / 60))
        row.duration_minutes = elapsed_minutes

    session.flush()
    return row


def log_distraction_event(session: Session, payload: DistractionCreate) -> DistractionEvent:
    profile = ensure_profile(session)
    existing = session.scalar(
        sa.select(DistractionEvent).where(
            DistractionEvent.user_id == profile.id,
            DistractionEvent.client_key == payload.client_key,
        )
    )
    if existing:
        return existing

    focus = session.scalar(
        sa.select(FocusSession).where(
            FocusSession.id == payload.focus_session_id,
            FocusSession.user_id == profile.id,
        )
    )
    if not focus:
        raise HTTPException(status_code=404, detail="Focus session not found.")

    row = DistractionEvent(
        user_id=profile.id,
        focus_session_id=payload.focus_session_id,
        start_at=payload.start_at,
        end_at=payload.end_at,
        app_package=payload.app_package,
        detection_source=payload.detection_source,
        detector_version=payload.detector_version,
        confidence=Decimal(str(payload.confidence)) if payload.confidence is not None else None,
        status="CONFIRMED",
        reviewed_at=datetime.now(UTC),
        client_key=payload.client_key,
    )
    session.add(row)
    session.flush()
    return row


def calculate_and_store_attention(session: Session, payload: AttentionCalculateRequest) -> AttentionScoreRead:
    profile = ensure_profile(session)

    existing = session.scalar(
        sa.select(AttentionScore).where(
            AttentionScore.user_id == profile.id,
            AttentionScore.calculation_key == payload.calculation_key,
        )
    )
    if existing:
        return _to_score_read(existing, task_priority=payload.task_priority)

    tz = ZoneInfo(payload.timezone)
    day_start = datetime.combine(payload.target_date, time.min, tzinfo=tz).astimezone(UTC)
    day_end = day_start + timedelta(days=1)

    sessions = list(
        session.scalars(
            sa.select(FocusSession).where(
                FocusSession.user_id == profile.id,
                FocusSession.start_time >= day_start,
                FocusSession.start_time < day_end,
            )
        )
    )

    distractions = list(
        session.scalars(
            sa.select(DistractionEvent).where(
                DistractionEvent.user_id == profile.id,
                DistractionEvent.start_at >= day_start,
                DistractionEvent.start_at < day_end,
                DistractionEvent.status != "IGNORED",
            )
        )
    )

    finished_sessions = [s for s in sessions if s.status in ("COMPLETED", "CANCELLED", "ABANDONED")]
    completed_sessions = [s for s in sessions if s.status == "COMPLETED"]

    total_finished = len(finished_sessions)
    completion_rate = round(len(completed_sessions) / total_finished, 4) if total_finished > 0 else 0.0

    focus_seconds_list = []
    for s in completed_sessions:
        if s.start_time and s.end_time:
            focus_seconds_list.append((s.end_time - s.start_time).total_seconds())
        elif s.duration_minutes:
            focus_seconds_list.append(s.duration_minutes * 60.0)

    avg_focus_seconds = round(sum(focus_seconds_list) / len(focus_seconds_list), 3) if focus_seconds_list else 0.0
    avg_focus_minutes = int(round(avg_focus_seconds / 60.0))

    distraction_count = len(distractions)
    total_distraction_seconds = int(
        sum(max(0.0, (d.end_at - d.start_at).total_seconds()) for d in distractions)
    )

    if total_finished == 0 and distraction_count == 0:
        raw_score = 50
        confidence = 0.25
        explanation = "No focus sessions recorded for this date; baseline neutral score assigned."
    else:
        benchmark = float(ATTENTION_RULES["deep_focus_benchmark_minutes"])
        duration_factor = min(1.0, (avg_focus_seconds / 60.0) / benchmark)
        base_score = (completion_rate * 60.0) + (duration_factor * 40.0)
        distraction_penalty = min(40.0, (distraction_count * 4.0) + (total_distraction_seconds / 60.0) * 0.5)
        raw_score = int(round(max(0.0, min(100.0, base_score - distraction_penalty))))
        confidence = round(min(0.98, 0.45 + (total_finished * 0.12)), 4)
        explanation = (
            f"Calculated from {total_finished} session(s) ({len(completed_sessions)} completed, "
            f"completion rate {completion_rate:.0%}) and {distraction_count} distraction(s)."
        )

    level = _classify_level(raw_score)

    prev_score_row = session.scalar(
        sa.select(AttentionScore)
        .where(
            AttentionScore.user_id == profile.id,
            AttentionScore.target_date < payload.target_date,
            AttentionScore.score.is_not(None),
        )
        .order_by(AttentionScore.target_date.desc(), AttentionScore.calculated_at.desc())
        .limit(1)
    )
    prev_score_val = float(prev_score_row.score) if (prev_score_row and prev_score_row.score is not None) else None

    trend_delta = ATTENTION_RULES["trend_delta"]
    if prev_score_val is not None:
        diff = raw_score - prev_score_val
        if diff >= trend_delta:
            trend: AttentionTrend = "IMPROVING"
        elif diff <= -trend_delta:
            trend = "DECLINING"
        else:
            trend = "STABLE"
    else:
        trend = "STABLE"

    patterns = _detect_patterns(
        score=raw_score,
        prev_score=prev_score_val,
        avg_focus_minutes=avg_focus_minutes,
        distraction_count=distraction_count,
    )
    recommendation = _build_recommendation(
        score=raw_score,
        level=level,
        patterns=patterns,
        task_priority=payload.task_priority,
    )

    record = AttentionScore(
        user_id=profile.id,
        target_date=payload.target_date,
        timezone=payload.timezone,
        status="ok",
        score=Decimal(str(raw_score)),
        attention_level=level,
        confidence=Decimal(str(confidence)),
        average_focus_seconds=Decimal(str(avg_focus_seconds)),
        distraction_count=distraction_count,
        total_distraction_seconds=total_distraction_seconds,
        focus_completion_rate=Decimal(str(completion_rate)),
        trend=trend,
        calculation_key=payload.calculation_key,
        calculation_version=CALCULATION_VERSION,
        input_schema_version=1,
        input_snapshot={
            "target_date": str(payload.target_date),
            "timezone": payload.timezone,
            "task_priority": payload.task_priority,
            "sessions_analyzed": total_finished,
            "completed_sessions": len(completed_sessions),
            "distractions_analyzed": distraction_count,
            "detected_patterns": patterns,
            "recommendation": recommendation.model_dump(mode="json"),
        },
        explanation=explanation,
    )
    session.add(record)
    session.flush()
    return _to_score_read(record, task_priority=payload.task_priority)


def get_latest_attention_output(
    session: Session,
    target_date: date | None = None,
    task_priority: TaskPriority = "MEDIUM",
) -> AttentionEngineOutput:
    """Returns the exact JSON contract needed by Scheduler, Decision Engine & Dynamic Rescheduling."""
    profile = ensure_profile(session)
    stmt = sa.select(AttentionScore).where(
        AttentionScore.user_id == profile.id,
        AttentionScore.status == "ok",
    )
    if target_date:
        stmt = stmt.where(AttentionScore.target_date == target_date)
    stmt = stmt.order_by(AttentionScore.target_date.desc(), AttentionScore.calculated_at.desc()).limit(1)

    row = session.scalar(stmt)
    if not row or row.score is None or row.attention_level is None:
        default_rec = _build_recommendation(
            score=50,
            level="MEDIUM",
            patterns=["NORMAL"],
            task_priority=task_priority,
        )
        return AttentionEngineOutput(
            attention_score=50,
            attention_level="MEDIUM",
            confidence_score=0.25,
            current_focus_capacity="MEDIUM",
            average_focus_duration=0,
            distraction_count=0,
            distraction_duration=0,
            focus_completion_rate=0.0,
            attention_trend="STABLE",
            detected_patterns=["NORMAL"],
            recommendation=default_rec,
        )

    score_int = int(round(float(row.score)))
    level: AttentionLevel = row.attention_level  # type: ignore[assignment]
    avg_minutes = int(round(float(row.average_focus_seconds or 0) / 60.0))
    dist_minutes = int(round((row.total_distraction_seconds or 0) / 60.0))
    patterns = _extract_patterns(row, score_int, avg_minutes)
    rec = _build_recommendation(
        score=score_int,
        level=level,
        patterns=patterns,
        task_priority=task_priority,
        updated_at=row.calculated_at,
    )

    return AttentionEngineOutput(
        attention_score=score_int,
        attention_level=level,
        confidence_score=round(float(row.confidence or 0.5), 2),
        current_focus_capacity=level,
        average_focus_duration=avg_minutes,
        distraction_count=row.distraction_count or 0,
        distraction_duration=dist_minutes,
        focus_completion_rate=round(float(row.focus_completion_rate or 0.0), 2),
        attention_trend=(row.trend or "STABLE"),  # type: ignore[arg-type]
        detected_patterns=patterns,
        recommendation=rec,
    )


def get_focus_recommendation(
    session: Session,
    task_priority: TaskPriority = "MEDIUM",
) -> FocusRecommendation:
    output = get_latest_attention_output(session, task_priority=task_priority)
    assert output.recommendation is not None
    return output.recommendation


def get_attention_history(session: Session, days: int = 14) -> AttentionHistoryResponse:
    profile = ensure_profile(session)
    cutoff = datetime.now(UTC).date() - timedelta(days=days)
    rows = list(
        session.scalars(
            sa.select(AttentionScore)
            .where(
                AttentionScore.user_id == profile.id,
                AttentionScore.status == "ok",
                AttentionScore.score.is_not(None),
                AttentionScore.target_date >= cutoff,
            )
            .order_by(AttentionScore.target_date.desc(), AttentionScore.calculated_at.desc())
        )
    )

    # Keep latest calculation per date
    by_date: dict[date, AttentionScore] = {}
    for r in rows:
        if r.target_date not in by_date:
            by_date[r.target_date] = r

    ordered = [by_date[d] for d in sorted(by_date.keys(), reverse=True)]
    points: list[AttentionHistoryPoint] = []
    for r in ordered:
        points.append(
            AttentionHistoryPoint(
                target_date=r.target_date,
                attention_score=int(round(float(r.score or 0))),
                attention_level=(r.attention_level or "MEDIUM"),  # type: ignore[arg-type]
                average_focus_duration=int(round(float(r.average_focus_seconds or 0) / 60.0)),
                distraction_count=r.distraction_count or 0,
                focus_completion_rate=round(float(r.focus_completion_rate or 0.0), 2),
                attention_trend=(r.trend or "STABLE"),  # type: ignore[arg-type]
            )
        )

    daily_trend: AttentionTrend = points[0].attention_trend if points else "STABLE"
    last_7 = points[:7]
    prev_7 = points[7:14]

    weekly_avg = round(sum(p.attention_score for p in last_7) / len(last_7), 2) if last_7 else 50.0
    if last_7 and prev_7:
        prev_avg = sum(p.attention_score for p in prev_7) / len(prev_7)
        diff = weekly_avg - prev_avg
        if diff >= ATTENTION_RULES["trend_delta"]:
            weekly_trend: AttentionTrend = "IMPROVING"
        elif diff <= -ATTENTION_RULES["trend_delta"]:
            weekly_trend = "DECLINING"
        else:
            weekly_trend = "STABLE"
    else:
        weekly_trend = daily_trend

    return AttentionHistoryResponse(
        daily_trend=daily_trend,
        weekly_trend=weekly_trend,
        weekly_average_score=weekly_avg,
        records=points,
    )


def _extract_patterns(row: AttentionScore, score_int: int, avg_minutes: int) -> list[DetectedPattern]:
    snap = row.input_snapshot or {}
    saved = snap.get("detected_patterns")
    if isinstance(saved, list) and saved:
        return saved  # type: ignore[return-value]
    return _detect_patterns(
        score=score_int,
        prev_score=None,
        avg_focus_minutes=avg_minutes,
        distraction_count=row.distraction_count or 0,
    )


def _to_score_read(row: AttentionScore, task_priority: TaskPriority = "MEDIUM") -> AttentionScoreRead:
    score_int = int(round(float(row.score or 0)))
    avg_minutes = int(round(float(row.average_focus_seconds or 0) / 60.0))
    dist_minutes = int(round((row.total_distraction_seconds or 0) / 60.0))
    level: AttentionLevel = (row.attention_level or "MEDIUM")  # type: ignore[assignment]
    patterns = _extract_patterns(row, score_int, avg_minutes)
    rec = _build_recommendation(
        score=score_int,
        level=level,
        patterns=patterns,
        task_priority=task_priority,
        updated_at=row.calculated_at,
    )

    return AttentionScoreRead(
        id=row.id,
        user_id=row.user_id,
        target_date=row.target_date,
        timezone=row.timezone,
        status=row.status,
        attention_score=score_int,
        attention_level=level,
        confidence_score=round(float(row.confidence or 0.5), 2),
        current_focus_capacity=level,
        average_focus_duration=avg_minutes,
        distraction_count=row.distraction_count or 0,
        distraction_duration=dist_minutes,
        focus_completion_rate=round(float(row.focus_completion_rate or 0.0), 2),
        attention_trend=(row.trend or "STABLE"),  # type: ignore[arg-type]
        detected_patterns=patterns,
        recommendation=rec,
        explanation=row.explanation,
        calculated_at=row.calculated_at,
    )