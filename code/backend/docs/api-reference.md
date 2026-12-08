# Sprint 1 API reference

Base URL: `http://127.0.0.1:8000/api/v1` for local development. Swagger: `/docs`; ReDoc: `/redoc`; OpenAPI: `/openapi.json` and exported docs/openapi.json. Every operation includes request/response examples, validation and errors. No Flutter code or integration is included.

Public endpoints: health, register, verify-otp, resend-otp, login, refresh. All others require `Authorization: Bearer ACCESS_TOKEN`. Never submit user_id, generated IDs, timestamps, task status, or event source/status. Obtain current user/profile identity from authenticated responses, not a request body.

## Routes and contracts

| Method | URL | Request/example | Success response |
|---|---|---|---|
| GET | `/health` | No body | 200 `{"status":"ok"}` |
| GET | `/health/ready` | No body | 200 `{"status":"ready"}`; restricted DB/RLS check |
| POST | `/auth/register` | Auth example below; optional username/full_name | 201 AuthResponse; session may be null for email confirmation |
| POST | `/auth/verify-otp` | `{"email":"student@example.com","token":"012345"}`; no bearer | 200 AuthResponse with verified session; own profile/default preferences provisioned |
| POST | `/auth/resend-otp` | `{"email":"student@example.com"}`; no bearer | 202 `{"status":"accepted","message":"If this email has an unconfirmed account, a verification code will be sent."}` |
| POST | `/auth/login` | Email/password Auth example | 200 AuthResponse |
| POST | `/auth/refresh` | `{"refresh_token":"REFRESH_TOKEN"}` | 200 AuthResponse with rotated session |
| GET | `/profiles/me` | Bearer, no body | 200 ProfileRead; missing own profile provisioned idempotently |
| PATCH | `/profiles/me` | `{"full_name":"Student Name"}` | 200 updated ProfileRead |
| GET | `/preferences/me` | Bearer, no body | 200 PreferencesRead |
| PATCH | `/preferences/me` | Preferences example below | 200 updated PreferencesRead |
| POST | `/tasks` | Task example below | 201 TaskRead |
| GET | `/tasks` | `?limit=50&offset=0&category=STUDY` | 200 Page of TaskRead |
| GET | `/tasks/{task_id}` | UUID path, no body | 200 TaskRead |
| PATCH | `/tasks/{task_id}` | `{"priority":5}` | 200 updated TaskRead |
| DELETE | `/tasks/{task_id}` | UUID path, no body | 204, empty body |
| POST | `/events` | ONCE/WEEKLY example below | 201 EventRead |
| GET | `/events` | `?limit=50&recurrence_type=WEEKLY` | 200 Page of EventRead (stored rules) |
| GET | `/events/{event_id}` | UUID path, no body | 200 EventRead |
| PATCH | `/events/{event_id}` | `{"title":"Updated lecture"}` | 200 updated EventRead |
| DELETE | `/events/{event_id}` | UUID path, no body | 204, empty body; whole weekly rule |
| PUT | `/energy/sleep-schedule` | Sleep schedule PUT example below | 200 SleepScheduleRead; creates or replaces schedule, always sets is_active=true |
| GET | `/energy/sleep-schedule` | Bearer, no body | 200 SleepScheduleRead; 404 if no schedule exists |
| PATCH | `/energy/sleep-schedule/toggle` | `{"is_active":false}` | 200 updated SleepScheduleRead; 404 if no schedule exists |
| DELETE | `/energy/sleep-schedule` | Bearer, no body | 204, empty body; disables schedule (sets is_active=false), 404 if none |
| POST | `/energy/sleep/sessions` | Session create example below | 201 SleepSessionRead; manual session entry |
| GET | `/energy/sleep/sessions` | `?limit=50&offset=0&status=confirmed` | 200 Page of SleepSessionRead |
| GET | `/energy/sleep/pending-confirmation` | Bearer, no body | 200 list of SleepSessionRead awaiting confirmation |
| GET | `/energy/sleep/sessions/{id}` | UUID path, no body | 200 SleepSessionRead; 404 if not found or other user |
| PATCH | `/energy/sleep/sessions/{id}/confirm` | `{"status":"confirmed"}` or corrections | 200 updated SleepSessionRead |
| DELETE | `/energy/sleep/sessions/{id}` | UUID path, no body | 204, empty body; cascade deletes ratings |
| POST | `/energy/sleep/sessions/{id}/quality` | `{"rating":4}` | 201 SleepQualityRead |
| PATCH | `/energy/sleep/sessions/{id}/quality` | `{"rating":5}` | 200 updated SleepQualityRead |
| GET | `/energy/sleep/quality/history` | `?limit=50&date_from=2026-11-01` | 200 Page of SleepQualityHistoryItem |
| POST | `/energy/sleep/signals/sync` | Signals sync example below | 200 SignalSyncResponse; idempotent screen usage signals ingestion |
| POST | `/energy/sleep/estimate` | Estimate example below | 201/200 SleepEstimateResponse; deterministic candidate estimation |
| PUT | `/energy/recovery/strategy` | Strategy PUT example below | 200 RecoveryStrategyRead; creates or replaces strategy, re-enables is_active |
| GET | `/energy/recovery/strategy` | Bearer, no body | 200 RecoveryStrategyRead; 404 if no strategy configured |
| POST | `/energy/recovery/sessions/start` | Optional `{"started_at":"..."}` | 201 FocusSessionRead; starts session IN_PROGRESS |
| POST | `/energy/recovery/sessions/{id}/finish` | `{"status":"COMPLETED"}` | 200 FocusSessionRead; CAS update to finish session |
| GET | `/energy/recovery/sessions` | `?limit=50&status=COMPLETED` | 200 Page of FocusSessionRead |
| GET | `/energy/recovery/periods` | `?limit=50&source=DETECTED` | 200 Page of RecoveryPeriodRead |
| POST | `/energy/recovery/detect` | Detect example below | 200 RecoveryDetectResponse; idempotent recovery breaks detection and score |
| GET | `/energy/recovery/summary` | `?date=2026-11-22&timezone=UTC` | 200 RecoverySummaryResponse; focus and recovery day summary |
| POST | `/energy/calculate` | Calculate example below | 200 EnergyScoreRead; calculate and persist daily score |
| GET | `/energy/current` | Bearer, no body | 200 EnergyScoreRead; 404 if no score stored |
| GET | `/energy/history` | `?limit=50&offset=0&status=ok` | 200 Page of EnergyScoreRead; newest target_date first |
| GET | `/energy/daily-summary` | `?date=2026-11-22&timezone=UTC` | 200 DailySummaryResponse; read-only daily summary |
| GET | `/energy/explanation/{id}` | UUID path, no body | 200 EnergyExplanationRead; 404 if not found or other user |
| POST | `/energy/feedback` | `{"target_date":"2026-11-22","felt_energy":4}` | 200 EnergyFeedbackRead; 404 if no `ok` score for date |
| GET | `/energy/feedback` | `?limit=50&offset=0&date_from=2026-11-01` | 200 Page of EnergyFeedbackRead; newest target_date first |
| GET | `/energy/revisions` | `?target_date=2026-11-22&limit=50&offset=0` | 200 Page of EnergyScoreRevisionRead; newest first |
| POST | `/energy/data/erase` | `{"confirm":"DELETE_ENERGY_DATA"}` | 200 with deletion counts and the retained table names |

## Authentication example

Registration checks the existing Supabase Auth accounts before submitting signup. An existing email, confirmed or unconfirmed, returns **409** with `email_already_registered`; use login or resend-otp instead. This server-side lookup requires `SUPABASE_SERVICE_ROLE_KEY` in ignored `.env` and uses it only for the read-only Auth Admin endpoint, never application CRUD. `SUPABASE_PUBLIC_KEY` (or `SUPABASE_ANON_KEY`) remains the key for signup/login/verify/resend. If the private lookup cannot run, registration fails closed with 503 `registration_check_unavailable`. Email comparison is case-insensitive; the filtered lookup is bounded to 100 results and a full unmatched page fails closed. Supabase remains responsible for account uniqueness under concurrent signup. Returning an explicit 409 discloses account existence as requested; apply ingress rate limits to this public route.

`POST /auth/resend-otp` calls Supabase `/auth/v1/resend` with the server-controlled type `signup`. It requires neither an access token nor the private lookup key and performs no application database work. Existing unconfirmed accounts receive a code; confirmed or absent accounts get the same accepted response without mail or account creation. Respect 429/Retry-After; other failures are 422 malformed input, 400 provider rejection, 502 invalid/provider response, and 503 missing public Auth configuration or connectivity. Resend uses the same **Confirm signup** template as initial registration; there is no separate Supabase resend template.

```json
{"email":"student@example.com","password":"EXAMPLE_PASSWORD_REPLACE_ME","full_name":"Student Name"}
```

Only register accepts full_name/username; login accepts email/password. Registration password is 8–1024 characters; login is 1–1024; email has basic format and max 320 validation, with final validation delegated to Supabase. Confirmation-required signup returns `session: null`; submit the emailed code to `/auth/verify-otp`. The token must be a string containing exactly six ASCII digits; leading zeros are preserved. The backend fixes the verification type to `signup`; callers cannot supply another type. Successful verification returns the session below and provisions the own profile/default preferences. Profile metadata is validated and retained on first successful verification or verified login. An already claimed optional username leaves the new profile username null; update it later through profile PATCH.

For the hosted project, keep **Authentication → Sign In / Providers → Email → Confirm email** enabled. Set **Email OTP length** to **6** if the dashboard exposes this setting; the project must issue six-digit codes to match this endpoint. Configure **Email OTP Expiration** to your chosen duration, for example 600 seconds. In **Authentication → Email Templates → Confirm signup**, set the subject to `Your DAYLI verification code` and paste all of [the DAYLI HTML template](email-templates/dayli-signup-otp.html). The template uses `{{ .Token }}` and has no confirmation link. This is signup confirmation; the password login flow remains available. No application database URL, table, policy, trigger, or migration changes are needed. Dashboard settings are manual and were not applied by the agent.

Manual order: register → read the signup email → verify-otp → authorize Swagger with the returned access token → retrieve `/profiles/me` and `/preferences/me`. An incorrect, expired or reused code returns 401 with `invalid_otp`; malformed code/email or extra fields returns 422. Provider throttling returns 429; unavailable Auth/database dependencies return 503, and an invalid/unverifiable provider session returns 502. If Supabase confirms the code but database onboarding fails, log in with the original password once the database is available rather than reusing the consumed code. Supabase owns code generation, expiry and verification; the backend does not store OTPs.

To manually check duplicates and resending: register a new email once; submit register again with that email and expect 409; submit resend-otp with the email and expect 202; verify the code from the received email. After confirmation, register still returns 409 and resend returns 202 without another signup email. Do not interpret accepted as proof that mail was delivered. No real signup, resend, or OTP verification was executed by the agent.

```json
{
  "user":{"id":"00000000-0000-4000-8000-000000000001","email":"student@example.com"},
  "session":{"access_token":"ACCESS_TOKEN","refresh_token":"REFRESH_TOKEN","token_type":"bearer","expires_in":3600,"expires_at":1794823200},
  "confirmation_required":false
}
```

Tokens here are placeholders. Keep them private. Replace the refresh token after each successful refresh; refresh can succeed while application DB is unavailable. Auth APIs and responses use Cache-Control: no-store. Invalid credentials use a generic 401; upstream details are not exposed. Authentication/provider rate limits return 429, with Retry-After when supplied. The backend intentionally leaves rate limiting to Supabase/provider and deployment ingress; it adds no distributed rate-limit store.

## Profile and preferences examples

```json
{"id":"00000000-0000-4000-8000-000000000001","username":null,"full_name":"Student Name","created_at":"2026-11-16T08:00:00Z","updated_at":"2026-11-16T08:00:00Z"}
```

Username is optional, case-sensitive unique, max 100, and cannot be blank/padded. Full name is optional, max 200 and cannot be whitespace-only. Null clears either; owner/ID/timestamps cannot be edited.

Preferences PATCH example:

```json
{"timezone":"Africa/Cairo","notifications_enabled":true,"preferred_work_start":"09:00:00","preferred_work_end":"17:00:00"}
```

Preferences response:

```json
{"preference_id":"00000000-0000-4000-8000-000000000001","user_id":"00000000-0000-4000-8000-000000000001","timezone":"Africa/Cairo","notifications_enabled":true,"preferred_work_start":"09:00:00","preferred_work_end":"17:00:00","updated_at":"2026-11-16T08:00:00Z"}
```

Timezone must be supported IANA/UTC. Notifications is a JSON boolean. Work times use HH:MM:SS without offsets/fractions: both null or both non-null and unequal. Earlier end means overnight. PATCH validates combined old/new values, so clear both endpoints together.

## Task example and validation

```json
{"title":"Finish assignment","task_type":"FLEXIBLE","deadline":"2026-11-20T18:00:00+02:00","estimated_duration_minutes":60,"category":"STUDY","priority":5,"context":"Chapter 2"}
```

TaskRead adds task_id, verified user_id, status UNSCHEDULED, created_at/updated_at, and null fixed endpoints for FLEXIBLE. Every GET/PATCH returns this same shape; lists wrap it in Page. Titles are nonblank/max 500; context nullable/max 500. Categories are STUDY, WORK, PERSONAL, HEALTH, MEETING. Duration is positive integer minutes; priority is integer 1–5 (5 highest), never a calculated score. Deadline is optional and may be in the past; any supplied timestamp needs an offset and is returned in UTC.

FIXED also requires fixed_start_at and fixed_end_at, both offset-aware, end > start. FLEXIBLE requires both null. Switch FIXED to FLEXIBLE atomically:

```json
{"task_type":"FLEXIBLE","fixed_start_at":null,"fixed_end_at":null}
```

Lists additionally filter task_type, priority, deadline_from and deadline_to; deadline bounds are inclusive. Required fields cannot be explicitly null. Status/ID/owner/timestamps are output-only.

## Event examples and validation

ONCE:

```json
{"title":"Lecture","category":"STUDY","location":"Room 2","start_at":"2026-11-16T09:00:00+02:00","end_at":"2026-11-16T10:00:00+02:00"}
```

WEEKLY overnight work/university timetable:

```json
{"title":"Weekly shift","category":"WORK","recurrence_type":"WEEKLY","recurrence_first_date":"2026-11-16","recurrence_until_date":"2026-12-28","recurrence_start_time":"22:00:00","recurrence_end_time":"06:00:00","recurrence_end_day_offset":1,"recurrence_timezone":"Africa/Cairo","weekday":1}
```

EventRead returns the submitted shape with event_id, verified user_id, source MANUAL, status SAVED, created_at/updated_at and every unused shape field null. Weekday is derived (ISO Monday=1..Sunday=7); optional input must match first date. ONCE requires timestamp endpoints and no weekly fields; WEEKLY requires local rule fields and no one-time endpoints. Until is optional and cannot precede first date. Offset 0 is same-day; 1 is next-day/overnight, including explicit 24-hour local intervals. Multi-weekday timetables use separate rules.

First and bounded final endpoints reject DST ambiguity/nonexistence. The backend does not expand all intervening/future occurrences; consumers must resolve each interpreted endpoint in its timezone and validate positive UTC duration. Changing preferences timezone does not move an existing rule. PATCH changes the whole rule and must clear incompatible fields when switching recurrence type. A lecture/shift is an Event and never creates a duplicate Task.

## Sleep schedule examples and validation

PUT request body (`extra='forbid'`, `user_id` forbidden):

```json
{"bedtime":"23:00","wake_time":"07:00","timezone":"Africa/Cairo","repeat_days":[0,1,2,3,4,5,6],"bedtime_reminder_enabled":true,"reminder_minutes_before":15,"wake_alarm_enabled":true}
```

SleepScheduleRead response:

```json
{
  "id":"00000000-0000-4000-8000-000000000001",
  "bedtime":"23:00:00",
  "wake_time":"07:00:00",
  "timezone":"Africa/Cairo",
  "repeat_days":[0,1,2,3,4,5,6],
  "bedtime_reminder_enabled":true,
  "reminder_minutes_before":15,
  "wake_alarm_enabled":true,
  "is_active":true,
  "created_at":"2026-11-21T15:00:00Z",
  "updated_at":"2026-11-21T15:00:00Z"
}
```

`PUT /energy/sleep-schedule` creates or replaces the caller's schedule (one row per user; safe under concurrent requests relying on `uq_sleep_schedules_user_id`). PUT always sets `is_active=true` (re-enabling a disabled schedule).

Validation:
- `bedtime` and `wake_time` are `HH:MM(:SS)` local wall times without UTC offset or microseconds, and must differ. Overnight schedules (`bedtime > wake_time`) are valid.
- `timezone` must be a valid IANA timezone name without leading or trailing spaces.
- `repeat_days` is a non-empty list of strict integers `0..6`, deduplicated and stored sorted.
- `reminder_minutes_before` between 0 and 180 (default 15).
- `bedtime_reminder_enabled` and `wake_alarm_enabled` are strict booleans (default true).
- Extra fields and `user_id` in the body are rejected with 422.

Toggle and disable:
- `PATCH /energy/sleep-schedule/toggle` accepts `{"is_active": bool}` (strict boolean). Returns updated `SleepScheduleRead`; returns 404 if no schedule exists.
- `DELETE /energy/sleep-schedule` disables the schedule (sets `is_active=false`, keeps settings). Returns 204 with empty body. Idempotent on already-disabled schedule; returns 404 if no schedule exists.

## Sleep sessions and quality examples and validation

Manual session entry (`POST /energy/sleep/sessions`):

```json
{"start_time":"2026-11-20T21:00:00Z","end_time":"2026-11-21T05:00:00Z","timezone":"Africa/Cairo"}
```

SleepSessionRead response:

```json
{
  "id":"00000000-0000-4000-8000-000000000001",
  "start_time":"2026-11-20T21:00:00Z",
  "end_time":"2026-11-21T05:00:00Z",
  "duration_minutes":480,
  "timezone":"Africa/Cairo",
  "sleep_date":"2026-11-21",
  "source":"manual",
  "confidence":1.0,
  "status":"confirmed",
  "created_at":"2026-11-21T05:00:00Z",
  "updated_at":"2026-11-21T05:00:00Z",
  "quality_rating":null,
  "quality_score":null
}
```

Validation and rules for sessions:
- `start_time` and `end_time` must be timezone-aware (instant) with `end_time > start_time`.
- `duration_minutes` must be between 30 minutes and 24 hours (1440 minutes). Stored in UTC.
- `duration_minutes` is computed using integer microseconds and `Decimal ROUND_HALF_UP` satisfying PostgreSQL CHECK constraint.
- `sleep_date` is the local calendar date of `end_time` resolved in the session's IANA `timezone`.
- Server sets `source='manual'`, `status='confirmed'`, and `confidence=1.0`.
- 409 is returned on duplicate interval (`user_id, start_time, end_time`) or if a non-rejected session already exists for that `sleep_date`.
- Rejecting a session frees its `sleep_date` so a new session can be recorded for that date.
- Confirm/edit (`PATCH /energy/sleep/sessions/{id}/confirm`) accepts `confirmed` or `rejected` with optional `start_time`, `end_time`, and `timezone` on confirmation. Editing an Android estimate returns status `corrected` and preserves the original estimate and detector version. The returned duration and sleep date follow the confirmed timestamps and timezone. A rejected session can be rejected again, and trying to confirm it returns 409. A confirmed or corrected session cannot be rejected.
- Hard delete (`DELETE /energy/sleep/sessions/{id}`) returns 204 and cascade deletes any associated quality ratings.

Quality rating (`POST /energy/sleep/sessions/{id}/quality`):

```json
{"rating":4}
```

SleepQualityRead response:

```json
{
  "session_id":"00000000-0000-4000-8000-000000000001",
  "rating":4,
  "quality_score":75.0,
  "created_at":"2026-11-21T05:30:00Z",
  "updated_at":"2026-11-21T05:30:00Z"
}
```

Validation and rules for quality:
- `rating` must be a strict integer between 1 and 5. Booleans, floats, strings, 0, and numbers > 5 are rejected with 422.
- Session must be `confirmed` or `corrected`. Rating a pending or rejected session returns 409.
- Submitting a second rating returns 409. Use `PATCH /energy/sleep/sessions/{id}/quality` to update an existing rating.
- Quality score is normalized to {0.0, 25.0, 50.0, 75.0, 100.0} via `normalize_sleep_quality`.
- The database `notes` column is not exposed in any API contract.
- Quality history (`GET /energy/sleep/quality/history`) returns a paginated list (`Page[SleepQualityHistoryItem]`), newest first, with optional `date_from` and `date_to` bounds.
- Hard delete (`DELETE /energy/sleep/sessions/{id}`) cascades in PostgreSQL to automatically delete both child quality ratings and any linked usage signals (`fk_sleep_usage_signals_session ON DELETE CASCADE`).

## Sleep signals sync and estimation examples and validation

Signals sync request (`POST /energy/sleep/signals/sync`):

```json
{
  "timezone": "Africa/Cairo",
  "device_id": "00000000-0000-4000-8000-000000000001",
  "screen_events": [
    {"event_type": "SCREEN_NON_INTERACTIVE", "timestamp": "2026-11-20T21:30:00Z", "client_event_id": "00000000-0000-4000-8000-000000000002"},
    {"event_type": "SCREEN_INTERACTIVE", "timestamp": "2026-11-21T05:30:00Z", "client_event_id": "00000000-0000-4000-8000-000000000003"}
  ],
  "date": "2026-11-21"
}
```

SignalSyncResponse:

```json
{"received": 2, "inserted": 2, "duplicates": 0}
```

Validation and rules for signals sync:
- `event_type` is restricted to the privacy whitelist: `SCREEN_INTERACTIVE`, `SCREEN_NON_INTERACTIVE`, `KEYGUARD_SHOWN`, `KEYGUARD_HIDDEN`. All other values or application identifiers are rejected with 422.
- `screen_events` must contain between 1 and 5000 items. Empty lists or >5000 items are rejected with 422.
- `timestamp` must be timezone-aware. Timestamps in the future (>5 minutes clock skew) or older than 14 days (aligned with the provisional `signal_max_age` retention window) are rejected with 422.
- Retry with the same `device_id` and `client_event_id` per signal. The server normalizes event times to UTC and returns 409 if a client event ID for that device is reused with a different type or instant.
- Older clients can omit the IDs. The server supplies a user-scoped device ID and derives the event ID from the event type and UTC instant. New signals are stored with `session_id=null`.

Sleep estimate request (`POST /energy/sleep/estimate`):

```json
{
  "target_date": "2026-11-21",
  "timezone": "Africa/Cairo"
}
```

SleepEstimateResponse (created candidate):

```json
{
  "status": "estimated",
  "created": true,
  "session": {
    "id": "00000000-0000-4000-8000-000000000001",
    "start_time": "2026-11-20T21:30:00Z",
    "end_time": "2026-11-21T05:30:00Z",
    "duration_minutes": 480,
    "timezone": "Africa/Cairo",
    "sleep_date": "2026-11-21",
    "source": "android_usage",
    "confidence": 0.75,
    "status": "pending_confirmation",
    "created_at": "2026-11-21T06:00:00Z",
    "updated_at": "2026-11-21T06:00:00Z",
    "quality_rating": null,
    "quality_score": null
  }
}
```

Validation and rules for estimation:
- `target_date` is the user's local wake-up date. Rejected with 422 if > user's local today + 1 day or older than 14 days (aligned with the provisional `signal_max_age` retention window).
- If a non-rejected session already exists for `target_date`, returns 200 with `status="existing"`, `created=false`, and the existing `session`.
- If device evidence is insufficient for candidate detection, returns 200 with `status="insufficient_data"`, `created=false`, and `session=null`.
- When a candidate is detected, creates a `SleepSession` (`source='android_usage'`, `status='pending_confirmation'`, `confidence=candidate.confidence_score`, `duration_minutes=candidate.duration_minutes`) and returns 201 with `status="estimated"`, `created=true`.
- Linking signals: updates rows in the search window where `session_id IS NULL` OR where the linked session has `status='rejected'` using a window predicate UPDATE (`user_id` and search window range). Signals linked to another non-rejected session are never stolen.
- If a rejected session is re-estimated, the rejected session freed the date and its signals are re-linked to the new estimated session.

## Recovery endpoints examples and validation

Strategy PUT (`PUT /energy/recovery/strategy`):

```json
{"strategy_type":"POMODORO"}
```

Or custom strategy:

```json
{"strategy_type":"CUSTOM","work_duration_minutes":50,"break_duration_minutes":10,"long_break_duration_minutes":30,"long_break_after_sessions":3}
```

Response (`RecoveryStrategyRead`):

```json
{
  "id":"00000000-0000-4000-8000-000000000001",
  "strategy_type":"POMODORO",
  "work_duration_minutes":25,
  "break_duration_minutes":5,
  "long_break_duration_minutes":20,
  "long_break_after_sessions":4,
  "is_active":true,
  "created_at":"2026-11-22T10:00:00Z",
  "updated_at":"2026-11-22T10:00:00Z"
}
```

Rules and notes:
- `PUT /energy/recovery/strategy` creates or updates the caller's strategy row (safe under concurrency with `ON CONFLICT (user_id)`). PUT always re-enables `is_active=true`.
- An inactive strategy returns the same 409 `recovery_strategy_not_configured` as a missing strategy on `/detect`.
- For `POMODORO`: omitted duration values default to 25/5/20/4. Any other provided values are rejected with 422.
- For `CUSTOM`: all four duration fields are required. Strict integers: work 1–240, break 1–120, long break 1–240, long_break_after_sessions 1–12.
- Extra fields and user_id in the body are forbidden (422).

Focus session lifecycle:
- `POST /energy/recovery/sessions/start`: creates session with `status="IN_PROGRESS"`. Optional client `started_at` accepted only if timezone-aware, not > 5m in future and not older than 24 hours. Returns 409 if a session is already IN_PROGRESS (enforced via database partial unique index `uq_focus_sessions_user_in_progress`).
- `POST /energy/recovery/sessions/{id}/finish`: body `{"status":"COMPLETED|CANCELLED|ABANDONED","ended_at":optional}`. Atomic compare-and-set ensures only IN_PROGRESS sessions can be finished (409 if already finished, 404 for missing/other user). `ended_at` must be > start_time, not in future beyond 5 minutes, and session may not exceed 24 hours (422). Sets `duration_minutes` with `Decimal` `ROUND_HALF_UP` from integer microseconds.

Recovery detection (`POST /energy/recovery/detect`):

Request:
```json
{"date":"2026-11-22","timezone":"Africa/Cairo","workload_level":"MEDIUM"}
```

Response (`RecoveryDetectResponse`):
```json
{
  "data_status":"OBSERVED",
  "breaks":[
    {
      "index":1,
      "block_break_index":1,
      "start":"2026-11-22T08:25:00Z",
      "end":"2026-11-22T08:30:00Z",
      "raw_gap_minutes":5.0,
      "credited_recovery_minutes":5.0,
      "capped_recovery_minutes":5.0,
      "planned_duration_minutes":5,
      "classification":"TAKEN",
      "planned_break_kind":"SHORT_BREAK"
    }
  ],
  "observed_recovery_minutes":5.0,
  "planned_recovery_minutes":5.0,
  "missed_breaks":0,
  "shortened_breaks":0,
  "extended_breaks":0,
  "taken_breaks":1,
  "completion_ratio":1.0,
  "score":{"score":100.0,"level":"HIGH","deficit_minutes":0,"status":"ok"},
  "truncated":false
}
```

Detection rules:
- Concurrent detect requests are serialized per user using `SELECT ... FOR UPDATE` on the user's `recovery_strategies` row.
- Idempotently deletes caller's existing `source='DETECTED'` recovery periods in the local day window and inserts one period per observed break with credited recovery > 0 (MISSED breaks create no row; MANUAL, PLANNED, and FOCUS_TIMER rows are untouched).
- When fewer than 2 completed focus sessions exist, returns `data_status='UNKNOWN'`, score with `status='insufficient_data'`, and writes/deletes nothing.
- *Limitation*: `fixed_events` and `app_activity` are passed as empty/None for now; scheduler integration comes with the workload service in the Energy Score phase.

Day summary (`GET /energy/recovery/summary?date=...&timezone=...`):
- Returns `focus_sessions_completed`, `total_focus_minutes`, `in_progress` boolean, `recovery_minutes_by_source` (always containing all four keys: `FOCUS_TIMER`, `DETECTED`, `MANUAL`, `PLANNED` with 0 defaults), `total_recovery_minutes`, and `periods_count`.
- Local day boundaries are computed DST-safely using `app.core.timezones`.

## Energy score examples and validation

Energy calculation (`POST /energy/calculate`):

Request:
```json
{"target_date":"2026-11-22","timezone":"Africa/Cairo","calculation_key":"00000000-0000-4000-8000-000000000001"}
```

Response (`EnergyScoreRead`):
```json
{
  "id": "00000000-0000-4000-8000-000000000001",
  "target_date": "2026-11-22",
  "status": "ok",
  "energy_score": 85.0,
  "energy_level": "High",
  "confidence": 0.85,
  "sleep_duration": 8.0,
  "sleep_quality": 4,
  "workload_level": "Medium",
  "recovery_level": "High",
  "insights": [
    "High workload detected"
  ],
  "insight_details": [
    {"code": "HIGH_WORKLOAD", "message": "High workload detected"}
  ],
  "calculated_at": "2026-11-22T10:00:00Z"
}
```

When `status == "insufficient_data"` (e.g. no sleep session, unconfirmed sleep session, or missing required factor), `energy_score`, `energy_level`, and `confidence` are returned as `null` across all API responses:
```json
{
  "id": "00000000-0000-4000-8000-000000000001",
  "target_date": "2026-11-22",
  "status": "insufficient_data",
  "energy_score": null,
  "energy_level": null,
  "confidence": null,
  "sleep_duration": null,
  "sleep_quality": null,
  "workload_level": null,
  "recovery_level": null,
  "insights": [
    "Insufficient data to compute overall energy score",
    "No sleep data available for this date"
  ],
  "insight_details": [
    {"code": "INSUFFICIENT_DATA", "message": "Insufficient data to compute overall energy score"},
    {"code": "SLEEP_NO_DATA", "message": "No sleep data available for this date"}
  ],
  "calculated_at": "2026-11-22T10:00:00Z"
}
```

Explanation endpoint (`GET /energy/explanation/{id}`):
```json
{
  "id": "00000000-0000-4000-8000-000000000001",
  "target_date": "2026-11-22",
  "status": "ok",
  "energy_score": 85.0,
  "energy_level": "High",
  "confidence": 0.85,
  "sleep_duration": 8.0,
  "sleep_quality": 4,
  "workload_level": "Medium",
  "recovery_level": "High",
  "insights": ["High workload detected"],
  "insight_details": [{"code": "HIGH_WORKLOAD", "message": "High workload detected"}],
  "components": [
    {"name": "sleep", "score": 85.0, "weight_used": 0.5, "contribution": 42.5},
    {"name": "workload", "score": 75.0, "weight_used": 0.25, "contribution": 18.75},
    {"name": "recovery", "score": 95.0, "weight_used": 0.25, "contribution": 23.75}
  ],
  "confidence_breakdown": {
    "overall_confidence": 0.85,
    "status": "ok"
  },
  "algorithm_version": "energy-algo-2",
  "calculated_at": "2026-11-22T10:00:00Z"
}
```

Daily summary (`GET /energy/daily-summary?date=2026-11-22&timezone=Africa/Cairo`):
Read-only aggregation returning the stored energy score (or null), sleep summary (status, duration, rating, score), live workload metrics, and recovery summary. Note: in `workload`, `fixed_event_duration` includes the merged interval union of calendar events and `FIXED` tasks, while `total_task_duration` and `completed_task_duration` cover `FLEXIBLE` tasks only.

Architecture and Scheduler Coupling:
- See [energy-module.md](energy-module.md) for Energy table ownership, cross-module internal interfaces (`get_focus_summary` for `focus_sessions`, `get_daily_workload`, `get_current_energy`), and adapter coupling rules.
- Scheduler coupling is isolated strictly to `app/modules/energy/services/scheduler_adapter.py`.
- It executes only SELECT queries with verified owner filtering on `tasks` and `events`. Titles, locations, and personal text are never read into energy objects.
- `FIXED` tasks overlapping the local day are converted to clipped intervals and unioned with calendar event intervals so overlapping time is never double-counted (`fixed_event_duration` includes both calendar events and `FIXED` tasks).
- `FLEXIBLE` tasks count only when their deadline falls within the local day window. `total_task_duration` preserves the full task estimate, including estimates longer than a day.
- Workload `available_minutes` is derived from the user's active `sleep_schedule` when `target_date`'s weekday is in `repeat_days` (`clamp(1440 - sleep_window_minutes, 600, 1200)`), falling back to `960`.
- WEEKLY events expand in the event's timezone. Occurrences with nonexistent or ambiguous endpoints are skipped, matching Scheduler.
- Row reading is capped (limit+1). If tasks or events exceed limit, the workload factor is treated as unavailable with insight `WORKLOAD_TRUNCATED`.
- Each calculation appends a score with its calculation version, timezone, input snapshot and explanation. Supply the optional `calculation_key` to retry the same date and timezone without adding a score. Reusing the key for a different date or timezone returns 409.

## Energy feedback, revisions, retention, and data erasure

### Subjective feedback (`POST /energy/feedback` and `GET /energy/feedback`)

Request (`POST /energy/feedback`):
```json
{"target_date":"2026-11-22","felt_energy":4}
```

Response (`EnergyFeedbackRead`, HTTP 200 for both create and upsert update):
```json
{
  "id": "00000000-0000-4000-8000-000000000001",
  "target_date": "2026-11-22",
  "felt_energy": 4,
  "score_at_feedback": 85.0,
  "level_at_feedback": "High",
  "algorithm_version": "energy-algo-2",
  "created_at": "2026-11-22T12:00:00Z",
  "updated_at": "2026-11-22T12:00:00Z"
}
```

Rules:
- `felt_energy` must be a strict integer `1..5`; extra fields and `user_id` are rejected with 422.
- Requires an existing stored `energy_scores` row for `(user_id, target_date)` with `status="ok"`. Missing scores or `status="insufficient_data"` return 404.
- Idempotently upserts on `(user_id, target_date)`, snapshotting `score_at_feedback`, `level_at_feedback` (Title case in responses), and `algorithm_version` from the stored score.
- `GET /energy/feedback` returns `Page[EnergyFeedbackRead]` (`limit` 1–100 default 50, `offset` 0–1,000,000, no `COUNT` query), ordered newest `target_date` first, with optional `date_from` and `date_to` filters (422 if `date_to < date_from`).

### Energy score revisions (`GET /energy/revisions`)

Query parameters: optional `target_date`, `limit` (1–100, default 50), `offset` (0–1,000,000). Returns `Page[EnergyScoreRevisionRead]`, newest first:
```json
{
  "items": [
    {
      "id": "00000000-0000-4000-8000-000000000001",
      "target_date": "2026-11-22",
      "status": "ok",
      "energy_score": 85.0,
      "energy_level": "High",
      "confidence": 0.85,
      "algorithm_version": "energy-algo-2",
      "calculated_at": "2026-11-22T10:00:00Z"
    }
  ],
  "limit": 50,
  "offset": 0,
  "has_more": false
}
```
Results combine calculation versions with legacy revision records. When `status == "insufficient_data"`, `energy_score`, `energy_level`, and `confidence` are `null`.

### Energy data erasure (`POST /energy/data/erase`)

Request (`extra='forbid'`, exact literal required, else 422):
```json
{"confirm":"DELETE_ENERGY_DATA"}
```

Response (HTTP 200):
```json
{
  "deleted": {
    "energy_feedback": 1,
    "energy_score_revisions": 2,
    "energy_scores": 0,
    "recovery_periods": 3,
    "focus_sessions": 0,
    "recovery_strategies": 1,
    "sleep_quality_ratings": 1,
    "sleep_usage_signals": 12,
    "sleep_sessions": 1,
    "sleep_schedules": 1
  },
  "retained": ["energy_scores", "focus_sessions"]
}
```

Rules and client obligations:
- Deletes the caller's mutable Energy records in one transaction and gives existing scores a deletion deadline 30 days after the request. Repeating erasure keeps the existing deadlines. Scores calculated afterward receive a deadline only if the user erases again.
- The `retained` list identifies Energy scores during the grace period and Attention-owned focus sessions. The maintenance job purges a score when its deadline is reached. Decision history retains its snapshot and clears its source reference when the score is removed. Distraction records remain associated with their focus sessions.
- Whole-account deletion follows the existing cascade from `auth.users` through `public.profiles`.
- **Mobile client requirement**: after calling `POST /energy/data/erase`, the mobile app must cancel any scheduled local alarms/reminders (bedtime/wake alarms) and clear locally cached sleep/energy data.

### Opportunistic retention rules (PROVISIONAL)

Configured in `app/modules/energy/services/retention.py` (`RetentionConfig`, **PROVISIONAL**):
- **`sleep_usage_signals`** (runs inside a savepoint at the start of `POST /energy/sleep/signals/sync` and `POST /energy/sleep/estimate`, deleting at most `20,000` caller rows per call):
  - **(a)** `event_timestamp < now - 14 days` (`signal_max_age = 14 days`, also enforced as the 422 lower bound on sync timestamps and estimate `target_date`), OR
  - **(b)** linked via `(user_id, session_id)` to a `sleep_sessions` row with `status IN ('confirmed', 'corrected', 'rejected')` and `updated_at < now - 48 hours` (`linked_signal_max_age = 48 hours`).
- **Legacy `energy_score_revisions`** (runs inside a savepoint at `POST /energy/calculate`):
  - deletes caller revisions with `calculated_at < now - 90 days` (`revision_max_age = 90 days`, bounded to `20,000` rows per call).
- Housekeeping failures inside the savepoint log only the exception class name at `WARNING` level and never abort the main request.

#### OPTIONAL global purge (`pg_cron` / SQL — ADMIN-ONLY, NOT APPLIED)

> [!NOTE]
> **ADMIN-ONLY — OPTIONAL — NOT APPLIED**: Do not put this snippet in application runtime code or Alembic migrations. If an administrator enables `pg_cron` in Postgres for global cross-user cleanup, it implements the exact same rules `(a)` and `(b)` (plus the 90-day revision purge):

```sql
-- ADMIN-ONLY — OPTIONAL — NOT APPLIED
SELECT cron.schedule(
    'energy_retention_purge_daily',
    '0 3 * * *',
    $$
    DELETE FROM public.sleep_usage_signals AS sig
    WHERE sig.id IN (
        SELECT s.id
        FROM public.sleep_usage_signals AS s
        LEFT JOIN public.sleep_sessions AS sess
            ON sess.user_id = s.user_id AND sess.id = s.session_id
        WHERE s.event_timestamp < now() - interval '14 days'
           OR (
               sess.user_id = s.user_id
               AND sess.status IN ('confirmed', 'corrected', 'rejected')
               AND sess.updated_at < now() - interval '48 hours'
           )
        ORDER BY s.event_timestamp ASC, s.id ASC
        LIMIT 20000
    );

    DELETE FROM public.energy_score_revisions AS rev
    WHERE rev.id IN (
        SELECT r.id
        FROM public.energy_score_revisions AS r
        WHERE r.calculated_at < now() - interval '90 days'
        ORDER BY r.calculated_at ASC, r.id ASC
        LIMIT 20000
    );
    $$
);
```


## Pagination and errors

```json
{"items":[],"limit":50,"offset":0,"has_more":false}
```

Limit 1–100, default 50; offset 0–1,000,000. Next offset is previous offset plus items.length. No COUNT query is used. Empty lists are 200. Task ordering is deadline/null-last then ID; event ordering uses relevant first/start date for recurrence-filtered lists, otherwise created_at then ID. No related profile/preferences collections are loaded.

All errors follow:

```json
{"error":{"code":"invalid_request","message":"Request validation failed","details":[{"field":"body.priority","message":"Input should be less than or equal to 5"}]}}
```

Possible responses: 400 registration rejected; 401 missing/invalid/expired token or credentials; 404 missing/other-user resource; 409 uniqueness/profile conflict; 422 request or merged-record validation; 429 Auth rate limit; 502 Auth failure/invalid upstream session; 503 configuration/DB/Auth unavailable; 500 unexpected error. Invalid bearer responses include WWW-Authenticate: Bearer. Passwords, token values, raw request inputs, SQL and provider errors are excluded. Persisted text cannot contain U+0000.

## Curl usage

```powershell
curl.exe -X POST http://127.0.0.1:8000/api/v1/auth/login -H 'Content-Type: application/json' --data-binary '@login.json'
curl.exe http://127.0.0.1:8000/api/v1/profiles/me -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
curl.exe -X POST http://127.0.0.1:8000/api/v1/tasks -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN' -H 'Content-Type: application/json' --data-binary '@task.json'
curl.exe 'http://127.0.0.1:8000/api/v1/events?recurrence_type=WEEKLY&limit=50' -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
curl.exe -X PUT http://127.0.0.1:8000/api/v1/energy/sleep-schedule -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN' -H 'Content-Type: application/json' --data-binary '@sleep_schedule.json'
curl.exe http://127.0.0.1:8000/api/v1/energy/sleep-schedule -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
curl.exe -X POST http://127.0.0.1:8000/api/v1/energy/calculate -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN' -H 'Content-Type: application/json' -d '{"target_date":"2026-11-22","timezone":"Africa/Cairo"}'
curl.exe http://127.0.0.1:8000/api/v1/energy/current -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
curl.exe 'http://127.0.0.1:8000/api/v1/energy/daily-summary?date=2026-11-22&timezone=Africa/Cairo' -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
curl.exe 'http://127.0.0.1:8000/api/v1/energy/history?limit=10' -H 'Authorization: Bearer REPLACE_ACCESS_TOKEN'
```

Store example request JSON in temporary local files, keep real passwords/tokens out of source control, and use Swagger's Authorize button for interactive tests. The backend APIs are ready for teammate integration; no client-side implementation is supplied.
