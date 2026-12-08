"""Retain Energy scores for 30 days after Energy-only erasure."""

from alembic import op

revision = "0005_energy_score_erasure"
down_revision = "0004_energy_feedback"
branch_labels = None
depends_on = None


UPGRADE_SQL = """
ALTER TABLE public.energy_scores ADD COLUMN erase_after timestamptz;
CREATE INDEX ix_energy_scores_erase_after ON public.energy_scores (erase_after, id)
    WHERE erase_after IS NOT NULL;

DROP TRIGGER dayli_20_history ON public.energy_scores;
CREATE TRIGGER dayli_20_history BEFORE UPDATE ON public.energy_scores FOR EACH ROW
    WHEN ((OLD.erase_after IS NULL
        AND NEW.erase_after = pg_catalog.statement_timestamp() + INTERVAL '720 hours'
        AND (to_jsonb(OLD)-'erase_after') = (to_jsonb(NEW)-'erase_after')) IS NOT TRUE)
    EXECUTE FUNCTION public.dayli_history_guard('sleep_session_id|sleep_sessions|id');
CREATE TRIGGER dayli_20_history_delete BEFORE DELETE ON public.energy_scores FOR EACH ROW
    WHEN (auth.uid() IS NOT NULL OR OLD.erase_after IS NULL OR OLD.erase_after > pg_catalog.now())
    EXECUTE FUNCTION public.dayli_history_guard('sleep_session_id|sleep_sessions|id');

GRANT UPDATE (erase_after) ON public.energy_scores TO dayli_app_writer;

CREATE FUNCTION public.dayli_purge_erased_energy_scores() RETURNS integer
LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $function$
    WITH due AS (
        SELECT id FROM public.energy_scores
        WHERE erase_after <= pg_catalog.now()
        ORDER BY erase_after, id
        LIMIT 20000
        FOR UPDATE SKIP LOCKED
    ), removed AS (
        DELETE FROM public.energy_scores AS score USING due
        WHERE score.id = due.id RETURNING score.id
    )
    SELECT count(*)::integer FROM removed
$function$;
REVOKE ALL ON FUNCTION public.dayli_purge_erased_energy_scores() FROM PUBLIC, anon, authenticated, dayli_app_writer;

DO $energy_score_erasure$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
        REVOKE ALL ON FUNCTION public.dayli_purge_erased_energy_scores() FROM service_role;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
        PERFORM cron.schedule('dayli_energy_score_erasure', '* * * * *',
            'SELECT public.dayli_purge_erased_energy_scores()');
    END IF;
END
$energy_score_erasure$;
"""


DOWNGRADE_SQL = """
DO $energy_score_erasure$
BEGIN
    IF EXISTS (SELECT 1 FROM public.energy_scores WHERE erase_after IS NOT NULL) THEN
        RAISE EXCEPTION 'Cannot discard scheduled Energy score erasures';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
        IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'dayli_energy_score_erasure') THEN
            PERFORM cron.unschedule('dayli_energy_score_erasure');
        END IF;
    END IF;
END
$energy_score_erasure$;

DROP FUNCTION public.dayli_purge_erased_energy_scores();
REVOKE UPDATE (erase_after) ON public.energy_scores FROM dayli_app_writer;
DROP TRIGGER dayli_20_history_delete ON public.energy_scores;
DROP TRIGGER dayli_20_history ON public.energy_scores;
CREATE TRIGGER dayli_20_history BEFORE UPDATE OR DELETE ON public.energy_scores FOR EACH ROW
    EXECUTE FUNCTION public.dayli_history_guard('sleep_session_id|sleep_sessions|id');
ALTER TABLE public.energy_scores DROP COLUMN erase_after;
"""


def upgrade() -> None:
    op.execute(UPGRADE_SQL)


def downgrade() -> None:
    op.execute(DOWNGRADE_SQL)
