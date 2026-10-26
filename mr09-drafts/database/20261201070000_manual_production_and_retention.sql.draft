-- PROVISIONAL / UNAPPLIED. Session-free production identity and eligibility
-- only. No cleanup worker, enqueue, Storage delete or activation is introduced.
BEGIN;
SET LOCAL lock_timeout='3s';SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_release_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_release_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE mr09_release_metadata(oid oid,proowner oid,proacl aclitem[],proconfig text[],prosecdef boolean,provolatile "char") ON COMMIT DROP;
DO $g$ BEGIN IF current_user<>'postgres' OR to_regprocedure('public.confirm_manual_counter_order(uuid,uuid,public.payment_method,boolean,text)') IS NULL
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_registered_order_owner','swiftpress_secure_file_authorization_owner') AND has_schema_privilege(oid,'public','CREATE'))
 OR EXISTS(SELECT 1 FROM mr09_release_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole) AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Manual production predecessor/authority differs' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner;
GRANT SELECT(origin,branch_id,service_code,order_type,customer_id,guest_session_id,status,completed_at,closed_at)
 ON public.orders TO swiftpress_function_owner;
GRANT SELECT(origin) ON public.orders,public.order_submissions TO swiftpress_secure_file_authorization_owner;
GRANT UPDATE(retention_delete_at) ON public.order_files TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request() TO swiftpress_secure_file_authorization_owner;
RESET ROLE;
CREATE POLICY mr09_completion_deadline_update ON public.order_files FOR UPDATE TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_files.order_id AND o.origin='staff_initiated'
   AND o.status='completed' AND o.closed_at IS NULL
   AND (public.is_branch_admin_for(o.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())))
 WITH CHECK(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_files.order_id AND o.origin='staff_initiated'
  AND o.status='completed' AND o.closed_at IS NULL
  AND (public.is_branch_admin_for(o.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())));
SET LOCAL ROLE swiftpress_function_owner;
-- The legacy three document release functions subsequently write 30 days;
-- Photo does not write a deadline. Normalize only completed Manual rows at
-- both boundaries without replacing any release/stock/receipt procedure.
CREATE FUNCTION public.swiftpress_mr09_completed_file_deadline() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE d timestamptz;
BEGIN
 SELECT o.completed_at+interval '1 hour' INTO d FROM public.orders o
 WHERE o.id=NEW.order_id AND o.origin='staff_initiated' AND o.order_type='walk_in'
  AND o.customer_id IS NULL AND o.guest_session_id IS NULL AND o.status='completed'
  AND o.completed_at IS NOT NULL AND o.closed_at IS NULL
  AND o.service_code IN ('bw_print','colored_print','book_binding','photo_print');
 IF d IS NOT NULL THEN NEW.retention_delete_at:=d; END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.swiftpress_mr09_set_completed_file_deadlines() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.origin='staff_initiated' AND NEW.order_type='walk_in' AND NEW.customer_id IS NULL AND NEW.guest_session_id IS NULL
  AND NEW.status='completed' AND OLD.status IS DISTINCT FROM NEW.status AND NEW.completed_at IS NOT NULL
  AND NEW.closed_at IS NULL AND NEW.service_code IN ('bw_print','colored_print','book_binding','photo_print') THEN
  UPDATE public.order_files SET retention_delete_at=NEW.completed_at+interval '1 hour'
  WHERE order_id=NEW.id AND deleted_at IS NULL;
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr09_completed_file_deadline(),public.swiftpress_mr09_set_completed_file_deadlines() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr09_completed_file_deadline(),public.swiftpress_mr09_set_completed_file_deadlines() TO postgres;
RESET ROLE;
CREATE TRIGGER mr09_completed_file_deadline BEFORE UPDATE OF retention_delete_at,order_id ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr09_completed_file_deadline();
CREATE TRIGGER mr09_completed_file_deadlines AFTER UPDATE OF status ON public.orders
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr09_set_completed_file_deadlines();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr09_completed_file_deadline(),public.swiftpress_mr09_set_completed_file_deadlines() FROM postgres;
CREATE FUNCTION public.swiftpress_manual_order_identity(p_order_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.orders o JOIN public.order_submissions s ON s.id=o.submission_id
  WHERE o.id=p_order_id AND o.origin='staff_initiated' AND s.origin='staff_initiated'
   AND o.order_type='walk_in' AND s.order_type='walk_in' AND o.customer_id IS NULL AND s.customer_id IS NULL
   AND o.guest_session_id IS NULL AND s.guest_session_id IS NULL AND o.branch_id=s.branch_id AND o.service_code=s.service_code
   AND (public.swiftpress_is_service_role_request() OR public.is_branch_admin_for(o.branch_id) IS TRUE))
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_manual_order_identity(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_order_identity(uuid) TO swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner;
CREATE FUNCTION swiftpress_manual.file_identity_clear(p_submission_id uuid,p_file_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  JOIN swiftpress_abandoned_drafts.writes w ON w.logical_file_id=f.id AND w.submission_id=s.id
  JOIN swiftpress_manual.intakes i ON i.attempt_id=w.attempt_id AND i.submission_id=s.id
  JOIN storage.objects o ON o.id=w.storage_object_id AND o.bucket_id=w.bucket AND o.name=w.object_path
  WHERE s.id=p_submission_id AND f.id=p_file_id AND s.origin='staff_initiated' AND s.order_type='walk_in'
   AND s.customer_id IS NULL AND s.guest_session_id IS NULL AND f.deleted_at IS NULL
   AND w.managed AND w.writer='manual_managed' AND w.writer_phase='storage_accepted'
   AND w.logical_file_sequence=f.file_sequence AND w.bucket='order-files'
   AND w.bucket=f.original_bucket AND w.object_path=f.original_object_path
   AND w.object_path=format('manual/%s/%s/%s/%s',s.branch_id,s.id,f.file_sequence,w.attempt_id)
   AND w.storage_version IS NOT NULL AND o.version::text=w.storage_version AND o.metadata IS NOT NULL
   AND o.metadata->>'size'=w.declared_size_bytes::text
   AND lower(btrim(o.metadata->>'mimetype'))=w.declared_mime_type
   AND swiftpress_abandoned_drafts.managed_model_current(w.attempt_id) IS TRUE
   AND (f.preview_object_path IS NULL OR EXISTS(
    SELECT 1 FROM swiftpress_abandoned_drafts.writes v JOIN storage.objects p
     ON p.id=v.storage_object_id AND p.bucket_id=v.bucket AND p.name=v.object_path
    WHERE v.submission_id=s.id AND v.logical_file_id=f.id AND v.managed AND v.writer='validator'
     AND v.writer_phase='storage_accepted' AND v.bucket=f.preview_bucket AND v.object_path=f.preview_object_path
     AND v.storage_version IS NOT NULL AND p.version::text=v.storage_version
     AND swiftpress_abandoned_drafts.managed_model_current(v.attempt_id) IS TRUE)))
$f$;
REVOKE ALL ON FUNCTION swiftpress_manual.file_identity_clear(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.get_completed_manual_file_eligibility(p_order_id uuid,p_file_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o record;f record;n timestamptz:=clock_timestamp();clear boolean;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT id,submission_id,branch_id,service_code,status,completed_at INTO o FROM public.orders
 WHERE id=p_order_id AND origin='staff_initiated' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NULL
  AND status='completed' AND completed_at IS NOT NULL AND closed_at IS NULL
  AND service_code IN ('bw_print','colored_print','book_binding','photo_print');
 IF NOT FOUND OR public.swiftpress_manual_order_identity(p_order_id) IS NOT TRUE THEN RETURN NULL; END IF;
 SELECT id,submission_id,order_id,original_bucket,original_object_path,preview_bucket,preview_object_path INTO f FROM public.order_files
 WHERE id=p_file_id AND order_id=o.id AND submission_id=o.submission_id AND deleted_at IS NULL;
 IF NOT FOUND OR swiftpress_manual.file_identity_clear(o.submission_id,p_file_id) IS NOT TRUE THEN RETURN NULL; END IF;
 clear:=NOT public.has_unresolved_draft_writes(o.submission_id,f.id) AND NOT EXISTS(
  SELECT 1 FROM public.file_analyses WHERE file_id=f.id AND status IN ('queued','processing'))
  AND NOT EXISTS(SELECT 1 FROM public.order_files x WHERE x.id<>f.id AND x.deleted_at IS NULL AND
   ((x.original_bucket=f.original_bucket AND x.original_object_path=f.original_object_path) OR
    (x.preview_bucket=f.original_bucket AND x.preview_object_path=f.original_object_path) OR
    (f.preview_object_path IS NOT NULL AND
     ((x.original_bucket=f.preview_bucket AND x.original_object_path=f.preview_object_path) OR
      (x.preview_bucket=f.preview_bucket AND x.preview_object_path=f.preview_object_path)))));
 RETURN jsonb_build_object('protocol',1,'order_id',o.id,'file_id',f.id,'submission_id',o.submission_id,'branch_id',o.branch_id,
  'order_origin','staff_initiated','customer_id',NULL,'guest_session_id',NULL,'service_code',o.service_code,
  'order_status',o.status,'completed_at',o.completed_at,'eligible_at',o.completed_at+interval '1 hour',
  'database_now',n,'retention_due',n>=o.completed_at+interval '1 hour','writes_clear',clear,'physical_deletion_authorized',false);
END $f$;
CREATE FUNCTION public.get_abandoned_manual_file_eligibility(p_submission_id uuid,p_file_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE t swiftpress_manual.terminals%ROWTYPE;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO t FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id)
  OR NOT EXISTS(SELECT 1 FROM public.order_submissions WHERE id=p_submission_id AND origin='staff_initiated' AND status='expired')
  OR NOT EXISTS(SELECT 1 FROM public.order_files WHERE id=p_file_id AND submission_id=p_submission_id AND order_id IS NULL AND deleted_at IS NULL)
  OR swiftpress_manual.file_identity_clear(p_submission_id,p_file_id) IS NOT TRUE THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('protocol',1,'submission_id',p_submission_id,'file_id',p_file_id,'eligible_at',t.closed_at,
  'writes_clear',NOT public.has_unresolved_draft_writes(p_submission_id,p_file_id) AND NOT EXISTS(
   SELECT 1 FROM public.file_analyses WHERE file_id=p_file_id AND status IN ('queued','processing')),'physical_deletion_authorized',false);
END $f$;
CREATE FUNCTION public.get_abandoned_manual_orphan_eligibility(p_attempt_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record;t swiftpress_manual.terminals%ROWTYPE;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT a.* INTO w FROM swiftpress_abandoned_drafts.writes a
 JOIN swiftpress_manual.intakes i ON i.attempt_id=a.attempt_id AND i.submission_id=a.submission_id
 WHERE a.attempt_id=p_attempt_id AND a.managed AND a.writer='manual_managed'
  AND a.state='resolved' AND a.writer_phase='storage_accepted' AND a.admission_closed_at IS NOT NULL
  AND a.finality_verified_at>=a.admission_closed_at AND a.writer_closed_at IS NOT NULL
  AND a.capability_resolved_at IS NOT NULL AND a.finality_reference IS NOT NULL;
 IF NOT FOUND OR swiftpress_abandoned_drafts.managed_model_current(p_attempt_id) IS NOT TRUE THEN RETURN NULL; END IF;
 SELECT * INTO t FROM swiftpress_manual.terminals WHERE submission_id=w.submission_id;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=t.submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=t.submission_id)
  OR NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=t.submission_id AND s.branch_id=t.branch_id
   AND s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NULL AND s.status='expired')
  OR w.bucket<>'order-files' OR w.object_path IS DISTINCT FROM
   format('manual/%s/%s/%s/%s',t.branch_id,t.submission_id,w.logical_file_sequence,w.attempt_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE
   (original_bucket=w.bucket AND original_object_path=w.object_path) OR
   (preview_bucket=w.bucket AND preview_object_path=w.object_path)) THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('protocol',1,'attempt_id',w.attempt_id,'submission_id',t.submission_id,
  'branch_id',t.branch_id,'eligible_at',t.closed_at,'physical_deletion_authorized',false);
END $f$;
REVOKE ALL ON FUNCTION public.get_completed_manual_file_eligibility(uuid,uuid),public.get_abandoned_manual_file_eligibility(uuid,uuid),public.get_abandoned_manual_orphan_eligibility(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_completed_manual_file_eligibility(uuid,uuid),public.get_abandoned_manual_file_eligibility(uuid,uuid),public.get_abandoned_manual_orphan_eligibility(uuid) TO service_role;
RESET ROLE;
CREATE POLICY mr09_secure_order_read ON public.orders FOR SELECT TO swiftpress_secure_file_authorization_owner
 USING(public.swiftpress_manual_order_identity(id));
CREATE POLICY mr09_secure_submission_read ON public.order_submissions FOR SELECT TO swiftpress_secure_file_authorization_owner
 USING(origin='staff_initiated' AND (public.swiftpress_is_service_role_request() OR public.is_branch_admin_for(branch_id) IS TRUE));
CREATE POLICY mr09_secure_file_read ON public.order_files FOR SELECT TO swiftpress_secure_file_authorization_owner
 USING(order_id IS NOT NULL AND public.swiftpress_manual_order_identity(order_id));
-- SOURCE-GUARDED PRODUCTION PATCHES
-- GENERATED RELEASE REGISTRY

-- supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_canonical_artifact_for_secure_viewer';
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_canonical_artifact_for_secure_viewer' AND proowner='swiftpress_registered_order_owner'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM '82d1c03a61dd7c15b4308433765695f7' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: get_canonical_artifact_for_secure_viewer' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(order_record.id))$newpart$);
 b:=replace(b,$oldpart$order_record.guest_session_id
                  = submission_record.guest_session_id$oldpart$,$newpart$(order_record.guest_session_id
                  = submission_record.guest_session_id OR (public.swiftpress_manual_order_identity(order_record.id) AND order_record.guest_session_id IS NULL AND submission_record.guest_session_id IS NULL))$newpart$);
 b:=replace(b,$oldpart$'walk-in/%s/%s/%s',
              submission_record.guest_session_id$oldpart$,$newpart$CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN 'manual/%s/%s/%s' ELSE 'walk-in/%s/%s/%s' END,
CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN submission_record.branch_id ELSE submission_record.guest_session_id END$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_original_for_secure_download';
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_original_for_secure_download' AND proowner='swiftpress_registered_order_owner'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM '6b39f740a790177ba0370d89ff19f813' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: get_photo_original_for_secure_download' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(order_record.id))$newpart$);
 b:=replace(b,$oldpart$order_record.guest_session_id
              = submission_record.guest_session_id$oldpart$,$newpart$(order_record.guest_session_id
              = submission_record.guest_session_id OR (public.swiftpress_manual_order_identity(order_record.id) AND order_record.guest_session_id IS NULL AND submission_record.guest_session_id IS NULL))$newpart$);
 b:=replace(b,$oldpart$'walk-in/%s/%s/%s',
          submission_record.guest_session_id$oldpart$,$newpart$CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN 'manual/%s/%s/%s' ELSE 'walk-in/%s/%s/%s' END,
CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN submission_record.branch_id ELSE submission_record.guest_session_id END$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='can_access_photo_original';
SET LOCAL ROLE swiftpress_secure_file_authorization_owner;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='can_access_photo_original' AND proowner='swiftpress_secure_file_authorization_owner'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM '088b6ca57aaed0200d7e4da2f39630a1' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: can_access_photo_original' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(order_record.id))$newpart$);
 b:=replace(b,$oldpart$order_record.guest_session_id
                = submission_record.guest_session_id$oldpart$,$newpart$(order_record.guest_session_id
                = submission_record.guest_session_id OR (public.swiftpress_manual_order_identity(order_record.id) AND order_record.guest_session_id IS NULL AND submission_record.guest_session_id IS NULL))$newpart$);
 b:=replace(b,$oldpart$'walk-in/%s/%s/%s',
            submission_record.guest_session_id$oldpart$,$newpart$CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN 'manual/%s/%s/%s' ELSE 'walk-in/%s/%s/%s' END,
CASE WHEN public.swiftpress_manual_order_identity(order_record.id) THEN submission_record.branch_id ELSE submission_record.guest_session_id END$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20261012122000_mr08_payment_and_claim_contracts.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='regenerate_branch_admin_walk_in_claim_credential';
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='regenerate_branch_admin_walk_in_claim_credential' AND proowner='swiftpress_registered_order_owner'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM 'c1b39260e53f1a5a20c74a0bb6548b1c' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: regenerate_branch_admin_walk_in_claim_credential' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$v_order.guest_session_id IS NULL$oldpart$,$newpart$(v_order.guest_session_id IS NULL AND NOT public.swiftpress_manual_order_identity(v_order.id))$newpart$);
 b:=replace(b,$oldpart$'recovery_reason', 'guest_access_unavailable'$oldpart$,$newpart$'recovery_reason', CASE WHEN public.swiftpress_manual_order_identity(v_order.id) THEN 'manual_staff_recovery' ELSE 'guest_access_unavailable' END$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20260930100000_guest_canonical_order_recovery.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_branch_admin_walk_in_claim_recovery_state';
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_branch_admin_walk_in_claim_recovery_state' AND proowner='swiftpress_registered_order_owner'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM 'd8681e37d800c3f9f83e1c9a70c3f160' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: get_branch_admin_walk_in_claim_recovery_state' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$o.guest_session_id IS NOT NULL$oldpart$,$newpart$(o.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(o.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20260915004000_branch_admin_standard_operations_walkin_ready_compatibility.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='suppress_registered_notification_for_walk_in_ready';
SET LOCAL ROLE postgres;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='suppress_registered_notification_for_walk_in_ready' AND proowner='postgres'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM '6766ba478bb44722f2bb4e29fef11c4d' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: suppress_registered_notification_for_walk_in_ready' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$order_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(order_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(order_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

-- supabase/migrations/20260915005000_branch_admin_claim_release_records.sql
INSERT INTO mr09_release_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='suppress_registered_notification_for_walk_in_completed';
SET LOCAL ROLE postgres;
DO $patch$ DECLARE i oid;a text;b text;BEGIN
 SELECT oid,prosrc INTO STRICT i,a FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='suppress_registered_notification_for_walk_in_completed' AND proowner='postgres'::regrole;
 IF md5(replace(a,E'\r\n',E'\n')) IS DISTINCT FROM '85ef245bb9059501c14b43f2a1474bc3' THEN RAISE EXCEPTION 'Pinned Manual production predecessor differs: suppress_registered_notification_for_walk_in_completed' USING ERRCODE='55000'; END IF;
 b:=replace(a,E'\r\n',E'\n');
 b:=replace(b,$oldpart$order_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(order_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_order_identity(order_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(i),a,b);END $patch$;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner;
REVOKE swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner FROM postgres GRANTED BY postgres;
DO $v$ BEGIN IF EXISTS((SELECT * FROM mr09_release_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members) UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_release_members)) OR EXISTS(SELECT nspacl FROM mr09_release_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') OR EXISTS(SELECT 1 FROM mr09_release_metadata old JOIN pg_proc p USING(oid) WHERE (old.proowner,old.proacl,old.proconfig,old.prosecdef,old.provolatile) IS DISTINCT FROM (p.proowner,p.proacl,p.proconfig,p.prosecdef,p.provolatile)) THEN RAISE EXCEPTION 'Manual production authority metadata changed' USING ERRCODE='55000'; END IF;END $v$;
NOTIFY pgrst,'reload schema';COMMIT;
