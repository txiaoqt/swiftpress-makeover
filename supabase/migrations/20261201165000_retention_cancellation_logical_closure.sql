-- Logical cancellation only. No destructive authority or activation.
BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cancel_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE cancel_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE cancel_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE cancel_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
CREATE TEMP TABLE cancel_relations ON COMMIT DROP AS SELECT oid,relacl,relowner,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relkind IN ('r','p');
CREATE TEMP TABLE cancel_columns ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attnum>0;
CREATE TEMP TABLE cancel_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $g$ BEGIN IF current_user<>'postgres' OR current_setting('row_security')<>'on' OR md5((SELECT jsonb_build_object('functions',(SELECT jsonb_agg(jsonb_build_object('signature',oid::regprocedure::text,'definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text) ORDER BY oid::regprocedure::text) FROM pg_proc WHERE oid IN ('public.cancel_registered_customer_drafts_for_logout(integer)'::regprocedure,'public.cancel_registered_draft_for_exit(uuid)'::regprocedure,'public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid)'::regprocedure,'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure,'public.finalize_registered_customer_draft_file_removal(uuid,uuid,uuid)'::regprocedure,'public.guard_absolute_draft_deadline()'::regprocedure,'public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)'::regprocedure,'public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid)'::regprocedure,'public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure,'public.cp03a_guard_abandoned_submission()'::regprocedure,'swiftpress_abandoned_drafts.abandon(uuid,text)'::regprocedure,'public.current_profile_id()'::regprocedure,'public.current_user_role()'::regprocedure)),'policies',(SELECT jsonb_agg(jsonb_build_object('table',polrelid::regclass::text,'name',polname,'command',polcmd,'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END) FROM unnest(polroles)r),'permissive',polpermissive,'using',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polrelid::regclass::text,polname) FROM pg_policy WHERE polrelid IN ('public.order_submissions'::regclass,'public.order_files'::regclass,'swiftpress_abandoned_drafts.sessions'::regclass)),'relations',(SELECT jsonb_agg(jsonb_build_object('name',oid::regclass::text,'owner',pg_get_userbyid(relowner),'rls',relrowsecurity,'force',relforcerowsecurity,'acl',(SELECT coalesce(jsonb_agg(jsonb_build_object('grantor',CASE WHEN acl.grantor=0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantor) END,'grantee',CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantee) END,'privilege',acl.privilege_type,'grantable',acl.is_grantable) ORDER BY CASE WHEN acl.grantor=0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantor) END,CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantee) END,acl.privilege_type,acl.is_grantable),'[]'::jsonb) FROM aclexplode(coalesce(relacl,acldefault('r'::"char",relowner))) acl)) ORDER BY oid::regclass::text) FROM pg_class WHERE oid IN ('public.order_submissions'::regclass,'public.order_files'::regclass,'swiftpress_abandoned_drafts.sessions'::regclass)),'columns',(SELECT jsonb_agg(jsonb_build_object('table',attrelid::regclass::text,'column',attname,'acl',attacl::text) ORDER BY attrelid::regclass::text,attnum) FROM pg_attribute WHERE attnum>0 AND NOT attisdropped AND attrelid IN ('public.order_submissions'::regclass,'public.order_files'::regclass)),'triggers',(SELECT jsonb_agg(jsonb_build_object('definition',CASE WHEN t.tgisinternal AND c.contype='f' AND t.tgname ~ '^RI_ConstraintTrigger_[ac]_[0-9]+$' THEN replace(pg_get_triggerdef(t.oid),quote_ident(t.tgname),quote_ident(regexp_replace(t.tgname,'_[0-9]+$',''))) ELSE pg_get_triggerdef(t.oid) END,'enabled',t.tgenabled,'fk_constraint',CASE WHEN c.contype='f' THEN jsonb_build_object('name',c.conname,'definition',pg_get_constraintdef(c.oid),'table',c.conrelid::regclass::text,'referenced',c.confrelid::regclass::text) ELSE NULL END) ORDER BY t.tgrelid::regclass::text,c.conname,CASE WHEN t.tgisinternal AND c.contype='f' AND t.tgname ~ '^RI_ConstraintTrigger_[ac]_[0-9]+$' THEN replace(pg_get_triggerdef(t.oid),quote_ident(t.tgname),quote_ident(regexp_replace(t.tgname,'_[0-9]+$',''))) ELSE pg_get_triggerdef(t.oid) END,t.tgenabled) FROM pg_trigger t LEFT JOIN pg_constraint c ON c.oid=t.tgconstraint WHERE t.tgrelid IN ('public.order_submissions'::regclass,'public.order_files'::regclass)),'owners',(SELECT jsonb_agg(to_jsonb(r)-'oid' ORDER BY rolname) FROM pg_roles r WHERE rolname IN ('swiftpress_function_owner','swiftpress_registered_order_owner','swiftpress_file_analysis_owner'))))::text)<>'dba506e57a9cdc61b9648f9a027930a4'
 OR to_regprocedure('public.finalize_registered_customer_cancellation_retention(uuid)') IS NOT NULL
 OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled)
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_registered_order_owner','swiftpress_file_analysis_owner') AND (rolcanlogin OR rolbypassrls OR rolsuper))
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['swiftpress_function_owner','swiftpress_registered_order_owner','swiftpress_file_analysis_owner'])r WHERE has_schema_privilege(r,'public','CREATE'))
 THEN RAISE EXCEPTION 'Cancellation predecessor requires Architecture review' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_file_analysis_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.cancel_registered_draft_for_exit(p_submission_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer();
BEGIN
 IF p_submission_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Submission required'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer
  AND order_type='registered' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Draft unavailable'; END IF;
 IF EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
 OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id)
 OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=p_submission_id AND order_id IS NOT NULL)
 OR EXISTS(SELECT 1 FROM public.order_submissions WHERE id=p_submission_id AND (configuration_locked_at IS NOT NULL OR status NOT IN ('draft','expired')))
 THEN RETURN 'protected'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
  AND abandoned_at IS NOT NULL) THEN RETURN 'already_canceled'; END IF;
 IF swiftpress_abandoned_drafts.abandon(p_submission_id,'leave') THEN RETURN 'accepted'; END IF;
 RETURN 'protected';
END $function$;

CREATE OR REPLACE FUNCTION public.guard_absolute_draft_deadline()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 IF TG_TABLE_NAME='order_files' AND TG_OP='UPDATE' THEN
 IF NEW.deletion_reason='active_order_canceled' THEN
 -- Logical cancellation closure only. Keep all paths, identities, deadlines,
 -- validation/analysis/writer evidence and signed-capability history intact.
 IF TG_TABLE_NAME='order_files' AND TG_OP='UPDATE' AND s.status='expired' AND oid IS NULL
  AND current_setting('role',true)='service_role'
  AND coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb->>'role'='service_role'
  AND EXISTS(SELECT 1 FROM public.order_submissions x WHERE x.id=sid AND x.order_type='registered' AND x.guest_session_id IS NULL AND x.origin IS DISTINCT FROM 'staff_initiated' AND x.configuration_locked_at IS NULL)
  AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=sid AND abandoned_at IS NOT NULL)
  AND NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id=sid)
  AND OLD.order_id IS NULL AND NEW.order_id IS NULL
  AND NEW.deleted_at IS NOT NULL AND isfinite(NEW.deleted_at) AND NEW.deleted_at<=clock_timestamp()
  AND (OLD.deleted_at IS NULL OR (NEW.deleted_at=OLD.deleted_at AND OLD.deletion_reason='active_order_canceled'))
  AND NEW.deletion_reason='active_order_canceled'
  AND to_jsonb(NEW)-ARRAY['deleted_at','deletion_reason','updated_at']=to_jsonb(OLD)-ARRAY['deleted_at','deletion_reason','updated_at']
 THEN RETURN NEW; END IF;

 RAISE EXCEPTION 'Logical cancellation closure is protected' USING ERRCODE='55000';
 END IF;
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
END $function$;

CREATE OR REPLACE FUNCTION public.cp03a_guard_abandoned_submission()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
  IF TG_TABLE_NAME='order_files' AND TG_OP='UPDATE' THEN
   IF NEW.deletion_reason='active_order_canceled'
    AND current_setting('role',true)='service_role'
    AND coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb->>'role'='service_role'
    AND EXISTS(SELECT 1 FROM public.order_submissions WHERE id=v_id AND order_type='registered' AND guest_session_id IS NULL AND origin IS DISTINCT FROM 'staff_initiated' AND status='expired' AND configuration_locked_at IS NULL)
    AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=v_id AND abandoned_at IS NOT NULL)
    AND NOT EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_id)
    AND NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_id)
    AND OLD.order_id IS NULL AND NEW.order_id IS NULL AND OLD.deleted_at IS NULL
    AND NEW.deleted_at IS NOT NULL AND isfinite(NEW.deleted_at) AND NEW.deleted_at<=clock_timestamp()
    AND to_jsonb(NEW)-ARRAY['deleted_at','deletion_reason','updated_at']=to_jsonb(OLD)-ARRAY['deleted_at','deletion_reason','updated_at']
   THEN RETURN NEW; END IF;
  END IF;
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
END $function$
;
RESET ROLE;

SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.request_registered_customer_active_order_cancellation(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE result text;
BEGIN
 -- Authority is reduced to the caller; the existing authenticated exit RPC owns
 -- authorization, parent serialization, actual-order/payment exclusion and audit.
 result:=public.cancel_registered_draft_for_exit(p_submission_id);
 RETURN jsonb_build_object('status',result,'submission_id',p_submission_id);
END $f$;
RESET ROLE;

SET LOCAL ROLE swiftpress_file_analysis_owner;
CREATE OR REPLACE FUNCTION public.finalize_registered_customer_active_order_cancellation(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF current_setting('role',true)<>'service_role' OR coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb->>'role' IS DISTINCT FROM 'service_role' THEN
 RAISE EXCEPTION 'Cleanup service required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.order_submissions s WHERE s.id=p_submission_id AND s.order_type='registered' AND s.guest_session_id IS NULL
 AND s.status='expired' AND s.configuration_locked_at IS NULL
 AND NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL)
 FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'logical_closed',false,'cleanup_pending',true,'physical_deleted',false,'cleanup_ready',false,'objects','[]'::jsonb); END IF;
 -- Durable cancellation provenance is checked by the unchanged owner envelope
 -- inside the guarded retention trigger before each metadata update.
 UPDATE public.order_files SET deleted_at=coalesce(deleted_at,clock_timestamp()),deletion_reason='active_order_canceled'
 WHERE submission_id=p_submission_id AND order_id IS NULL AND deleted_at IS NULL;
 -- No analysis/page deletion, no writer closure, no path or deadline clearing.
 -- Empty legacy deletion output prevents even old clients from dispatching remove.
 RETURN jsonb_build_object('protocol',1,'logical_closed',true,'cleanup_pending',true,'physical_deleted',false,'cleanup_ready',false,'objects','[]'::jsonb);
END $f$;
CREATE FUNCTION public.finalize_registered_customer_cancellation_retention(p_submission_id uuid) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$ SELECT public.finalize_registered_customer_active_order_cancellation(p_submission_id) $f$;
REVOKE ALL ON FUNCTION public.finalize_registered_customer_cancellation_retention(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.finalize_registered_customer_cancellation_retention(uuid) TO service_role;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_file_analysis_owner;
REVOKE swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM cancel_members) UNION ALL (SELECT * FROM cancel_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM cancel_policies b FULL JOIN pg_policy p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS(SELECT 1 FROM cancel_triggers b FULL JOIN pg_trigger t USING(oid) WHERE to_jsonb(t) IS DISTINCT FROM b.metadata)
 OR EXISTS(SELECT 1 FROM cancel_relations b JOIN pg_class c USING(oid) WHERE (b.relacl,b.relowner,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM (c.relacl,c.relowner,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM cancel_columns b JOIN pg_attribute a ON a.attrelid=b.attrelid AND a.attnum=b.attnum WHERE a.attacl IS DISTINCT FROM b.attacl)
 OR (SELECT nspacl FROM pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM cancel_schema)
 OR EXISTS(SELECT 1 FROM cancel_functions b JOIN pg_proc p USING(oid) WHERE CASE
 WHEN p.oid='public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure THEN to_jsonb(p)-ARRAY['prosrc','prosecdef'] IS DISTINCT FROM b.metadata-ARRAY['prosrc','prosecdef']
 WHEN p.oid IN ('public.cancel_registered_draft_for_exit(uuid)'::regprocedure,'public.guard_absolute_draft_deadline()'::regprocedure,'public.cp03a_guard_abandoned_submission()'::regprocedure,'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure) THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata-'prosrc'
 ELSE to_jsonb(p) IS DISTINCT FROM b.metadata END)
 THEN RAISE EXCEPTION 'Cancellation changed protected metadata' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;


