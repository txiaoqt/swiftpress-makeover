-- Human-approved Manual absolute deadline authority; local implementation only.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE proposed_manual_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE proposed_manual_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p) AS metadata FROM pg_proc p
 WHERE oid IN ('public.close_unpaid_manual_submission(uuid,uuid)'::regprocedure,
 'swiftpress_manual.staff_scope(uuid)'::regprocedure,'public.swiftpress_mr09_guard_terminal_submission()'::regprocedure);
DO $preflight$ BEGIN
 IF current_user<>'postgres' OR to_regnamespace('swiftpress_file_retention') IS NULL
  OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_manual_retention_owner')
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole
   AND roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole))
  OR (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.close_unpaid_manual_submission(uuid,uuid)'::regprocedure)<>'1cb8c1345a99d59277d2a73d82f66f9d'
  OR (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='swiftpress_manual.staff_scope(uuid)'::regprocedure)<>'a5246155d104c67ad26d4dec929dfcfa'
  OR (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.swiftpress_mr09_guard_terminal_submission()'::regprocedure)<>'8164c7d01edf32ed73f370a53a65a314'
  OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'
   AND polrelid='public.order_submissions'::regclass AND NOT polpermissive
   AND md5(pg_get_expr(polwithcheck,polrelid))='19343b8e41850fc47b2a8f3a7431b81b') THEN
  RAISE EXCEPTION 'Manual protected prerequisite differs from reviewed proposal' USING ERRCODE='55000'; END IF;
END $preflight$;
CREATE ROLE swiftpress_manual_retention_owner NOLOGIN NOINHERIT NOSUPERUSER
 NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT USAGE,CREATE ON SCHEMA swiftpress_file_retention TO swiftpress_manual_retention_owner;
RESET ROLE;
GRANT USAGE ON SCHEMA public TO swiftpress_manual_retention_owner;
GRANT SELECT(id,branch_id,origin,order_type,customer_id,guest_session_id,status,
 created_at,branch_locked_at,initiating_branch_admin_id)
 ON public.order_submissions TO swiftpress_manual_retention_owner;
GRANT REFERENCES(id) ON public.order_submissions TO swiftpress_manual_retention_owner;
GRANT UPDATE(status) ON public.order_submissions TO swiftpress_manual_retention_owner;
GRANT SELECT(submission_id) ON public.orders,public.payments TO swiftpress_manual_retention_owner;
GRANT SELECT(submission_id,order_id) ON public.order_files TO swiftpress_manual_retention_owner;
CREATE POLICY manual_retention_read ON public.order_submissions FOR SELECT TO swiftpress_manual_retention_owner
 USING(public.swiftpress_is_service_role_request() AND origin='staff_initiated' AND order_type='walk_in'
  AND customer_id IS NULL AND guest_session_id IS NULL);
CREATE POLICY manual_retention_status ON public.order_submissions FOR UPDATE TO swiftpress_manual_retention_owner
 USING(public.swiftpress_is_service_role_request() AND origin='staff_initiated' AND order_type='walk_in'
  AND customer_id IS NULL AND guest_session_id IS NULL)
 WITH CHECK(public.swiftpress_is_service_role_request() AND origin='staff_initiated' AND order_type='walk_in'
  AND customer_id IS NULL AND guest_session_id IS NULL AND status='expired'
  AND isfinite(created_at) AND created_at+interval '24 hours'<=clock_timestamp());
CREATE POLICY manual_retention_orders ON public.orders FOR SELECT TO swiftpress_manual_retention_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_submissions s
  WHERE s.id=orders.submission_id AND s.origin='staff_initiated'));
CREATE POLICY manual_retention_payments ON public.payments FOR SELECT TO swiftpress_manual_retention_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_submissions s
  WHERE s.id=payments.submission_id AND s.origin='staff_initiated'));
CREATE POLICY manual_retention_files ON public.order_files FOR SELECT TO swiftpress_manual_retention_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_submissions s
  WHERE s.id=order_files.submission_id AND s.origin='staff_initiated'));

-- Temporary installer SET authority is restored. Supabase may automatically keep
-- an ADMIN-only creator membership (no SET/INHERIT); no application role gets membership.
GRANT swiftpress_manual_retention_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_manual_retention_owner;
SET LOCAL ROLE swiftpress_manual_retention_owner;
CREATE TABLE swiftpress_file_retention.manual_deadline_expirations(
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),
 request_id uuid NOT NULL UNIQUE,branch_id uuid NOT NULL,
 initiating_branch_admin_id uuid NOT NULL,actor_id uuid CHECK(actor_id IS NULL),
 prior_status public.submission_status NOT NULL CHECK(prior_status IN ('draft','payment_pending')),
 payment_review_required boolean NOT NULL,
 created_at timestamptz NOT NULL,deadline timestamptz NOT NULL,
 closed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 reason text NOT NULL DEFAULT 'absolute_deadline' CHECK(reason='absolute_deadline'),
 CHECK(isfinite(created_at) AND deadline=created_at+interval '24 hours' AND closed_at>=deadline)
);
ALTER TABLE swiftpress_file_retention.manual_deadline_expirations ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_file_retention.manual_deadline_expirations FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_file_retention.manual_deadline_expirations TO swiftpress_manual_retention_owner
 USING(true) WITH CHECK(true);
CREATE FUNCTION swiftpress_file_retention.immutable_manual_expiration() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN RAISE EXCEPTION 'System Manual expiration is permanent' USING ERRCODE='55000'; END $f$;
CREATE TRIGGER immutable_system_expiration BEFORE UPDATE OR DELETE ON swiftpress_file_retention.manual_deadline_expirations
 FOR EACH ROW EXECUTE FUNCTION swiftpress_file_retention.immutable_manual_expiration();
CREATE FUNCTION public.expire_manual_submission_at_deadline(p_submission_id uuid,p_request_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='3s' AS $f$
DECLARE s record;r swiftpress_file_retention.manual_deadline_expirations%ROWTYPE; payment_review boolean;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted retention coordinator required' USING ERRCODE='42501'; END IF;
 IF NOT swiftpress_file_retention.manual_expiration_enabled() THEN
  RETURN jsonb_build_object('submission_id',p_submission_id,'state','disabled'); END IF;
 IF p_request_id IS NULL THEN RAISE EXCEPTION 'Expiration request required' USING ERRCODE='22023'; END IF;
 SELECT id,branch_id,origin,order_type,customer_id,guest_session_id,status,created_at,branch_locked_at,initiating_branch_admin_id
 INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR s.origin<>'staff_initiated' OR s.order_type<>'walk_in' OR s.customer_id IS NOT NULL
  OR s.guest_session_id IS NOT NULL OR s.branch_locked_at IS NULL OR s.initiating_branch_admin_id IS NULL THEN
  RAISE EXCEPTION 'Manual submission unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM swiftpress_file_retention.manual_deadline_expirations WHERE submission_id=s.id;
 IF FOUND THEN RETURN jsonb_build_object('submission_id',s.id,'state','expired','request_id',r.request_id,'deadline',r.deadline,'payment_review_required',r.payment_review_required); END IF;
 IF EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL) THEN
  RETURN jsonb_build_object('submission_id',s.id,'state','protected_order'); END IF;
 -- Expiration retires draft admission, never financial evidence or recovery.
 -- The existing classifier independently rejects unresolved-payment deletion.
 payment_review:=EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id);
 IF s.status NOT IN ('draft','payment_pending') OR NOT isfinite(s.created_at)
  OR s.created_at+interval '24 hours'>clock_timestamp() THEN
  RETURN jsonb_build_object('submission_id',s.id,'state','not_due_or_terminal'); END IF;
 INSERT INTO swiftpress_file_retention.manual_deadline_expirations(submission_id,request_id,branch_id,initiating_branch_admin_id,
  actor_id,prior_status,payment_review_required,created_at,deadline)
 VALUES(s.id,p_request_id,s.branch_id,s.initiating_branch_admin_id,NULL,s.status,payment_review,s.created_at,s.created_at+interval '24 hours');
 UPDATE public.order_submissions SET status='expired' WHERE id=s.id;
 RETURN jsonb_build_object('submission_id',s.id,'state','expired','request_id',p_request_id,'deadline',s.created_at+interval '24 hours','payment_review_required',payment_review);
END $f$;
REVOKE ALL ON FUNCTION public.expire_manual_submission_at_deadline(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.expire_manual_submission_at_deadline(uuid,uuid) TO service_role;
REVOKE ALL ON FUNCTION swiftpress_file_retention.immutable_manual_expiration() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON swiftpress_file_retention.manual_deadline_expirations FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;

-- This new helper requires approved temporary SET authority to the existing
-- capability owner; it changes no existing protected function or policy.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
-- The service-request helper belongs to the registered-order owner, not the
-- capability owner. Temporary authority and its one narrow grant are explicit.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request() TO swiftpress_manual_retention_owner;
RESET ROLE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION swiftpress_file_retention.manual_expiration_enabled() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT public.swiftpress_is_service_role_request() AND EXISTS(
  SELECT 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled)
$f$;
REVOKE ALL ON FUNCTION swiftpress_file_retention.manual_expiration_enabled() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_file_retention.manual_expiration_enabled() TO swiftpress_manual_retention_owner;
CREATE FUNCTION swiftpress_file_retention.revoke_expired_manual_capabilities() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() OR NEW.actor_id IS NOT NULL
  OR NEW.reason<>'absolute_deadline' OR NEW.deadline>clock_timestamp() THEN
  RAISE EXCEPTION 'System expiration receipt required' USING ERRCODE='42501'; END IF;
 UPDATE swiftpress_manual.capabilities SET revoked_at=NEW.closed_at
  WHERE submission_id=NEW.submission_id AND revoked_at IS NULL;
 FOR w IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes
  WHERE submission_id=NEW.submission_id AND managed AND logical_file_id IS NULL ORDER BY attempt_id LOOP
  PERFORM swiftpress_abandoned_drafts.cancel_upload(w.attempt_id);
 END LOOP;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_file_retention.revoke_expired_manual_capabilities() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_file_retention.revoke_expired_manual_capabilities() TO swiftpress_manual_retention_owner;
CREATE OR REPLACE FUNCTION public.coordinate_file_retention(p_limit integer DEFAULT 10) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE s record; d record; c jsonb; cursor_value text; terminal jsonb; n integer:=0; expired integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid retention bound' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'state','disabled','expired',0,'observed',0); END IF;
 FOR s IN SELECT x.id,x.created_at,x.origin FROM public.order_submissions x WHERE x.status NOT IN ('expired','converted')
  AND x.created_at<=statement_timestamp()-interval '24 hours'
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)
  AND (x.origin<>'staff_initiated' OR NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.expirations e
   WHERE e.submission_id=x.id AND (e.observations>=4 OR e.next_check_at>statement_timestamp())))
  ORDER BY x.created_at,x.id LIMIT p_limit LOOP
  -- The new dedicated authority locks Manual rows; the old restrictive policy remains.
  IF s.origin='staff_initiated' THEN
   terminal:=public.expire_manual_submission_at_deadline(s.id,gen_random_uuid());
   INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
    VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN terminal->>'state'='expired'
     THEN CASE WHEN (terminal->>'payment_review_required')::boolean THEN 'payment_finality_or_recovery'
      ELSE 'writer_and_identity_review' END ELSE terminal->>'state' END)
    ON CONFLICT(submission_id) DO UPDATE SET review_reason=excluded.review_reason;
   IF terminal->>'state'='expired' THEN expired:=expired+1; END IF;
   CONTINUE;
  END IF;
  PERFORM 1 FROM public.order_submissions WHERE id=s.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id) THEN CONTINUE; END IF;
  UPDATE public.order_submissions SET status='expired' WHERE id=s.id;
  INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
   VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
    THEN 'payment_finality_or_recovery' ELSE 'writer_and_identity_review' END) ON CONFLICT DO NOTHING;
  expired:=expired+1;
 END LOOP;
 -- Bounded retries become a durable review/alert after four observations.
 UPDATE swiftpress_file_retention.expirations e SET observations=e.observations+1,
  next_check_at=clock_timestamp()+interval '1 hour' WHERE e.submission_id IN (
   SELECT submission_id FROM swiftpress_file_retention.expirations WHERE observations<4 AND next_check_at<=statement_timestamp()
   ORDER BY next_check_at,submission_id LIMIT p_limit);
 SELECT cursor_path INTO cursor_value FROM swiftpress_file_retention.control WHERE singleton;
 FOR d IN SELECT path,object_id,storage_version,bytes FROM swiftpress_abandoned_draft_discovery.discovered_objects
  WHERE cursor_value IS NULL OR path>cursor_value ORDER BY path LIMIT p_limit LOOP
  c:=swiftpress_file_retention.classify(d.path);
  IF (c->>'due_at' IS NOT NULL OR c->>'classification'='protected_order') AND c->>'submission_id' IS NOT NULL AND d.storage_version IS NOT NULL THEN
   INSERT INTO swiftpress_file_retention.objects(path,submission_id,order_id,due_at,object_id,storage_version,bytes,state,reason)
    VALUES(d.path,(c->>'submission_id')::uuid,(c->>'order_id')::uuid,coalesce((c->>'due_at')::timestamptz,'infinity'::timestamptz),d.object_id,d.storage_version,d.bytes,
     CASE WHEN (c->>'deletion_ready')::boolean THEN 'ready' WHEN c->>'classification' IN ('active_draft','completed_retained','protected_order') THEN 'scheduled' ELSE 'review' END,
     coalesce(c->>'reason',c->>'classification')) ON CONFLICT(path) DO UPDATE SET
      order_id=excluded.order_id,due_at=excluded.due_at,state=excluded.state,reason=excluded.reason
     WHERE objects.claim_id IS NULL AND objects.state IN ('scheduled','ready')
      AND objects.submission_id=excluded.submission_id;
  END IF;
  UPDATE swiftpress_file_retention.control SET cursor_path=d.path WHERE singleton; n:=n+1;
 END LOOP;
 IF n=0 THEN UPDATE swiftpress_file_retention.control SET cursor_path=NULL WHERE singleton; END IF;
 -- Recover no destructive request. A lost claim/dispatch stays in review.
 UPDATE swiftpress_file_retention.objects SET state='review',reason='dispatch_or_worker_uncertain'
  WHERE state IN ('claimed','dispatched') AND dispatch_before<=clock_timestamp();
 UPDATE swiftpress_file_retention.control SET last_tick=clock_timestamp() WHERE singleton;
 RETURN jsonb_build_object('protocol',1,'state','observed','expired',expired,'observed',n);
END $f$;


RESET ROLE;
SET LOCAL ROLE swiftpress_manual_retention_owner;
GRANT EXECUTE ON FUNCTION public.expire_manual_submission_at_deadline(uuid,uuid) TO swiftpress_function_owner;
CREATE TRIGGER revoke_system_expiration_capabilities AFTER INSERT ON swiftpress_file_retention.manual_deadline_expirations
 FOR EACH ROW EXECUTE FUNCTION swiftpress_file_retention.revoke_expired_manual_capabilities();
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE CREATE ON SCHEMA swiftpress_file_retention FROM swiftpress_manual_retention_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_manual_retention_owner;
REVOKE swiftpress_manual_retention_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $restoration$ BEGIN
 IF EXISTS(SELECT 1 FROM proposed_manual_metadata old JOIN pg_proc p ON p.oid=old.oid
  WHERE to_jsonb(p) IS DISTINCT FROM old.metadata)
  OR EXISTS((SELECT * FROM proposed_manual_members EXCEPT SELECT * FROM pg_auth_members)
   UNION ALL (SELECT * FROM pg_auth_members WHERE roleid<>'swiftpress_manual_retention_owner'::regrole EXCEPT SELECT * FROM proposed_manual_members))
  OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member='swiftpress_manual_retention_owner'::regrole
   OR (roleid='swiftpress_manual_retention_owner'::regrole AND NOT
    (member='postgres'::regrole AND grantor='supabase_admin'::regrole AND admin_option AND NOT inherit_option AND NOT set_option)))
  OR has_schema_privilege('swiftpress_manual_retention_owner','public','CREATE')
  OR has_schema_privilege('swiftpress_manual_retention_owner','swiftpress_file_retention','CREATE')
  OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'
   AND polrelid='public.order_submissions'::regclass AND NOT polpermissive
   AND md5(pg_get_expr(polwithcheck,polrelid))='19343b8e41850fc47b2a8f3a7431b81b') THEN
  RAISE EXCEPTION 'Manual authority restoration failed' USING ERRCODE='55000'; END IF;
END $restoration$;
COMMIT;
