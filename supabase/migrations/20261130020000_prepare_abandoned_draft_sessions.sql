BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

-- CP-03A ONLY. UNAPPLIED: Architecture must review the grants/policies below.
-- No dependency on 20261016130000; omit that deferred migration on replay.
-- Privilege delta (existing restricted owner, never a new role):
--   SELECT listed identity/lifecycle columns on submissions/files/guests;
--   SELECT (id,submission_id) on orders/payments, complete within the authorized
--   customer scope or trusted service request, across EVERY order/payment state;
--   UPDATE (status) on submissions, restricted below to eligible draft expiry.
--   REFERENCES (id) on submissions for private-ledger foreign keys.
--   SELECT (id,file_id) on analyses with scoped owner visibility, solely to
--   resolve late Analyzer page writes to the same protected submission lock.
-- Customer operations must see every protected reference to their submissions;
-- service operations must see every protected reference without status filters.
-- The policies do not grant cross-customer visibility to customer requests.
-- This shared-owner privilege expansion still needs explicit security review.
-- These predicates describe ONLY the added policies. Existing permissive
-- policies OR with them and may expose columns granted by older packages.
-- Their effective union and Registered-owner isolation must be inventoried
-- before approval; the proposed column list is not an effective-access claim.
-- No Storage privilege, BYPASSRLS, role ADMIN, or application table is added.
-- Temporary self SET membership and public CREATE are transactionally removed.
CREATE TEMP TABLE cp03a_memberships ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_catalog.pg_auth_members
 WHERE roleid = 'swiftpress_function_owner'::regrole;
DO $guard$
BEGIN
 IF current_user <> 'postgres' OR NOT EXISTS (
  SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls
   AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication
 ) OR EXISTS (
  SELECT 1 FROM cp03a_memberships WHERE member='postgres'::regrole
   AND grantor='postgres'::regrole
 ) OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='CP03A installation authority differs; review required';
 END IF;
 IF pg_catalog.pg_has_role('anon','swiftpress_function_owner','MEMBER')
  OR pg_catalog.pg_has_role('authenticated','swiftpress_function_owner','MEMBER')
  OR pg_catalog.pg_has_role('service_role','swiftpress_function_owner','MEMBER') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A application owner membership is prohibited'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_policy WHERE NOT polpermissive
  AND polrelid IN ('public.orders'::regclass,'public.payments'::regclass,
   'public.order_submissions'::regclass,'public.order_files'::regclass,'public.guest_sessions'::regclass,
   'public.file_analyses'::regclass)) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A reference visibility requires restrictive-policy review';
 END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE SCHEMA swiftpress_abandoned_drafts AUTHORIZATION swiftpress_function_owner;
REVOKE ALL ON SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;

GRANT SELECT (id,customer_id,guest_session_id,order_type,status,configuration_locked_at,service_code)
 ON public.order_submissions TO swiftpress_function_owner;
GRANT UPDATE (status) ON public.order_submissions TO swiftpress_function_owner;
GRANT REFERENCES (id) ON public.order_submissions TO swiftpress_function_owner;
GRANT SELECT (id,submission_id) ON public.orders,public.payments TO swiftpress_function_owner;
GRANT SELECT (id,submission_id,order_id,file_sequence,storage_scope,original_bucket,
 original_object_path,preview_bucket,preview_object_path,retention_delete_at,deleted_at)
 ON public.order_files TO swiftpress_function_owner;
GRANT SELECT (id,status,sanitized_at) ON public.guest_sessions TO swiftpress_function_owner;
GRANT SELECT (id,file_id) ON public.file_analyses TO swiftpress_function_owner;
CREATE POLICY cp03a_owner_analysis_visibility ON public.file_analyses FOR SELECT
 TO swiftpress_function_owner USING (public.swiftpress_is_service_role_request() OR EXISTS(
  SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
   WHERE f.id=file_analyses.file_id AND s.customer_id=public.current_profile_id()));
CREATE POLICY cp03a_owner_reference_visibility ON public.orders FOR SELECT
 TO swiftpress_function_owner USING (public.swiftpress_is_service_role_request() OR EXISTS(
  SELECT 1 FROM public.order_submissions s WHERE s.id=orders.submission_id AND s.customer_id=public.current_profile_id()));
CREATE POLICY cp03a_owner_payment_visibility ON public.payments FOR SELECT
 TO swiftpress_function_owner USING (public.swiftpress_is_service_role_request() OR EXISTS(
  SELECT 1 FROM public.order_submissions s WHERE s.id=payments.submission_id AND s.customer_id=public.current_profile_id()));
CREATE POLICY cp03a_owner_submission_visibility ON public.order_submissions FOR SELECT
 TO swiftpress_function_owner USING (customer_id=public.current_profile_id() OR public.swiftpress_is_service_role_request());
CREATE POLICY cp03a_owner_file_visibility ON public.order_files FOR SELECT
 TO swiftpress_function_owner USING (public.swiftpress_is_service_role_request() OR EXISTS(
  SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.customer_id=public.current_profile_id()));
CREATE POLICY cp03a_owner_guest_visibility ON public.guest_sessions FOR SELECT
 TO swiftpress_function_owner USING (public.swiftpress_is_service_role_request());
CREATE POLICY cp03a_owner_expire_draft ON public.order_submissions FOR UPDATE
 TO swiftpress_function_owner
 USING (order_type='registered' AND status='draft' AND configuration_locked_at IS NULL
  AND (customer_id=public.current_profile_id() OR public.swiftpress_is_service_role_request()))
 WITH CHECK (order_type='registered' AND status='expired' AND configuration_locked_at IS NULL
  AND (customer_id=public.current_profile_id() OR public.swiftpress_is_service_role_request()));
-- FOR UPDATE on an already-abandoned row must remain visible for idempotent
-- customer retries. This policy grants locking, not a new mutation path.
CREATE POLICY cp03a_owner_expired_lock ON public.order_submissions FOR UPDATE
 TO swiftpress_function_owner
 USING (order_type='registered' AND status='expired'
  AND (customer_id=public.current_profile_id() OR public.swiftpress_is_service_role_request()))
 WITH CHECK (false);

SET LOCAL ROLE swiftpress_function_owner;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_abandoned_drafts REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_abandoned_drafts REVOKE ALL ON TABLES FROM PUBLIC;

CREATE TABLE swiftpress_abandoned_drafts.sessions (
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),
 customer_id uuid NOT NULL,
 disconnect_after timestamptz NOT NULL,
 automatic_armed boolean NOT NULL DEFAULT false,
 abandoned_at timestamptz,
 cause text CHECK (cause IN ('logout','disconnected','leave')),
 CHECK ((abandoned_at IS NULL) = (cause IS NULL))
);
CREATE INDEX cp03a_session_deadlines ON swiftpress_abandoned_drafts.sessions(disconnect_after,submission_id)
 WHERE abandoned_at IS NULL AND automatic_armed;
CREATE TABLE swiftpress_abandoned_drafts.participants (
 submission_id uuid NOT NULL REFERENCES swiftpress_abandoned_drafts.sessions(submission_id),
 participant_id uuid NOT NULL,
 generation uuid NOT NULL DEFAULT gen_random_uuid(),
 expires_at timestamptz NOT NULL,
 close_hint_at timestamptz,
 PRIMARY KEY(submission_id,participant_id)
);
CREATE INDEX cp03a_participant_deadlines ON swiftpress_abandoned_drafts.participants(submission_id,expires_at);

-- Tombstones are permanent. An admitted path is never recycled, even after an
-- error, timeout, missing object or successful deletion. No client-settled flag
-- can establish finality of a previously issued signed upload capability.
-- BLOCKED COMPATIBILITY: legacy slot/file paths below are not yet an end-to-end
-- per-attempt namespace. Keep all application feature flags off until the
-- uploader, registration/staging, Storage RLS, preview and reader contracts
-- share a reviewed mapping. Do not work around conflicts by reusing a path.
CREATE TABLE swiftpress_abandoned_drafts.writes (
 attempt_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 logical_file_id uuid,
 logical_file_sequence integer CHECK (logical_file_sequence>0),
 bucket text NOT NULL CHECK (bucket='order-files'),
 object_path text NOT NULL CHECK (length(object_path) BETWEEN 1 AND 1024),
 writer text NOT NULL CHECK (writer IN ('registered_direct','guest_signed','validator','analyzer','processing')),
 admitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 registration_observed_at timestamptz,
 state text NOT NULL DEFAULT 'uncertain' CHECK (state IN ('admitted','uncertain','resolved','retired')),
 capability_expires_at timestamptz,
 admission_closed_at timestamptz,
 finality_verified_at timestamptz,
 finality_reference text,
 CHECK (state NOT IN ('resolved','retired') OR (admission_closed_at IS NOT NULL
  AND finality_verified_at IS NOT NULL AND finality_verified_at>=admission_closed_at AND finality_reference IS NOT NULL
  AND length(btrim(finality_reference)) BETWEEN 1 AND 200)),
 UNIQUE(bucket,object_path)
);
CREATE INDEX cp03a_writes_submission ON swiftpress_abandoned_drafts.writes(submission_id,state);
-- No production RPC can promote an attempt to resolved/retired. These fields
-- are preparation for reviewed finality evidence, NOT a completion callback
-- or an expiry-based safety proof. Physical claim execution remains blocked.
CREATE TABLE swiftpress_abandoned_drafts.coordinator (
 singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
 schedule text NOT NULL DEFAULT '*/15 * * * *' CHECK (schedule='*/15 * * * *'),
 lifecycle_enabled boolean NOT NULL DEFAULT false,
 eligibility_enabled boolean NOT NULL DEFAULT false,
 deletion_enabled boolean NOT NULL DEFAULT false,
 schedule_enabled boolean NOT NULL DEFAULT false,
 CHECK (NOT deletion_enabled OR eligibility_enabled),
 file_limit integer NOT NULL DEFAULT 10 CHECK (file_limit BETWEEN 1 AND 10),
 object_limit integer NOT NULL DEFAULT 20 CHECK (object_limit BETWEEN 1 AND 20),
 runtime_seconds integer NOT NULL DEFAULT 45 CHECK (runtime_seconds BETWEEN 1 AND 45),
 max_attempts integer NOT NULL DEFAULT 3 CHECK (max_attempts BETWEEN 1 AND 3),
 blocked_reason text NOT NULL DEFAULT 'writer_finality_not_proven'
 ,last_deadline timestamptz
 ,last_submission uuid
 ,CHECK ((last_deadline IS NULL)=(last_submission IS NULL))
);
INSERT INTO swiftpress_abandoned_drafts.coordinator DEFAULT VALUES;

ALTER TABLE swiftpress_abandoned_drafts.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.sessions FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.sessions TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.participants FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.participants TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.writes ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.writes FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.writes TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.coordinator ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.coordinator FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.coordinator TO swiftpress_function_owner USING(true) WITH CHECK(true);

CREATE FUNCTION swiftpress_abandoned_drafts.require_customer() RETURNS uuid
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_customer uuid := public.current_profile_id();
BEGIN
 IF v_customer IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Registered customer required';
 END IF;
 RETURN v_customer;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.require_service() RETURNS void
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Cleanup service required';
 END IF;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.lifecycle_enabled() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce((SELECT lifecycle_enabled FROM swiftpress_abandoned_drafts.coordinator WHERE singleton),false)
 $f$;

-- A row trigger covers both public creation entry points, trusted SQL and
-- future supported callers in the original INSERT transaction. It neither
-- replaces the deployed creation RPC nor changes its validation/defaults.
-- Existing rows are NOT backfilled or classified by age. While maintenance
-- is disabled new records are durable but unarmed. First customer presence
-- after activation arms them; no installation-period time is backdated.
CREATE FUNCTION public.cp03a_initialize_registered_session() RETURNS trigger
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.order_type='registered' AND NEW.status='draft' AND NEW.configuration_locked_at IS NULL THEN
  INSERT INTO swiftpress_abandoned_drafts.sessions(submission_id,customer_id,disconnect_after,automatic_armed)
  VALUES(NEW.id,NEW.customer_id,clock_timestamp()+interval '15 minutes',
   swiftpress_abandoned_drafts.lifecycle_enabled());
 END IF;
 RETURN NEW;
END $f$;

-- All canonical materialization, payment creation and CP03A state transitions
-- serialize on the SAME submission row. Any payment attempt blocks automatic
-- abandonment, irrespective of local timeout or latest-attempt status. This is
-- conservative and does not replace MR08 provider terminality calculations.
CREATE FUNCTION swiftpress_abandoned_drafts.abandon(p_submission uuid,p_cause text)
 RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;
BEGIN
 IF p_cause IS NULL OR p_cause NOT IN ('logout','disconnected','leave') THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid abandonment cause';
 END IF;
 IF p_cause='disconnected' THEN
  IF NOT swiftpress_abandoned_drafts.lifecycle_enabled() THEN RETURN false; END IF;
  SELECT id,customer_id,order_type,status,configuration_locked_at INTO v_row
   FROM public.order_submissions WHERE id=p_submission FOR UPDATE SKIP LOCKED;
 ELSE
  SELECT id,customer_id,order_type,status,configuration_locked_at INTO v_row
   FROM public.order_submissions WHERE id=p_submission FOR UPDATE;
 END IF;
 IF NOT FOUND OR v_row.order_type<>'registered' OR v_row.status<>'draft'
  OR v_row.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=p_submission AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission) THEN RETURN false; END IF;
 IF p_cause='disconnected' THEN
  IF NOT swiftpress_abandoned_drafts.lifecycle_enabled() THEN RETURN false; END IF;
  -- Recheck under the submission lock: the discovery snapshot may predate a
  -- heartbeat/join from another legitimate tab.
  PERFORM 1 FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=p_submission AND abandoned_at IS NULL AND automatic_armed
    AND disconnect_after<=clock_timestamp() FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
   WHERE submission_id=p_submission AND expires_at>clock_timestamp()) THEN RETURN false; END IF;
 END IF;
 INSERT INTO swiftpress_abandoned_drafts.sessions(submission_id,customer_id,disconnect_after,abandoned_at,cause)
 VALUES(p_submission,v_row.customer_id,clock_timestamp(),clock_timestamp(),p_cause)
 ON CONFLICT(submission_id) DO UPDATE SET abandoned_at=EXCLUDED.abandoned_at,cause=EXCLUDED.cause
 WHERE swiftpress_abandoned_drafts.sessions.abandoned_at IS NULL;
 UPDATE public.order_submissions SET status='expired' WHERE id=p_submission;
 RETURN true;
END $f$;

CREATE FUNCTION public.open_registered_draft_session(p_submission_id uuid)
 RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer(); v_row record;
BEGIN
 IF p_submission_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Submission required'; END IF;
 SELECT status,configuration_locked_at INTO v_row FROM public.order_submissions
  WHERE id=p_submission_id AND customer_id=v_customer AND order_type='registered' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Draft unavailable'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
  AND abandoned_at IS NOT NULL) THEN RETURN 'expired'; END IF;
 IF v_row.status<>'draft' OR v_row.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN RETURN 'protected'; END IF;
 INSERT INTO swiftpress_abandoned_drafts.sessions(submission_id,customer_id,disconnect_after,automatic_armed)
 VALUES(p_submission_id,v_customer,clock_timestamp()+interval '15 minutes',swiftpress_abandoned_drafts.lifecycle_enabled()) ON CONFLICT DO NOTHING;
 IF swiftpress_abandoned_drafts.lifecycle_enabled() THEN
  UPDATE swiftpress_abandoned_drafts.sessions SET automatic_armed=true,disconnect_after=clock_timestamp()+interval '15 minutes'
   WHERE submission_id=p_submission_id AND NOT automatic_armed AND abandoned_at IS NULL;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
  AND automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled()
  AND disconnect_after<=clock_timestamp()) THEN RETURN 'expired'; END IF;
 RETURN 'active';
END $f$;

CREATE FUNCTION public.create_registered_customer_ordering_session(p_branch_id uuid,p_service_code text)
 RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_submission uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_customer();
 -- Preserve the latest branch/service/business validation in the existing RPC.
 v_submission:=public.create_registered_customer_submission(p_branch_id,p_service_code);
 IF public.open_registered_draft_session(v_submission)<>'active' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Ordering session unavailable'; END IF;
 RETURN v_submission;
END $f$;

CREATE FUNCTION public.registered_draft_participation(
 p_submission_id uuid,p_participant_id uuid,p_generation uuid DEFAULT NULL,p_action text DEFAULT 'join')
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_customer uuid := swiftpress_abandoned_drafts.require_customer();
 v_now timestamptz := clock_timestamp(); v_generation uuid; v_session record;
BEGIN
 IF p_submission_id IS NULL OR p_participant_id IS NULL OR p_action IS NULL
  OR p_action NOT IN ('join','renew','close') OR (p_action<>'join' AND p_generation IS NULL) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid participation request';
 END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer
  AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Draft participation unavailable'; END IF;
 v_now:=clock_timestamp();
 SELECT * INTO v_session FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id;
 IF FOUND AND (v_session.abandoned_at IS NOT NULL OR (v_session.automatic_armed
  AND swiftpress_abandoned_drafts.lifecycle_enabled() AND v_session.disconnect_after<=v_now)) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Draft participation has expired';
 END IF;
 IF p_action='join' THEN
  INSERT INTO swiftpress_abandoned_drafts.sessions(submission_id,customer_id,disconnect_after,automatic_armed)
  VALUES(p_submission_id,v_customer,v_now+interval '15 minutes',swiftpress_abandoned_drafts.lifecycle_enabled()) ON CONFLICT DO NOTHING;
  -- Duplicate join is idempotent; an existing participant never changes token.
  INSERT INTO swiftpress_abandoned_drafts.participants(submission_id,participant_id,expires_at)
  VALUES(p_submission_id,p_participant_id,v_now+interval '15 minutes') ON CONFLICT(submission_id,participant_id)
  DO UPDATE SET expires_at=EXCLUDED.expires_at
   WHERE swiftpress_abandoned_drafts.participants.expires_at>v_now
    OR NOT swiftpress_abandoned_drafts.lifecycle_enabled() OR NOT v_session.automatic_armed;
  SELECT generation INTO v_generation FROM swiftpress_abandoned_drafts.participants
   WHERE submission_id=p_submission_id AND participant_id=p_participant_id
    AND (expires_at>v_now OR NOT swiftpress_abandoned_drafts.lifecycle_enabled() OR NOT v_session.automatic_armed);
 ELSE
  UPDATE swiftpress_abandoned_drafts.participants SET
   -- An authenticated close hint is also the latest observed participation;
   -- preserve a full grace from that observation, rather than shortening it
   -- by the time elapsed since the previous heartbeat.
   expires_at=v_now+interval '15 minutes',
   close_hint_at=CASE WHEN p_action='close' THEN v_now ELSE NULL END
  WHERE submission_id=p_submission_id AND participant_id=p_participant_id
   AND generation=p_generation AND (expires_at>v_now OR NOT swiftpress_abandoned_drafts.lifecycle_enabled()
    OR NOT v_session.automatic_armed) RETURNING generation INTO v_generation;
 END IF;
 IF v_generation IS NULL THEN RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Stale participation'; END IF;
 -- A close notification is a hint only, never proof of abandonment. This
 -- protects reloads, navigation, BFCache and multiple legitimate tabs.
 UPDATE swiftpress_abandoned_drafts.sessions SET automatic_armed=swiftpress_abandoned_drafts.lifecycle_enabled(),disconnect_after=(
  SELECT max(expires_at) FROM swiftpress_abandoned_drafts.participants WHERE submission_id=p_submission_id)
 WHERE submission_id=p_submission_id;
 RETURN jsonb_build_object('protocol',1,'generation',v_generation);
END $f$;

CREATE FUNCTION public.cancel_registered_customer_drafts_for_logout(p_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_customer uuid := swiftpress_abandoned_drafts.require_customer();
 v_row record; v_accepted integer:=0; v_remaining boolean;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid logout batch'; END IF;
 FOR v_row IN SELECT s.id FROM public.order_submissions s
  WHERE s.customer_id=v_customer AND s.order_type='registered' AND s.status='draft'
   AND s.configuration_locked_at IS NULL
   AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
   AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)
  ORDER BY s.id LIMIT p_limit FOR UPDATE OF s
 LOOP
  IF swiftpress_abandoned_drafts.abandon(v_row.id,'logout') THEN v_accepted:=v_accepted+1; END IF;
 END LOOP;
 SELECT EXISTS(SELECT 1 FROM public.order_submissions s
  WHERE s.customer_id=v_customer AND s.order_type='registered' AND s.status='draft'
   AND s.configuration_locked_at IS NULL
   AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
   AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)) INTO v_remaining;
 RETURN jsonb_build_object('protocol',1,'accepted',v_accepted,'already_canceled',0,
  'protected',0,'remaining',v_remaining);
END $f$;

CREATE FUNCTION public.cancel_registered_draft_for_exit(p_submission_id uuid)
 RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer();
BEGIN
 IF p_submission_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Submission required'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer
  AND order_type='registered' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Draft unavailable'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
  AND abandoned_at IS NOT NULL) THEN RETURN 'already_canceled'; END IF;
 IF swiftpress_abandoned_drafts.abandon(p_submission_id,'leave') THEN RETURN 'accepted'; END IF;
 RETURN 'protected';
END $f$;

-- Sole current admission API: records a capability BEFORE direct upload.
-- Its path cannot be readmitted. Browser acknowledgement cannot settle it.
CREATE FUNCTION public.admit_registered_draft_write(p_submission_id uuid,p_object_path text)
 RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer(); v_attempt uuid;
 v_prefix text:='registered/'||v_customer::text||'/'||p_submission_id::text||'/';
BEGIN
 IF p_submission_id IS NULL OR p_object_path IS NULL OR length(p_object_path)>1024
  OR left(p_object_path,length(v_prefix))<>v_prefix
  OR substring(p_object_path FROM length(v_prefix)+1) !~ '^[1-9][0-9]{0,8}$' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid exact upload identity'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer
  AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=p_submission_id AND (abandoned_at IS NOT NULL OR (automatic_armed
    AND swiftpress_abandoned_drafts.lifecycle_enabled() AND disconnect_after<=clock_timestamp())))
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Write admission closed'; END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(p_submission_id,substring(p_object_path FROM length(v_prefix)+1)::integer,'order-files',p_object_path,'registered_direct') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $f$;

-- Trigger guards apply to legacy writers/finalizers as well as new adapters.
CREATE FUNCTION public.admit_guest_draft_write(p_session_id uuid,p_access_token text,
 p_submission_id uuid,p_object_path text)
 RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_context jsonb; v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_id IS NULL OR p_submission_id IS NULL OR p_access_token IS NULL
  OR p_object_path IS NULL OR length(p_object_path)>1024 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact Guest capability required'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id
  AND guest_session_id=p_session_id AND order_type='walk_in' AND status='draft'
  AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest write admission closed'; END IF;
 v_context:=public.get_guest_upload_context(p_session_id,p_access_token,p_submission_id);
 IF v_context->>'can_upload_more' IS DISTINCT FROM 'true'
  OR v_context->>'next_storage_object_name' IS DISTINCT FROM p_object_path THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest write identity unavailable'; END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(p_submission_id,split_part(p_object_path,'/',4)::integer,'order-files',p_object_path,'guest_signed') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $f$;

CREATE FUNCTION public.admit_draft_preview_write(p_file_id uuid,p_object_path text)
 RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_file record; v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_file_id IS NULL OR p_object_path IS NULL OR length(p_object_path)>1024 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact preview identity required'; END IF;
 SELECT id,submission_id,order_id,deleted_at,file_sequence INTO v_file FROM public.order_files WHERE id=p_file_id;
 IF NOT FOUND OR v_file.deleted_at IS NOT NULL OR
  p_object_path<>'validation-previews/registered/'||v_file.submission_id::text||'/'||v_file.id::text||'.pdf' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Preview identity unavailable'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=v_file.submission_id AND status='draft'
  AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_file.order_id IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_file.submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_file.submission_id)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=v_file.submission_id
   AND (abandoned_at IS NOT NULL OR (automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled()
    AND disconnect_after<=clock_timestamp())))
  OR EXISTS(SELECT 1 FROM public.order_submissions s JOIN public.guest_sessions g ON g.id=s.guest_session_id
   WHERE s.id=v_file.submission_id AND g.status='terminated') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Preview write admission closed'; END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(v_file.submission_id,v_file.id,v_file.file_sequence,'order-files',p_object_path,'validator') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $f$;

-- Trigger guards apply to legacy writers/finalizers as well as new adapters.
-- They guard database identity only; they DO NOT revoke signed Storage URLs or
-- establish completion of bytes already admitted by Storage.
CREATE FUNCTION public.has_unresolved_draft_writes(p_submission_id uuid,p_file_id uuid)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_submission_id IS NULL OR p_file_id IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact file identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.order_files WHERE id=p_file_id AND submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='File identity unavailable'; END IF;
 -- This is ONLY an additional exclusion for independent legacy removal paths.
 -- False is not CP03A deletion authority, writer proof, or a cleanup claim.
 -- Resolve each exact physical identity of THIS file. Other files and session
 -- existence supply no evidence either way. Missing legacy evidence fails
 -- closed. No public API currently manufactures the finality proof below.
 RETURN EXISTS(
  SELECT 1 FROM public.order_files f
  CROSS JOIN LATERAL (VALUES(f.original_bucket,f.original_object_path),
   (f.preview_bucket,f.preview_object_path)) obj(bucket,path)
  WHERE f.id=p_file_id AND f.submission_id=p_submission_id AND obj.path IS NOT NULL
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=p_submission_id AND w.bucket=obj.bucket AND w.object_path=obj.path
     AND w.state IN ('resolved','retired') AND w.admission_closed_at IS NOT NULL
     AND w.finality_verified_at>=w.admission_closed_at AND w.finality_reference IS NOT NULL)
 ) OR EXISTS(SELECT 1 FROM public.order_files f JOIN swiftpress_abandoned_drafts.writes w
   ON w.submission_id=f.submission_id
  WHERE f.id=p_file_id AND (w.logical_file_id=f.id OR w.logical_file_sequence=f.file_sequence
   OR (w.bucket='order-files' AND w.object_path='validation-previews/registered/'||f.submission_id::text||'/'||f.id::text||'.pdf'))
   AND (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
    OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at OR w.finality_reference IS NULL)
 ) OR EXISTS(SELECT 1 FROM public.order_files f WHERE f.id=p_file_id
  AND (f.original_bucket IS NULL OR f.original_object_path IS NULL));
END $f$;

CREATE FUNCTION public.cp03a_bind_draft_write() RETURNS trigger
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 -- Bind a pre-registration original attempt to the DB-created logical file.
 -- A late rejected registration never reaches this AFTER trigger. No identity
 -- is changed, no new write admitted and no finality state is promoted.
 UPDATE swiftpress_abandoned_drafts.writes SET logical_file_id=NEW.id,registration_observed_at=clock_timestamp()
 WHERE submission_id=NEW.submission_id AND logical_file_id IS NULL
  AND logical_file_sequence=NEW.file_sequence AND bucket=NEW.original_bucket
  AND object_path=NEW.original_object_path AND writer IN ('registered_direct','guest_signed');
 UPDATE swiftpress_abandoned_drafts.writes SET registration_observed_at=clock_timestamp()
 WHERE submission_id=NEW.submission_id AND logical_file_id=NEW.id AND writer='validator'
  AND bucket=NEW.preview_bucket AND object_path=NEW.preview_object_path AND registration_observed_at IS NULL;
 RETURN NEW;
END $f$;

CREATE FUNCTION public.cp03a_guard_abandoned_submission() RETURNS trigger
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_id uuid;
BEGIN
 IF TG_TABLE_NAME='file_analyses' THEN
  SELECT submission_id INTO v_id FROM public.order_files WHERE id=NEW.file_id;
 ELSIF TG_TABLE_NAME='file_page_analyses' THEN
  SELECT f.submission_id INTO v_id FROM public.file_analyses a
   JOIN public.order_files f ON f.id=a.file_id WHERE a.id=NEW.file_analysis_id;
 ELSIF TG_OP='DELETE' THEN v_id:=OLD.submission_id;
 ELSIF TG_TABLE_NAME='order_submissions' THEN v_id:=NEW.id;
 ELSE
  v_id:=NEW.submission_id;
  IF TG_OP='UPDATE' THEN
   IF OLD.submission_id IS DISTINCT FROM NEW.submission_id THEN
    IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions
     WHERE submission_id=OLD.submission_id AND abandoned_at IS NOT NULL) THEN
     RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Abandoned draft identity is immutable';
    END IF;
   END IF;
  END IF;
 END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=v_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=v_id
  AND (abandoned_at IS NOT NULL OR (automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled()
   AND disconnect_after<=clock_timestamp()
   AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=v_id AND s.status='draft'
    AND s.configuration_locked_at IS NULL)
   AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=v_id)
   AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=v_id)))) THEN
  IF TG_TABLE_NAME='file_analyses' AND TG_OP='UPDATE' THEN
   -- Preserve the established cancellation-only retirement. This lets workers
   -- stop queued/processing analysis without publishing results or claiming
   -- that any physical writer has stopped. Legacy Storage finalization is
   -- still blocked by the order_files guard in the same transaction.
   IF OLD.status IN ('queued','processing') AND NEW.status='failed'
    AND NEW.error_code='canceled' AND NEW.error_message='Active order canceled by customer.'
    AND NEW.total_pages IS NULL AND NEW.summary='{}'::jsonb AND NEW.completed_at IS NOT NULL
    AND to_jsonb(NEW)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at']
     =to_jsonb(OLD)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at']
   THEN RETURN NEW; END IF;
  END IF;
  IF TG_TABLE_NAME='order_submissions' THEN
   IF NEW.status='expired' AND to_jsonb(NEW)-'status'-'updated_at'=to_jsonb(OLD)-'status'-'updated_at'
    THEN RETURN NEW; END IF;
  END IF;
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Abandoned draft is fenced; physical cleanup unavailable';
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $f$;

-- Operator-owned pg_cron calls only this bounded readiness probe. It receives
-- neither customer identities nor Vault secrets and cannot activate anything.
CREATE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions s WHERE s.abandoned_at IS NULL
    AND s.automatic_armed AND s.disconnect_after<=statement_timestamp()))
 $f$;

CREATE FUNCTION public.coordinate_abandoned_draft_cleanup(p_session_limit integer DEFAULT 10,p_file_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_row record; v_cursor record; v_count integer:=0; v_now timestamptz:=clock_timestamp();
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_limit IS NULL OR p_session_limit NOT BETWEEN 1 AND 10
  OR p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid coordinator bounds'; END IF;
 SELECT last_deadline,last_submission,lifecycle_enabled INTO v_cursor FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 IF NOT v_cursor.lifecycle_enabled THEN RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 -- Persist a bounded keyset even across protected records. Otherwise an old
 -- protected payment could permanently starve every later expired session.
 -- Lock submission BEFORE private session, matching join/logout/order guards.
 FOR v_row IN SELECT submission_id,disconnect_after FROM swiftpress_abandoned_drafts.sessions
  WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=v_now
   AND (v_cursor.last_deadline IS NULL OR
    (disconnect_after,submission_id)>(v_cursor.last_deadline,v_cursor.last_submission))
  ORDER BY disconnect_after,submission_id LIMIT p_session_limit
 LOOP
  PERFORM swiftpress_abandoned_drafts.abandon(v_row.submission_id,'disconnected');
  UPDATE swiftpress_abandoned_drafts.coordinator
   SET last_deadline=v_row.disconnect_after,last_submission=v_row.submission_id WHERE singleton;
  v_count:=v_count+1;
 END LOOP;
 IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator
  SET last_deadline=NULL,last_submission=NULL WHERE singleton; END IF;
 -- No claim or Storage invocation is authorized while writer proof is missing.
 RETURN jsonb_build_object('protocol',1,'ready',false);
END $f$;

-- Exact Guest eligibility diagnostic. A terminated session alone is never
-- enough. Existing 24h retention is neither reset nor extended by coordination.
CREATE FUNCTION swiftpress_abandoned_drafts.guest_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT greatest(g.sanitized_at+interval '24 hours',
  coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours'))
 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
 JOIN public.guest_sessions g ON g.id=s.guest_session_id
 WHERE f.id=p_file_id AND f.order_id IS NULL AND f.deleted_at IS NULL
  AND f.storage_scope='walk_in_temporary' AND s.order_type='walk_in' AND s.customer_id IS NULL
  AND g.status='terminated' AND g.sanitized_at IS NOT NULL
  AND f.original_bucket='order-files'
  AND f.original_object_path='walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||f.file_sequence::text
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)
 $f$;

CREATE FUNCTION public.claim_abandoned_draft_file_cleanup(p_file_limit integer DEFAULT 10,
 p_object_limit integer DEFAULT 20,p_max_attempts integer DEFAULT 3)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 OR p_object_limit IS NULL
  OR p_object_limit NOT BETWEEN 1 AND 20 OR p_max_attempts IS NULL OR p_max_attempts NOT BETWEEN 1 AND 3 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid cleanup bounds'; END IF;
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: Storage write finality not proven';
END $f$;
CREATE FUNCTION public.recheck_abandoned_draft_file_cleanup(p_execution_id uuid)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: no authorized cleanup execution';
END $f$;
CREATE FUNCTION public.finalize_abandoned_draft_file_cleanup(p_execution_id uuid)
 RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: physical absence and writer fence unproven';
END $f$;
CREATE FUNCTION public.retry_abandoned_draft_file_cleanup(p_execution_id uuid)
 RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: no authorized cleanup execution';
END $f$;

REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.registered_draft_participation(uuid,uuid,uuid,text),
 public.open_registered_draft_session(uuid),public.create_registered_customer_ordering_session(uuid,text),
 public.admit_guest_draft_write(uuid,text,uuid,text),public.admit_draft_preview_write(uuid,text),
 public.has_unresolved_draft_writes(uuid,uuid),
 public.cp03a_initialize_registered_session(),
 public.cp03a_bind_draft_write(),
 public.abandoned_draft_schedule_ready(),
 public.cancel_registered_draft_for_exit(uuid),
 public.cancel_registered_customer_drafts_for_logout(integer),public.admit_registered_draft_write(uuid,text),
 public.cp03a_guard_abandoned_submission(),public.coordinate_abandoned_draft_cleanup(integer,integer),
 public.claim_abandoned_draft_file_cleanup(integer,integer,integer),
 public.recheck_abandoned_draft_file_cleanup(uuid),public.finalize_abandoned_draft_file_cleanup(uuid),
 public.retry_abandoned_draft_file_cleanup(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.registered_draft_participation(uuid,uuid,uuid,text),
 public.open_registered_draft_session(uuid),public.create_registered_customer_ordering_session(uuid,text),
 public.cancel_registered_draft_for_exit(uuid),
 public.cancel_registered_customer_drafts_for_logout(integer),public.admit_registered_draft_write(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coordinate_abandoned_draft_cleanup(integer,integer),
 public.admit_guest_draft_write(uuid,text,uuid,text),public.admit_draft_preview_write(uuid,text),
 public.has_unresolved_draft_writes(uuid,uuid),
 public.claim_abandoned_draft_file_cleanup(integer,integer,integer),
 public.recheck_abandoned_draft_file_cleanup(uuid),public.finalize_abandoned_draft_file_cleanup(uuid),
 public.retry_abandoned_draft_file_cleanup(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.cp03a_guard_abandoned_submission() TO postgres;
GRANT EXECUTE ON FUNCTION public.abandoned_draft_schedule_ready() TO postgres;
GRANT EXECUTE ON FUNCTION public.cp03a_initialize_registered_session() TO postgres;
GRANT EXECUTE ON FUNCTION public.cp03a_bind_draft_write() TO postgres;
RESET ROLE;

CREATE TRIGGER cp03a_registered_session_creation AFTER INSERT ON public.order_submissions
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_initialize_registered_session();
CREATE TRIGGER cp03a_bind_registered_attempt AFTER INSERT ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_bind_draft_write();
CREATE TRIGGER cp03a_observe_preview_registration AFTER UPDATE OF preview_bucket,preview_object_path ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_bind_draft_write();
CREATE TRIGGER cp03a_abandoned_submission_guard BEFORE UPDATE ON public.order_submissions
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();
CREATE TRIGGER cp03a_abandoned_order_guard BEFORE INSERT OR UPDATE OF submission_id ON public.orders
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();
CREATE TRIGGER cp03a_abandoned_payment_guard BEFORE INSERT OR UPDATE OF submission_id ON public.payments
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();
CREATE TRIGGER cp03a_abandoned_file_guard BEFORE INSERT OR UPDATE OR DELETE ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();
CREATE TRIGGER cp03a_abandoned_analysis_guard BEFORE INSERT OR UPDATE ON public.file_analyses
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();
CREATE TRIGGER cp03a_abandoned_analysis_page_guard BEFORE INSERT OR UPDATE ON public.file_page_analyses
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_abandoned_submission();

SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.cp03a_guard_abandoned_submission() FROM postgres;
REVOKE EXECUTE ON FUNCTION public.cp03a_initialize_registered_session() FROM postgres;
REVOKE EXECUTE ON FUNCTION public.cp03a_bind_draft_write() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $postcondition$
BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_memberships)
 UNION ALL (SELECT * FROM cp03a_memberships EXCEPT
  SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
   WHERE roleid='swiftpress_function_owner'::regrole))
 OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR pg_catalog.has_schema_privilege('authenticated','swiftpress_abandoned_drafts','USAGE')
 OR pg_catalog.has_schema_privilege('anon','swiftpress_abandoned_drafts','USAGE')
 OR pg_catalog.has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A security postcondition failed';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='swiftpress_abandoned_drafts' OR (n.nspname='public' AND p.proname IN (
   'open_registered_draft_session','create_registered_customer_ordering_session',
   'registered_draft_participation','cancel_registered_customer_drafts_for_logout',
   'cancel_registered_draft_for_exit','admit_registered_draft_write','admit_guest_draft_write',
   'admit_draft_preview_write','has_unresolved_draft_writes','cp03a_initialize_registered_session','cp03a_bind_draft_write','cp03a_guard_abandoned_submission','abandoned_draft_schedule_ready','coordinate_abandoned_draft_cleanup',
   'claim_abandoned_draft_file_cleanup','recheck_abandoned_draft_file_cleanup',
   'finalize_abandoned_draft_file_cleanup','retry_abandoned_draft_file_cleanup')))
  AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
   OR NOT ('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
   OR pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A function security postcondition failed'; END IF;
END $postcondition$;
COMMIT;
