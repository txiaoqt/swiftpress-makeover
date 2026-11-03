BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- LOCAL IMPLEMENTATION ONLY. No Storage mutation, flag activation or cron
-- activation. Ordered after 20261201152000 despite the CLI's calendar filename.
CREATE TEMP TABLE retention_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole);
CREATE TEMP TABLE retention_function_metadata ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN (
 'swiftpress_abandoned_drafts.cleanup_due(uuid)'::regprocedure,
 'swiftpress_abandoned_drafts.cleanup_file_due(uuid)'::regprocedure,
 'swiftpress_abandoned_draft_discovery.operational_due(uuid)'::regprocedure,
 'swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure,
 'swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure,
 'public.get_guest_submission(uuid,text,uuid)'::regprocedure,
 'public.get_guest_upload_context(uuid,text,uuid)'::regprocedure,
 'swiftpress_abandoned_drafts.assert_upload_open(uuid)'::regprocedure,
 'public.abandoned_draft_schedule_ready()'::regprocedure,
 'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
 'public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)'::regprocedure);
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM retention_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND NOT rolcanlogin
  AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 THEN RAISE EXCEPTION 'Retention installation authority requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE SCHEMA swiftpress_file_retention AUTHORIZATION swiftpress_function_owner;
GRANT SELECT(created_at,expires_at) ON public.order_submissions TO swiftpress_function_owner;
GRANT SELECT(origin) ON public.order_submissions TO swiftpress_function_owner;
GRANT SELECT(status,completed_at,created_at,service_code,pricing_snapshot) ON public.orders TO swiftpress_function_owner;
GRANT SELECT(tarpaulin_layout_revision_bucket,tarpaulin_layout_revision_object_path) ON public.order_files TO swiftpress_function_owner;
GRANT SELECT(status,provider,metadata,exceptional_receipt) ON public.payments TO swiftpress_function_owner;
GRANT UPDATE(retention_delete_at) ON public.order_files TO swiftpress_function_owner;
-- Eligibility and dispatch compare only the discovered provider tuple. RLS below
-- still limits catalog visibility; no Storage write privilege is granted.
GRANT USAGE ON SCHEMA storage TO swiftpress_function_owner;
GRANT SELECT(id,bucket_id,name,version,metadata) ON storage.objects TO swiftpress_function_owner;
CREATE INDEX retention_submission_deadline ON public.order_submissions(created_at,id) WHERE status NOT IN ('expired','converted');
CREATE INDEX retention_completed_deadline ON public.orders(completed_at,id) WHERE status='completed';
CREATE POLICY retention_service_expiration ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request()) WITH CHECK(public.swiftpress_is_service_role_request() AND status='expired');
-- The existing owner has column privileges; these policies admit only the
-- current authorized identity or the trusted service, including manual orders.
CREATE POLICY retention_order_visibility ON public.orders FOR SELECT TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() OR customer_id=public.current_profile_id()
  OR public.is_branch_admin_for(branch_id) OR public.is_super_admin());
CREATE POLICY retention_submission_visibility ON public.order_submissions FOR SELECT TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() OR customer_id=public.current_profile_id()
  OR public.is_branch_admin_for(branch_id) OR public.is_super_admin());
CREATE POLICY retention_deadline_update ON public.order_files FOR UPDATE TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=order_files.submission_id AND o.status='completed'))
 WITH CHECK(EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=order_files.submission_id AND o.status='completed'));

SET LOCAL ROLE swiftpress_function_owner;
REVOKE ALL ON SCHEMA swiftpress_file_retention FROM PUBLIC,anon,authenticated,service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_file_retention REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_file_retention REVOKE ALL ON TABLES FROM PUBLIC;
CREATE TABLE swiftpress_file_retention.control (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 maintenance_enabled boolean NOT NULL DEFAULT false, deletion_enabled boolean NOT NULL DEFAULT false,
 cursor_path text, last_tick timestamptz
);
INSERT INTO swiftpress_file_retention.control(singleton) VALUES(true);
CREATE TABLE swiftpress_file_retention.expirations (
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),
 deadline timestamptz NOT NULL, observed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 review_reason text NOT NULL, observations integer NOT NULL DEFAULT 1,
 next_check_at timestamptz NOT NULL DEFAULT clock_timestamp()+interval '15 minutes'
);
CREATE TABLE swiftpress_file_retention.objects (
 path text PRIMARY KEY, submission_id uuid NOT NULL REFERENCES public.order_submissions(id), order_id uuid,
 due_at timestamptz NOT NULL, object_id uuid NOT NULL, storage_version text NOT NULL, bytes bigint NOT NULL CHECK(bytes>=0),
 state text NOT NULL CHECK(state IN ('scheduled','ready','review','claimed','dispatched','operationally_absent')),
 reason text NOT NULL, claim_id uuid, dispatch_before timestamptz, checked_at timestamptz,
 evidence jsonb, observed_at timestamptz, physical_erasure boolean NOT NULL DEFAULT false CHECK(NOT physical_erasure)
);
CREATE INDEX retention_objects_due ON swiftpress_file_retention.objects(due_at,path) WHERE state IN ('scheduled','ready');
CREATE INDEX retention_expirations_retry ON swiftpress_file_retention.expirations(next_check_at,submission_id) WHERE observations<4;
DO $rls$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['control','expirations','objects'] LOOP
  EXECUTE format('ALTER TABLE swiftpress_file_retention.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE swiftpress_file_retention.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_only ON swiftpress_file_retention.%I TO swiftpress_function_owner USING(true) WITH CHECK(true)',t);
 END LOOP;
END $rls$;

CREATE FUNCTION swiftpress_file_retention.submission_open(p_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_id AND
  (EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
   OR (s.status<>'expired' AND s.created_at+interval '24 hours'>statement_timestamp())))
$f$;

-- The submission row is the existing shared serialization boundary. Observing
-- a deadline rejects admission even before the bounded coordinator visits it.
CREATE FUNCTION public.guard_absolute_draft_deadline() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE sid uuid; s record; oid uuid; order_row record;
BEGIN
 IF TG_TABLE_NAME='order_submissions' THEN
  IF TG_OP='INSERT' THEN
   NEW.expires_at:=NEW.created_at+interval '24 hours'; RETURN NEW;
  END IF;
  IF NEW.created_at IS DISTINCT FROM OLD.created_at THEN
   RAISE EXCEPTION 'Draft creation time is immutable' USING ERRCODE='55000'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.orders WHERE submission_id=OLD.id) THEN
   IF NEW.status='expired' AND to_jsonb(NEW)-ARRAY['status','updated_at']=to_jsonb(OLD)-ARRAY['status','updated_at'] THEN RETURN NEW; END IF;
   IF OLD.status='expired' OR OLD.created_at+interval '24 hours'<=clock_timestamp() THEN
    RAISE EXCEPTION 'This order setup has expired' USING ERRCODE='55000'; END IF;
   NEW.expires_at:=OLD.created_at+interval '24 hours';
  END IF;
  RETURN NEW;
 ELSIF TG_TABLE_NAME='file_analyses' THEN
  SELECT submission_id INTO sid FROM public.order_files WHERE id=NEW.file_id;
 ELSIF TG_TABLE_NAME='file_page_analyses' THEN
  SELECT f.submission_id INTO sid FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=NEW.file_analysis_id;
 ELSE sid:=NEW.submission_id;
 END IF;
 SELECT id,created_at,status INTO s FROM public.order_submissions WHERE id=sid FOR UPDATE;
 SELECT id,status,completed_at INTO order_row FROM public.orders WHERE submission_id=sid;
 oid:=order_row.id;
 -- Existing durable-worker release records cancellation after expiration. This
 -- closes an admitted operation without accepting results or another artifact.
 IF TG_TABLE_NAME='file_analyses' AND TG_OP='UPDATE' THEN
  IF OLD.status IN ('queued','processing') AND NEW.status='failed' AND NEW.error_code='canceled'
   AND nullif(btrim(NEW.error_message),'') IS NOT NULL AND NEW.completed_at IS NOT NULL AND isfinite(NEW.completed_at)
   AND NEW.total_pages IS NULL AND NEW.summary='{}'::jsonb AND NEW.worker_id IS NULL AND NEW.lease_expires_at IS NULL
   AND to_jsonb(NEW)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at']
    =to_jsonb(OLD)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at'] THEN RETURN NEW; END IF;
 END IF;
 IF oid IS NOT NULL THEN
  IF order_row.status='completed' AND order_row.completed_at+interval '1 hour'<=clock_timestamp()
   AND TG_TABLE_NAME IN ('order_files','file_analyses','file_page_analyses','writes') THEN
   IF TG_TABLE_NAME='order_files' AND TG_OP='UPDATE' AND
    to_jsonb(NEW)-ARRAY['retention_delete_at','updated_at']=to_jsonb(OLD)-ARRAY['retention_delete_at','updated_at'] THEN RETURN NEW; END IF;
   IF TG_TABLE_NAME='writes' AND TG_OP='UPDATE' THEN
    IF NEW.writer_phase IS NOT DISTINCT FROM OLD.writer_phase OR NEW.writer_phase IN ('storage_accepted','no_write') THEN RETURN NEW; END IF;
   END IF;
   RAISE EXCEPTION 'File retention deadline reached' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
 END IF;
 IF s.id IS NULL THEN RAISE EXCEPTION 'Submission unavailable' USING ERRCODE='55000'; END IF;
 IF s.status='expired' OR s.created_at+interval '24 hours'<=clock_timestamp() THEN
  -- Existing payment rows may still receive signed provider evidence. No
  -- payment status is manufactured, and no new payment/order is admitted.
  IF TG_TABLE_NAME='payments' THEN
   IF TG_OP='UPDATE' THEN
    IF NEW.submission_id=OLD.submission_id THEN RETURN NEW; END IF;
   ELSIF NEW.exceptional_receipt AND NEW.status='successful' AND public.swiftpress_is_service_role_request() THEN
    -- Keep the existing signed-gateway exceptional-receipt mechanism. Its
    -- original MR08 owner, provider identity and amount guards still run.
    RETURN NEW;
   END IF;
  END IF;
  IF TG_TABLE_NAME='writes' AND TG_OP='UPDATE' THEN
   -- Permit observation/closure of already admitted operations, never a new start.
   IF NEW.writer_phase IS NOT DISTINCT FROM OLD.writer_phase OR NEW.writer_phase IN ('storage_accepted','no_write') THEN RETURN NEW; END IF;
  END IF;
  RAISE EXCEPTION 'This order setup has expired' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END $f$;

-- File trigger wins over later 30-day assignments in every release routine.
-- Order trigger also covers services/origins that never assign a file deadline.
CREATE FUNCTION public.enforce_completed_file_deadline() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE deadline timestamptz;
BEGIN
 IF TG_TABLE_NAME='orders' THEN
  IF NEW.status='completed' AND NEW.completed_at IS NOT NULL AND isfinite(NEW.completed_at) THEN
   UPDATE public.order_files SET retention_delete_at=NEW.completed_at+interval '1 hour'
    WHERE submission_id=NEW.submission_id AND deleted_at IS NULL
     AND retention_delete_at IS DISTINCT FROM NEW.completed_at+interval '1 hour';
  END IF;
 ELSE
  SELECT completed_at+interval '1 hour' INTO deadline FROM public.orders
   WHERE submission_id=NEW.submission_id AND status='completed' AND completed_at IS NOT NULL AND isfinite(completed_at);
  IF FOUND THEN NEW.retention_delete_at:=deadline; END IF;
 END IF;
 RETURN NEW;
END $f$;

-- Read-only classification. Neither an absent pointer nor age authorizes a
-- DELETE. Exact shared references, including current revision pointers, win.
CREATE FUNCTION swiftpress_file_retention.classify(p_path text) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE sid uuid; oid uuid; s record; o record; deadline timestamptz; kind text; reason text;
 owners integer; w record; revision_order uuid; expected_path text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_path IS NULL OR length(p_path)>1024 OR p_path~'[[:cntrl:]\\]' THEN
  RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','invalid_namespace'); END IF;
 IF p_path~'^tarpaulin-revisions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](pdf|png|jpg|jpeg)$' THEN
  revision_order:=split_part(p_path,'/',2)::uuid;
  SELECT submission_id INTO sid FROM public.orders WHERE id=revision_order AND service_code='tarpaulin_printing';
 END IF;
 SELECT count(DISTINCT x.submission_id),min(x.submission_id::text)::uuid INTO owners,oid FROM (
  SELECT submission_id FROM public.order_files WHERE
   (original_bucket='order-files' AND original_object_path=p_path) OR
   (preview_bucket='order-files' AND preview_object_path=p_path) OR
   (tarpaulin_layout_revision_bucket='order-files' AND tarpaulin_layout_revision_object_path=p_path)
  UNION SELECT submission_id FROM swiftpress_abandoned_drafts.writes WHERE bucket='order-files' AND object_path=p_path
  UNION SELECT sid WHERE sid IS NOT NULL) x;
 IF owners<>1 THEN RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','unknown_or_shared_owner'); END IF;
 sid:=oid;
 SELECT id,branch_id,customer_id,guest_session_id,order_type,origin,status,created_at,service_code INTO s FROM public.order_submissions WHERE id=sid;
 SELECT id,status,completed_at,created_at,pricing_snapshot INTO o FROM public.orders WHERE submission_id=sid;
 IF o.id IS NOT NULL THEN
  IF o.status IN ('pending','confirmed','processing','ready_for_claiming') THEN kind:='protected_order';
  ELSIF o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at) AND o.completed_at>=o.created_at THEN
   deadline:=o.completed_at+interval '1 hour';
   kind:=CASE WHEN deadline>statement_timestamp() THEN 'completed_retained' ELSE 'completed_due' END;
  ELSE kind:='review'; reason:='order_lifecycle'; END IF;
 ELSE
  deadline:=s.created_at+interval '24 hours';
  kind:=CASE WHEN deadline>statement_timestamp() THEN 'active_draft' ELSE 'expired_draft' END;
  IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid AND
   (p.status='successful' OR p.status='pending' OR (p.provider='paymongo' AND NOT
    (p.metadata ? 'noncollectible_resolution_reference' AND p.metadata ? 'noncollectible_resolved_by' AND p.metadata ? 'noncollectible_resolved_at')))) THEN
   kind:='payment_review'; reason:='payment_finality_or_recovery';
  END IF;
 END IF;
 IF kind IN ('completed_due','expired_draft') THEN
  IF o.id IS NULL AND s.status<>'expired' THEN reason:='expiration_pending';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND f.order_id IS NOT NULL AND f.order_id IS DISTINCT FROM o.id) THEN reason:='conflicting_order_reference';
  ELSIF revision_order IS NOT NULL AND revision_order IS DISTINCT FROM o.id THEN reason:='revision_order_mismatch';
  ELSIF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=sid AND validation_status='pending') THEN reason:='validation_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=sid AND a.status IN ('queued','processing')) THEN reason:='analysis_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND public.has_unresolved_draft_writes(sid,f.id)) THEN reason:='writer_finality_missing';
  ELSIF revision_order IS NOT NULL AND s.service_code='tarpaulin_printing'
   AND o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true' THEN reason:='revision_writer_finality_unavailable';
  ELSIF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=sid) OR
    EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=sid) THEN reason:='existing_cleanup_authority';
  ELSIF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes x WHERE x.submission_id=sid AND
    (x.state NOT IN ('resolved','retired') OR x.admission_closed_at IS NULL OR x.finality_verified_at IS NULL
     OR x.finality_verified_at<x.admission_closed_at OR nullif(btrim(x.finality_reference),'') IS NULL
     OR (x.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(x.attempt_id)))) THEN reason:='writer_unresolved';
  ELSE
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   -- Only qualified exclusive per-attempt namespaces carry deletion proof.
   -- Historical signed revision URLs do not yet have such a producer.
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL THEN reason:='writer_finality_missing';
   ELSE
    IF w.writer='registered_direct' AND s.order_type='registered' AND s.customer_id IS NOT NULL THEN
     expected_path:='registered/'||s.customer_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='guest_signed' AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL THEN
     expected_path:='walk-in/'||s.guest_session_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='manual_managed' AND s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NULL THEN
     expected_path:='manual/'||s.branch_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
     expected_path:='validation-previews/registered/'||sid::text||'/'||w.logical_file_id::text||'/'||w.attempt_id::text||'.pdf';
    END IF;
    IF expected_path IS DISTINCT FROM p_path THEN reason:='namespace_or_writer_model_unsupported'; END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('classification',kind,'submission_id',sid,'order_id',o.id,'due_at',deadline,
  'deletion_ready',kind IN ('completed_due','expired_draft') AND reason IS NULL,'reason',reason);
END $f$;

CREATE FUNCTION public.inspect_file_retention(p_after text DEFAULT NULL,p_limit integer DEFAULT 20) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN RAISE EXCEPTION 'Invalid inventory bound' USING ERRCODE='22023'; END IF;
 RETURN jsonb_build_object('protocol',1,'authorizes_deletion',false,'objects',coalesce((
  SELECT jsonb_agg(jsonb_build_object('path',d.path,'first_object_id',d.object_id,'first_version',d.storage_version,
   'retention',swiftpress_file_retention.classify(d.path)) ORDER BY d.path) FROM
   (SELECT path,object_id,storage_version FROM swiftpress_abandoned_draft_discovery.discovered_objects
    WHERE p_after IS NULL OR path>p_after ORDER BY path LIMIT p_limit) d),'[]'::jsonb));
END $f$;

-- Bounded operational visibility includes drafts without any discovered object.
-- A review row is evidence of a blocker, never an authorization to delete.
CREATE FUNCTION public.inspect_file_retention_reviews(p_after_submission uuid DEFAULT NULL,p_after_path text DEFAULT NULL,p_limit integer DEFAULT 20)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN RAISE EXCEPTION 'Invalid review bound' USING ERRCODE='22023'; END IF;
 RETURN jsonb_build_object('protocol',1,'authorizes_deletion',false,
  'expirations',coalesce((SELECT jsonb_agg(to_jsonb(e) ORDER BY submission_id) FROM
   (SELECT submission_id,deadline,review_reason,observations,next_check_at FROM swiftpress_file_retention.expirations
    WHERE p_after_submission IS NULL OR submission_id>p_after_submission ORDER BY submission_id LIMIT p_limit)e),'[]'::jsonb),
  'objects',coalesce((SELECT jsonb_agg(to_jsonb(o) ORDER BY path) FROM
   (SELECT path,submission_id,order_id,reason,claim_id,observed_at,physical_erasure FROM swiftpress_file_retention.objects
    WHERE state='review' AND (p_after_path IS NULL OR path>p_after_path) ORDER BY path LIMIT p_limit)o),'[]'::jsonb));
END $f$;

CREATE FUNCTION public.coordinate_file_retention(p_limit integer DEFAULT 10) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE s record; d record; c jsonb; cursor_value text; n integer:=0; expired integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid retention bound' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'state','disabled','expired',0,'observed',0); END IF;
 FOR s IN SELECT x.id,x.created_at,x.origin FROM public.order_submissions x WHERE x.status NOT IN ('expired','converted')
  AND x.created_at<=statement_timestamp()-interval '24 hours'
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.expirations e WHERE e.submission_id=x.id
   AND e.review_reason='manual_expiration_authority_requires_architecture')
  ORDER BY x.created_at,x.id LIMIT p_limit FOR UPDATE OF x SKIP LOCKED LOOP
  -- MR09 deliberately forbids service-context Manual mutations. Preserve that
  -- restrictive boundary rather than letting one blocked origin abort the batch.
  -- The admission trigger still enforces the absolute deadline before this read.
  IF s.origin='staff_initiated' THEN
   INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
    VALUES(s.id,s.created_at+interval '24 hours','manual_expiration_authority_requires_architecture') ON CONFLICT DO NOTHING;
   CONTINUE;
  END IF;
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

-- Immutable one-shot manifests. Ambiguity requires independent review; neither
-- a restart nor an expired lease issues a second destructive permit.
CREATE FUNCTION swiftpress_file_retention.guard_manifest() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' OR (NEW.path,NEW.submission_id,NEW.object_id,NEW.storage_version,NEW.bytes)
  IS DISTINCT FROM (OLD.path,OLD.submission_id,OLD.object_id,OLD.storage_version,OLD.bytes)
  OR (OLD.claim_id IS NOT NULL AND (NEW.order_id,NEW.due_at) IS DISTINCT FROM (OLD.order_id,OLD.due_at))
  OR (OLD.claim_id IS NOT NULL AND NEW.claim_id IS DISTINCT FROM OLD.claim_id)
  OR (OLD.evidence IS NOT NULL AND NEW IS DISTINCT FROM OLD) THEN
  RAISE EXCEPTION 'Retention identity and observations are immutable' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER retention_manifest BEFORE UPDATE OR DELETE ON swiftpress_file_retention.objects FOR EACH ROW EXECUTE FUNCTION swiftpress_file_retention.guard_manifest();

CREATE FUNCTION public.claim_file_retention_cleanup() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; c jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled AND deletion_enabled)
  OR NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_file_retention.objects WHERE state IN ('claimed','dispatched'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN RETURN NULL; END IF;
 FOR q IN SELECT * FROM swiftpress_file_retention.objects WHERE state IN ('scheduled','ready') AND due_at<=statement_timestamp()
  ORDER BY due_at,path LIMIT 10 LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE; END IF;
  PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[q.path]);
  PERFORM 1 FROM swiftpress_file_retention.objects WHERE path=q.path AND claim_id IS NULL FOR UPDATE;
  IF NOT FOUND THEN CONTINUE; END IF;
  c:=swiftpress_file_retention.classify(q.path);
  IF c->'deletion_ready' IS DISTINCT FROM 'true'::jsonb THEN
   UPDATE swiftpress_file_retention.objects SET state='review',reason=coalesce(c->>'reason','protected') WHERE path=q.path; CONTINUE; END IF;
  IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=q.path AND id=q.object_id
   AND version=q.storage_version AND metadata->>'size'=q.bytes::text) THEN
   UPDATE swiftpress_file_retention.objects SET state='review',reason='identity_or_absence_review' WHERE path=q.path; CONTINUE; END IF;
  UPDATE swiftpress_file_retention.objects SET state='claimed',order_id=(c->>'order_id')::uuid,due_at=(c->>'due_at')::timestamptz,
   claim_id=gen_random_uuid(),dispatch_before=clock_timestamp()+interval '30 seconds' WHERE path=q.path RETURNING * INTO q;
  INSERT INTO swiftpress_abandoned_drafts.executions(id,state,lease_until)
   VALUES(q.claim_id,'active',clock_timestamp()+interval '2 minutes');
  RETURN jsonb_build_object('protocol',1,'cohort','retention','bucket','order-files','path',q.path,'submission_id',q.submission_id,
   'order_id',q.order_id,'object_id',q.object_id,'storage_version',q.storage_version,'bytes',q.bytes,'claim_id',q.claim_id,'dispatch_before',q.dispatch_before);
 END LOOP;
 RETURN NULL;
END $f$;

CREATE FUNCTION public.dispatch_file_retention_cleanup(p_claim uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; c jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO q FROM swiftpress_file_retention.objects WHERE claim_id=p_claim;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[q.path]);
 SELECT * INTO q FROM swiftpress_file_retention.objects WHERE claim_id=p_claim FOR UPDATE;
 c:=swiftpress_file_retention.classify(q.path);
 IF q.state<>'claimed' OR q.dispatch_before<=clock_timestamp() OR c->'deletion_ready' IS DISTINCT FROM 'true'::jsonb
  OR (c->>'order_id')::uuid IS DISTINCT FROM q.order_id
  OR NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled AND deletion_enabled)
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=q.path AND id=q.object_id
   AND version=q.storage_version AND metadata->>'size'=q.bytes::text) THEN RETURN false; END IF;
 UPDATE swiftpress_file_retention.objects SET state='dispatched',checked_at=clock_timestamp() WHERE claim_id=p_claim;
 RETURN true;
END $f$;

CREATE FUNCTION public.record_file_retention_cleanup(p_claim uuid,p_outcome text,p_evidence jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE q record; accepted boolean; obj jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_outcome IS NULL OR p_outcome NOT IN ('acknowledged','uncertain','rejected','identity_mismatch','protected')
  OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' OR octet_length(p_evidence::text)>20000
  OR p_evidence->'physical_erasure' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'Invalid retention observation' USING ERRCODE='22023'; END IF;
 SELECT * INTO q FROM swiftpress_file_retention.objects WHERE claim_id=p_claim FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 IF q.evidence IS NOT NULL THEN
  RETURN q.evidence=p_evidence AND (p_evidence->'absent' IS DISTINCT FROM 'true'::jsonb OR q.state='operationally_absent');
 END IF;
 obj:=p_evidence->'response'->'objects'->0;
 accepted:=p_outcome='acknowledged' AND q.checked_at IS NOT NULL
  AND p_evidence->'absent'='true'::jsonb AND p_evidence->'absence_response' IN
   ('{"http_status":400,"status":404,"code":"NoSuchKey"}'::jsonb,'{"http_status":404,"status":404,"code":"NoSuchKey"}'::jsonb)
  AND p_evidence->'response'->'status'='200'::jsonb AND jsonb_typeof(p_evidence->'response'->'objects')='array'
  AND jsonb_array_length(p_evidence->'response'->'objects')=1
  AND obj->>'id'=q.object_id::text AND obj->>'version'=q.storage_version AND obj->>'name'=q.path
  AND obj->>'bucket_id'='order-files' AND obj->'metadata'->'size'=to_jsonb(q.bytes)
  AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=q.path);
 UPDATE swiftpress_file_retention.objects SET state=CASE WHEN coalesce(accepted,false) THEN 'operationally_absent' ELSE 'review' END,
  reason=CASE WHEN coalesce(accepted,false) THEN 'authorized_api_absence_not_physical_erasure' ELSE p_outcome END,
  evidence=p_evidence,observed_at=clock_timestamp() WHERE claim_id=p_claim;
 UPDATE swiftpress_abandoned_drafts.executions SET state=CASE WHEN coalesce(accepted,false) OR q.checked_at IS NULL THEN 'done' ELSE 'review' END,
  ended_at=coalesce(ended_at,clock_timestamp()) WHERE id=p_claim;
 -- The caller may report API absence only when SQL accepted that evidence.
 RETURN p_evidence->'absent' IS DISTINCT FROM 'true'::jsonb OR coalesce(accepted,false);
END $f$;

-- Persistent tombstones serialize with all database references and writer
-- reservations. No uncertain request releases its fence automatically.
CREATE FUNCTION public.guard_retention_object_references() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE paths text[]; sid uuid;
BEGIN
 IF TG_TABLE_NAME='orders' THEN
  sid:=NEW.submission_id;
  PERFORM 1 FROM public.order_submissions WHERE id=sid FOR UPDATE;
  IF (NEW.status,NEW.completed_at,NEW.submission_id) IS DISTINCT FROM (OLD.status,OLD.completed_at,OLD.submission_id)
   AND EXISTS(SELECT 1 FROM swiftpress_file_retention.objects WHERE submission_id IN (sid,OLD.submission_id) AND claim_id IS NOT NULL) THEN
   RAISE EXCEPTION 'Order lifecycle retired for retention cleanup' USING ERRCODE='55000'; END IF;
  RETURN NEW;
 ELSIF TG_TABLE_NAME='order_files' THEN
  sid:=NEW.submission_id; paths:=ARRAY[NEW.original_object_path,NEW.preview_object_path,NEW.tarpaulin_layout_revision_object_path];
  IF TG_OP='UPDATE' THEN paths:=paths||ARRAY[OLD.original_object_path,OLD.preview_object_path,OLD.tarpaulin_layout_revision_object_path]; END IF;
 ELSE sid:=NEW.submission_id; paths:=ARRAY[NEW.object_path]; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=sid FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(paths);
 IF EXISTS(SELECT 1 FROM swiftpress_file_retention.objects WHERE path=ANY(paths) AND claim_id IS NOT NULL) THEN
  -- Deadline-only correction does not introduce a reference or provider write.
  IF TG_TABLE_NAME='order_files' AND TG_OP='UPDATE' AND
   to_jsonb(NEW)-ARRAY['retention_delete_at','updated_at']=to_jsonb(OLD)-ARRAY['retention_delete_at','updated_at'] THEN RETURN NEW; END IF;
  RAISE EXCEPTION 'Storage identity retired for retention cleanup' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;

CREATE FUNCTION public.get_registered_draft_retention_state(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' OR NOT EXISTS(SELECT 1 FROM public.order_submissions
  WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered') THEN
  RAISE EXCEPTION 'Order setup unavailable' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('protocol',1,'can_continue',swiftpress_file_retention.submission_open(p_submission_id));
END $f$;
REVOKE ALL ON FUNCTION public.get_registered_draft_retention_state(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_draft_retention_state(uuid) TO authenticated;

-- Restrictive browser upload gate complements existing ownership policies.
-- Unknown namespaces retain their existing policy; no new namespace is granted.
CREATE FUNCTION public.retention_storage_admission(p_path text) RETURNS boolean
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE sid text;
BEGIN
 IF p_path ~ '^(registered|walk-in|manual)/' OR p_path ~ '^validation-previews/registered/' THEN
  sid:=split_part(p_path,'/',3);
  IF sid !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RETURN false; END IF;
  RETURN swiftpress_file_retention.submission_open(sid::uuid);
 END IF;
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION public.retention_storage_admission(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.retention_storage_admission(text) TO anon,authenticated;

-- Add only a younger-than-24h exclusion to existing abandoned authorities.
-- Existing history/claims and every other eligibility condition stay intact.
DO $protect_legacy$ DECLARE r record; definition text; body text; injection text; pos integer; BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('swiftpress_abandoned_drafts.cleanup_due(uuid)','SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id AND s.created_at+interval ''24 hours''>statement_timestamp()'),
  ('swiftpress_abandoned_drafts.cleanup_file_due(uuid)','SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id AND s.created_at+interval ''24 hours''>statement_timestamp()'),
  ('swiftpress_abandoned_draft_discovery.operational_due(uuid)','SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval ''24 hours''>statement_timestamp()'),
  ('swiftpress_abandoned_drafts.orphan_due(uuid)','SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval ''24 hours''>statement_timestamp()'),
  ('swiftpress_abandoned_draft_discovery.legacy_path_due(text)','SELECT 1 FROM public.order_submissions s WHERE s.id::text=split_part(p_path,''/'',3) AND s.created_at+interval ''24 hours''>statement_timestamp()')
 ) x(signature,predicate) LOOP
  SELECT p.prosrc,pg_get_functiondef(p.oid) INTO body,definition FROM pg_proc p WHERE p.oid=r.signature::regprocedure;
  pos:=position(E'BEGIN\n' IN replace(body,chr(13),''));
  IF pos=0 THEN RAISE EXCEPTION 'Legacy retention guard anchor unavailable: %',r.signature USING ERRCODE='55000'; END IF;
  injection:=E'\n IF EXISTS('||r.predicate||E') THEN RETURN NULL; END IF;\n';
  EXECUTE replace(definition,body,overlay(replace(body,chr(13),'') placing injection from pos+5 for 0));
 END LOOP;
END $protect_legacy$;

-- Guest read/continuation and managed writer admission must observe the same
-- deadline even before the expiration sweep. Preserve all existing credentials,
-- signatures, metadata and grants; this only adds a fail-closed exclusion.
DO $admission$ DECLARE r record; definition text; body text; pos integer; BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('public.get_guest_submission(uuid,text,uuid)','p_submission_id'),
  ('public.get_guest_upload_context(uuid,text,uuid)','p_submission_id'),
  ('swiftpress_abandoned_drafts.assert_upload_open(uuid)','p_submission_id')
 ) x(signature,argument) LOOP
  SELECT p.prosrc,pg_get_functiondef(p.oid) INTO body,definition FROM pg_proc p WHERE p.oid=r.signature::regprocedure;
  pos:=position(E'BEGIN\n' IN replace(body,chr(13),''));
  IF pos=0 THEN RAISE EXCEPTION 'Admission deadline anchor unavailable: %',r.signature USING ERRCODE='55000'; END IF;
  EXECUTE replace(definition,body,overlay(replace(body,chr(13),'') placing
   E'\n IF NOT swiftpress_file_retention.submission_open('||r.argument||E') THEN RAISE EXCEPTION ''This order setup has expired'' USING ERRCODE=''55000''; END IF;\n'
   from pos+5 for 0));
 END LOOP;
END $admission$;

-- Extend readiness while preserving the existing SQL predicate and metadata.
DO $readiness$ DECLARE definition text; body text; BEGIN
 SELECT p.prosrc,pg_get_functiondef(p.oid) INTO body,definition FROM pg_proc p
  WHERE p.oid='public.abandoned_draft_schedule_ready()'::regprocedure AND p.proowner='swiftpress_function_owner'::regrole;
 IF body IS NULL THEN RAISE EXCEPTION 'Scheduler readiness baseline unavailable' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,body,'SELECT ('||regexp_replace(btrim(body),';[[:space:]]*$','')||') OR EXISTS('
  ||'SELECT 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled)');
END $readiness$;

REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_file_retention FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER retention_absolute_write BEFORE INSERT OR UPDATE ON swiftpress_abandoned_drafts.writes FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_reference_write BEFORE INSERT OR UPDATE ON swiftpress_abandoned_drafts.writes FOR EACH ROW EXECUTE FUNCTION public.guard_retention_object_references();
DO $manual_admission$ BEGIN
 IF to_regclass('swiftpress_manual.capabilities') IS NOT NULL THEN
  EXECUTE 'CREATE TRIGGER retention_absolute_capability BEFORE INSERT ON swiftpress_manual.capabilities FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline()';
 END IF;
END $manual_admission$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_file_retention FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.guard_absolute_draft_deadline(),public.enforce_completed_file_deadline(),public.guard_retention_object_references(),
 public.inspect_file_retention_reviews(uuid,text,integer),public.inspect_file_retention(text,integer),public.coordinate_file_retention(integer),public.claim_file_retention_cleanup(),
 public.dispatch_file_retention_cleanup(uuid),public.record_file_retention_cleanup(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.inspect_file_retention_reviews(uuid,text,integer),public.inspect_file_retention(text,integer),public.coordinate_file_retention(integer),public.claim_file_retention_cleanup(),
 public.dispatch_file_retention_cleanup(uuid),public.record_file_retention_cleanup(uuid,text,jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.guard_absolute_draft_deadline(),public.enforce_completed_file_deadline(),public.guard_retention_object_references() TO postgres;
RESET ROLE;

-- Lifecycle-only exclusions on payment initiation, including reuse of an
-- existing pending attempt. Amounts, finalizers and financial rules stay intact.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
DO $payment_admission$ DECLARE signature text; definition text; body text; pos integer; BEGIN
 FOREACH signature IN ARRAY ARRAY['public.get_or_create_registered_customer_paymongo_payment(uuid)',
  'public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)'] LOOP
  SELECT p.prosrc,pg_get_functiondef(p.oid) INTO body,definition FROM pg_proc p WHERE p.oid=signature::regprocedure
   AND p.proowner='swiftpress_registered_order_owner'::regrole;
  pos:=position(E'BEGIN\n' IN replace(body,chr(13),''));
  IF body IS NULL OR pos=0 THEN RAISE EXCEPTION 'Payment admission baseline unavailable: %',signature USING ERRCODE='55000'; END IF;
  definition:=replace(definition,body,overlay(replace(body,chr(13),'') placing
   E'\n IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_submission_id AND (s.status=''expired'' OR s.created_at+interval ''24 hours''<=clock_timestamp()) AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)) THEN RAISE EXCEPTION ''This order setup has expired'' USING ERRCODE=''55000''; END IF;\n'
   from pos+5 for 0));
  EXECUTE 'SET LOCAL ROLE swiftpress_registered_order_owner';
  EXECUTE definition;
  EXECUTE 'RESET ROLE';
 END LOOP;
END $payment_admission$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

CREATE TRIGGER retention_absolute_submission BEFORE INSERT OR UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_order BEFORE INSERT OR UPDATE OF submission_id ON public.orders FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_payment BEFORE INSERT OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_file BEFORE INSERT OR UPDATE ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_analysis BEFORE INSERT OR UPDATE ON public.file_analyses FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_page BEFORE INSERT OR UPDATE ON public.file_page_analyses FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_finishing BEFORE INSERT OR UPDATE ON public.submission_finishing_items FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_cost BEFORE INSERT OR UPDATE ON public.submission_cost_items FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_tarpaulin BEFORE INSERT OR UPDATE ON public.submission_tarpaulin_details FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_absolute_addon BEFORE INSERT OR UPDATE ON public.submission_tarpaulin_addons FOR EACH ROW EXECUTE FUNCTION public.guard_absolute_draft_deadline();
CREATE TRIGGER retention_completed_order AFTER INSERT OR UPDATE OF status,completed_at ON public.orders FOR EACH ROW EXECUTE FUNCTION public.enforce_completed_file_deadline();
CREATE TRIGGER retention_completed_file BEFORE INSERT OR UPDATE OF retention_delete_at,order_id ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.enforce_completed_file_deadline();
CREATE TRIGGER retention_reference_file BEFORE INSERT OR UPDATE ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.guard_retention_object_references();
CREATE TRIGGER retention_reference_order BEFORE UPDATE OF status,completed_at,submission_id ON public.orders FOR EACH ROW EXECUTE FUNCTION public.guard_retention_object_references();
CREATE POLICY retention_browser_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon,authenticated
 WITH CHECK(bucket_id<>'order-files' OR public.retention_storage_admission(name));
CREATE POLICY retention_browser_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon,authenticated
 USING(bucket_id<>'order-files' OR public.retention_storage_admission(name))
 WITH CHECK(bucket_id<>'order-files' OR public.retention_storage_admission(name));
-- Preserve the existing bounded CP03A cron cadence (currently */15 * * * *).
-- One authenticated first invocation at release handles immediate startup;
-- steady-state cleanup reuses the existing job without a higher polling rate.
-- Do not create a second cron job or run cron.alter_job in this migration.

-- The restricted owner sees only exact already-discovered identities here.
CREATE POLICY retention_discovered_identity ON storage.objects FOR SELECT TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() AND bucket_id='order-files' AND
  EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.discovered_objects d WHERE d.path=objects.name));

-- Installation has no authenticated request. Defer historical metadata updates
-- to this explicit service operation after all eight release migrations install.
-- Existing managed-receipt triggers must validate every updated file normally.
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.backfill_completed_file_retention() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='30s' SET lock_timeout='3s' AS $f$
DECLARE active boolean; updated integer; remaining boolean;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 -- Serialize with activation; missing controls or either enabled gate fail closed.
 SELECT maintenance_enabled OR deletion_enabled INTO active
  FROM swiftpress_file_retention.control WHERE singleton FOR UPDATE;
 IF active IS DISTINCT FROM false THEN
  RAISE EXCEPTION 'Deadline backfill requires disabled retention controls' USING ERRCODE='55000'; END IF;
 WITH candidate AS (
  SELECT f.id,o.completed_at FROM public.order_files f JOIN public.orders o ON o.submission_id=f.submission_id
   WHERE o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at)
    AND f.deleted_at IS NULL AND f.retention_delete_at IS DISTINCT FROM o.completed_at+interval '1 hour'
   ORDER BY f.id LIMIT 1 FOR UPDATE OF f
 )
 UPDATE public.order_files f SET retention_delete_at=c.completed_at+interval '1 hour'
  FROM candidate c WHERE f.id=c.id;
 GET DIAGNOSTICS updated=ROW_COUNT;
 SELECT EXISTS(SELECT 1 FROM public.order_files f JOIN public.orders o ON o.submission_id=f.submission_id
  WHERE o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at)
   AND f.deleted_at IS NULL AND f.retention_delete_at IS DISTINCT FROM o.completed_at+interval '1 hour') INTO remaining;
 RETURN jsonb_build_object('protocol',1,'updated',updated,'remaining',remaining);
END $f$;
REVOKE ALL ON FUNCTION public.backfill_completed_file_retention() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.backfill_completed_file_retention() TO service_role;
REVOKE EXECUTE ON FUNCTION public.guard_absolute_draft_deadline(),public.enforce_completed_file_deadline(),public.guard_retention_object_references() FROM postgres;
DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled) THEN
  RAISE EXCEPTION 'Retention controls must remain disabled' USING ERRCODE='55000'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM retention_function_metadata old JOIN pg_proc p ON p.oid=old.oid
  WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata) THEN
  RAISE EXCEPTION 'Protected function metadata changed' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
  WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole) EXCEPT SELECT * FROM retention_members)
 UNION ALL (SELECT * FROM retention_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole)))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Retention authority restoration failed' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
