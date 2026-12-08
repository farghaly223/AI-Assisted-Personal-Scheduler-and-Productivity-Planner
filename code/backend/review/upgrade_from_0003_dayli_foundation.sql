-- DAYLI / Tempo: 0003_dayli_foundation -> 0005_energy_score_erasure
-- Generated from the one frozen Alembic history; UTF-8 without BOM.
-- MANUAL deployment only. Review/backup the existing project before running once.
-- Requires existing Supabase Auth and migration privileges; no tokens or passwords.
-- All statements belong to one transaction. Any error rolls back the entire upgrade.

BEGIN;

DO $deployment_path$
BEGIN
    IF to_regclass('public.alembic_version') IS NULL THEN
        RAISE EXCEPTION 'Missing Alembic tracking; inspect the existing installation before upgrading';
    END IF;
    IF (SELECT count(*) FROM public.alembic_version)<>1
       OR (SELECT version_num FROM public.alembic_version)<>'0003_dayli_foundation' THEN
        RAISE EXCEPTION 'This script requires revision 0003_dayli_foundation; do not run it on another starting revision';
    END IF;
END
$deployment_path$;


-- Running upgrade 0003_dayli_foundation -> 0004_energy_feedback

-- The short-lived edited 0002 created these same tables. Adopt them in place
-- when present, preserving records and reconciling privileges on either path.
CREATE TABLE IF NOT EXISTS public.energy_score_revisions (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    target_date date NOT NULL,
    status varchar(20) NOT NULL,
    score numeric(5,2),
    energy_level varchar(10),
    confidence double precision,
    algorithm_version varchar(40) NOT NULL,
    result jsonb NOT NULL,
    calculated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_energy_score_revisions PRIMARY KEY (id),
    CONSTRAINT fk_energy_score_revisions_profile FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT ck_energy_score_revisions_status CHECK (status IN ('ok', 'insufficient_data')),
    CONSTRAINT ck_energy_score_revisions_status_score_level CHECK (
        (status = 'ok' AND score IS NOT NULL AND energy_level IS NOT NULL AND confidence IS NOT NULL) OR
        (status = 'insufficient_data' AND score IS NULL AND energy_level IS NULL AND confidence IS NULL)
    ),
    CONSTRAINT ck_energy_score_revisions_score_range CHECK (score IS NULL OR (score >= 0.0 AND score <= 100.0)),
    CONSTRAINT ck_energy_score_revisions_level CHECK (energy_level IS NULL OR energy_level IN ('LOW', 'MEDIUM', 'HIGH')),
    CONSTRAINT ck_energy_score_revisions_confidence CHECK (confidence IS NULL OR (confidence >= 0.0 AND confidence <= 1.0)),
    CONSTRAINT ck_energy_score_revisions_algo_nonblank CHECK (algorithm_version = btrim(algorithm_version) AND algorithm_version ~ '[^[:space:]]')
);

CREATE TABLE IF NOT EXISTS public.energy_feedback (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL,
    target_date date NOT NULL,
    felt_energy smallint NOT NULL,
    score_at_feedback numeric(5,2),
    level_at_feedback varchar(10),
    algorithm_version varchar(40),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_energy_feedback PRIMARY KEY (id),
    CONSTRAINT fk_energy_feedback_profile FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT uq_energy_feedback_user_target_date UNIQUE (user_id, target_date),
    CONSTRAINT ck_energy_feedback_felt_energy CHECK (felt_energy BETWEEN 1 AND 5),
    CONSTRAINT ck_energy_feedback_score_range CHECK (score_at_feedback IS NULL OR (score_at_feedback >= 0.0 AND score_at_feedback <= 100.0)),
    CONSTRAINT ck_energy_feedback_level CHECK (level_at_feedback IS NULL OR level_at_feedback IN ('LOW', 'MEDIUM', 'HIGH'))
);

CREATE INDEX IF NOT EXISTS ix_energy_score_revisions_user_date_calc
    ON public.energy_score_revisions (user_id, target_date DESC, calculated_at DESC);
CREATE INDEX IF NOT EXISTS ix_energy_feedback_user_date ON public.energy_feedback (user_id, target_date);

CREATE OR REPLACE TRIGGER energy_feedback_updated_at BEFORE UPDATE ON public.energy_feedback
    FOR EACH ROW EXECUTE FUNCTION public.scheduler_set_updated_at();

DO $energy_access$
DECLARE target record; recipient record; columns_ text;
BEGIN
    FOR target IN SELECT c.oid,c.relname,c.relowner FROM pg_catalog.pg_class c
        JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relname IN ('energy_feedback','energy_score_revisions')
    LOOP
        SELECT string_agg(quote_ident(attname),',') INTO columns_ FROM pg_catalog.pg_attribute
            WHERE attrelid=target.oid AND attnum>0 AND NOT attisdropped;
        FOR recipient IN
            SELECT DISTINCT a.grantee,CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE quote_ident(r.rolname) END AS role_sql
            FROM (
                SELECT acl.grantee FROM pg_catalog.pg_class c,
                    LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) acl WHERE c.oid=target.oid
                UNION ALL
                SELECT acl.grantee FROM pg_catalog.pg_attribute att,
                    LATERAL aclexplode(att.attacl) acl WHERE att.attrelid=target.oid AND att.attnum>0
            ) a LEFT JOIN pg_catalog.pg_roles r ON r.oid=a.grantee WHERE a.grantee<>target.relowner
        LOOP
            EXECUTE format('REVOKE ALL ON TABLE public.%I FROM %s CASCADE',target.relname,recipient.role_sql);
            EXECUTE format('REVOKE ALL (%s) ON TABLE public.%I FROM %s CASCADE',columns_,target.relname,recipient.role_sql);
        END LOOP;

        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',target.relname);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',target.relname||'_select_own',target.relname);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',target.relname||'_insert_own',target.relname);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',target.relname||'_update_own',target.relname);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',target.relname||'_delete_own',target.relname);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (user_id=(SELECT auth.uid()))',target.relname||'_select_own',target.relname);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (user_id=(SELECT auth.uid()))',target.relname||'_insert_own',target.relname);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()))',target.relname||'_update_own',target.relname);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (user_id=(SELECT auth.uid()))',target.relname||'_delete_own',target.relname);
        EXECUTE format('CREATE POLICY dayli_owner_fence ON public.%I AS RESTRICTIVE FOR ALL TO PUBLIC USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()))',target.relname);
    END LOOP;
END
$energy_access$;

GRANT SELECT ON public.energy_feedback,public.energy_score_revisions TO authenticated,dayli_app_writer;
GRANT DELETE ON public.energy_feedback,public.energy_score_revisions TO dayli_app_writer;
GRANT INSERT (user_id,target_date,felt_energy,score_at_feedback,level_at_feedback,algorithm_version) ON public.energy_feedback TO dayli_app_writer;
GRANT UPDATE (felt_energy,score_at_feedback,level_at_feedback,algorithm_version) ON public.energy_feedback TO dayli_app_writer;
GRANT INSERT (user_id,target_date,status,score,energy_level,confidence,algorithm_version,result,calculated_at) ON public.energy_score_revisions TO dayli_app_writer;;

ALTER TABLE public.sleep_sessions ADD COLUMN confirmed_timezone varchar(100);
CREATE TRIGGER dayli_05_confirmed_timezone BEFORE INSERT OR UPDATE ON public.sleep_sessions
    FOR EACH ROW EXECUTE FUNCTION public.dayli_timezone_guard('confirmed_timezone');
GRANT INSERT (confirmed_timezone), UPDATE (confirmed_timezone) ON public.sleep_sessions TO dayli_app_writer;;

CREATE OR REPLACE FUNCTION public.dayli_sleep_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $function$
BEGIN
    IF TG_OP='UPDATE' AND OLD.source='android_usage' AND
       (NEW.start_time<>OLD.start_time OR NEW.end_time<>OLD.end_time OR NEW.source<>OLD.source OR NEW.timezone<>OLD.timezone) THEN
        RAISE EXCEPTION 'Preserve detector estimates; put user corrections in confirmed endpoints' USING ERRCODE='23514';
    END IF;
    IF NEW.confirmation_method='LEGACY' THEN
        IF TG_OP='INSERT' OR OLD.confirmation_method IS DISTINCT FROM 'LEGACY'
            OR NEW.confirmed_start_at IS DISTINCT FROM OLD.confirmed_start_at OR NEW.confirmed_end_at IS DISTINCT FROM OLD.confirmed_end_at
            OR NEW.confirmed_at IS DISTINCT FROM OLD.confirmed_at THEN
            RAISE EXCEPTION 'LEGACY is immutable migration provenance only' USING ERRCODE='23514';
        END IF;
    END IF;
    IF TG_OP='INSERT' AND NEW.source='android_usage' AND (NEW.detection_version IS NULL OR NEW.detection_version!~'[^[:space:]]') THEN
        RAISE EXCEPTION 'Android estimates require a detector version' USING ERRCODE='23514';
    END IF;
    IF NEW.source='manual' AND NEW.status IN ('confirmed','corrected') THEN
        NEW.confirmed_start_at := COALESCE(NEW.confirmed_start_at,NEW.start_time);
        NEW.confirmed_end_at := COALESCE(NEW.confirmed_end_at,NEW.end_time);
        NEW.confirmed_at := COALESCE(NEW.confirmed_at,now());
        NEW.confirmation_method := COALESCE(NEW.confirmation_method,'MANUAL');
    END IF;
    IF NEW.status='confirmed' AND NEW.source='android_usage' AND NEW.confirmation_method<>'LEGACY' THEN
        IF NEW.confirmation_method IS DISTINCT FROM 'USER_ACCEPTED' OR NEW.confirmed_start_at IS DISTINCT FROM NEW.start_time OR NEW.confirmed_end_at IS DISTINCT FROM NEW.end_time THEN
            RAISE EXCEPTION 'Accepting an estimate requires explicit user confirmation of its exact endpoints' USING ERRCODE='23514';
        END IF;
    ELSIF NEW.status='corrected' AND NEW.confirmation_method NOT IN ('USER_CORRECTED','MANUAL') THEN
        RAISE EXCEPTION 'A correction requires explicit user provenance' USING ERRCODE='23514';
    END IF;
    IF NEW.status IN ('confirmed','corrected') AND NEW.confirmation_method IS NULL THEN
        RAISE EXCEPTION 'Confirmed sleep requires confirmation provenance' USING ERRCODE='23514';
    END IF;
    IF NEW.status='pending_confirmation' AND NEW.confirmation_method IS NOT NULL THEN
        RAISE EXCEPTION 'Pending sleep has no confirmation provenance' USING ERRCODE='23514';
    END IF;
    IF NEW.status IN ('confirmed','corrected') AND NEW.confirmation_method<>'LEGACY'
       AND (NEW.confirmed_end_at AT TIME ZONE COALESCE(NEW.confirmed_timezone, NEW.timezone))::date<>NEW.sleep_date THEN
        RAISE EXCEPTION 'Sleep date is the local wake-up date' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END
$function$;;

DO $availability_lookup$
DECLARE definition text := pg_catalog.pg_get_functiondef('public.dayli_schedule_version_guard()'::regprocedure);
BEGIN
    IF strpos(definition, $before$                            begin_at := public.dayli_resolve_local_time(start_day+availability.start_time,availability.timezone);
                            end_at_ := public.dayli_resolve_local_time(start_day+CASE WHEN availability.end_time<availability.start_time THEN 1 ELSE 0 END+availability.end_time,availability.timezone);$before$) = 0 THEN
        RAISE EXCEPTION 'Unexpected schedule version guard definition; inspect before migrating';
    END IF;
    EXECUTE replace(definition, $before$                            begin_at := public.dayli_resolve_local_time(start_day+availability.start_time,availability.timezone);
                            end_at_ := public.dayli_resolve_local_time(start_day+CASE WHEN availability.end_time<availability.start_time THEN 1 ELSE 0 END+availability.end_time,availability.timezone);$before$, $after$                            DECLARE failed_constraint text;
                            BEGIN
                                begin_at := public.dayli_resolve_local_time(start_day+availability.start_time,availability.timezone);
                                end_at_ := public.dayli_resolve_local_time(start_day+CASE WHEN availability.end_time<availability.start_time THEN 1 ELSE 0 END+availability.end_time,availability.timezone);
                            EXCEPTION WHEN check_violation THEN
                                GET STACKED DIAGNOSTICS failed_constraint = CONSTRAINT_NAME;
                                IF failed_constraint IS DISTINCT FROM 'dayli_unambiguous_local_time' THEN RAISE; END IF;
                                CONTINUE;
                            END;$after$);
END
$availability_lookup$;;

UPDATE public.alembic_version SET version_num='0004_energy_feedback' WHERE public.alembic_version.version_num = '0003_dayli_foundation';

-- Running upgrade 0004_energy_feedback -> 0005_energy_score_erasure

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
$energy_score_erasure$;;

UPDATE public.alembic_version SET version_num='0005_energy_score_erasure' WHERE public.alembic_version.version_num = '0004_energy_feedback';

COMMIT;

