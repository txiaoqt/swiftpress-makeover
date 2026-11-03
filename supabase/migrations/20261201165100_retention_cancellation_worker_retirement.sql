-- Canonical worker retirement clears lease fields via the existing 20260829
-- BEFORE trigger. Permit only this canceled logical outcome; no writer finality.
BEGIN;SET LOCAL search_path=pg_catalog;SET LOCAL lock_timeout='3s';SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE retire_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE retire_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE retire_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE retire_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
DO $g$ BEGIN IF current_user<>'postgres' OR md5((SELECT jsonb_build_object('guard',(SELECT jsonb_build_object('definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text,'config',proconfig,'security_definer',prosecdef) FROM pg_proc WHERE oid='public.cp03a_guard_abandoned_submission()'::regprocedure),'dependencies',(SELECT jsonb_agg(jsonb_build_object('name',oid::regprocedure::text,'definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text) ORDER BY oid::regprocedure::text) FROM pg_proc WHERE oid IN ('public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure,'public.guard_absolute_draft_deadline()'::regprocedure) OR oid IN(SELECT tgfoid FROM pg_trigger WHERE tgrelid='public.file_analyses'::regclass)),'triggers',(SELECT jsonb_agg(jsonb_build_object('definition',CASE WHEN t.tgisinternal AND c.contype='f' AND t.tgname ~ '^RI_ConstraintTrigger_[ac]_[0-9]+$' THEN replace(pg_get_triggerdef(t.oid),quote_ident(t.tgname),quote_ident(regexp_replace(t.tgname,'_[0-9]+$',''))) ELSE pg_get_triggerdef(t.oid) END,'enabled',t.tgenabled,'fk_constraint',CASE WHEN c.contype='f' THEN jsonb_build_object('name',c.conname,'definition',pg_get_constraintdef(c.oid),'table',c.conrelid::regclass::text,'referenced',c.confrelid::regclass::text) ELSE NULL END) ORDER BY CASE WHEN t.tgisinternal AND c.contype='f' AND t.tgname ~ '^RI_ConstraintTrigger_[ac]_[0-9]+$' THEN replace(pg_get_triggerdef(t.oid),quote_ident(t.tgname),quote_ident(regexp_replace(t.tgname,'_[0-9]+$',''))) ELSE pg_get_triggerdef(t.oid) END,t.tgenabled,c.conname) FROM pg_trigger t LEFT JOIN pg_constraint c ON c.oid=t.tgconstraint WHERE t.tgrelid='public.file_analyses'::regclass),'role',(SELECT to_jsonb(r)-'oid' FROM pg_roles r WHERE rolname='swiftpress_function_owner'),'table',(SELECT jsonb_build_object('rls',relrowsecurity,'force',relforcerowsecurity,'owner',pg_get_userbyid(relowner),'acl',relacl::text) FROM pg_class WHERE oid='public.file_analyses'::regclass)))::text) NOT IN ('abb69652ae16bff0e22b46f724c8162c','fd511e07443dd0bf5d283cb2be80719b')
 OR to_regprocedure('public.finalize_registered_customer_cancellation_retention(uuid)') IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled)
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Cancellation retirement predecessor requires review' USING ERRCODE='55000';END IF;END $g$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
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
    AND ((to_jsonb(NEW)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at']
     =to_jsonb(OLD)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at'])
     OR (current_setting('role',true)='service_role'
      AND coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb->>'role'='service_role'
      AND NEW.worker_id IS NULL AND NEW.lease_expires_at IS NULL AND isfinite(NEW.completed_at)
      AND to_jsonb(NEW)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at']
       =to_jsonb(OLD)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at']))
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
END $function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $p$ BEGIN IF EXISTS(SELECT 1 FROM retire_functions b JOIN pg_proc p USING(oid) WHERE CASE WHEN p.oid='public.cp03a_guard_abandoned_submission()'::regprocedure THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM b.metadata END)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM retire_members) UNION ALL (SELECT * FROM retire_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM retire_policies b FULL JOIN pg_policy p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS(SELECT 1 FROM retire_triggers b FULL JOIN pg_trigger t USING(oid) WHERE to_jsonb(t) IS DISTINCT FROM b.metadata)
 THEN RAISE EXCEPTION 'Cancellation retirement changed metadata' USING ERRCODE='55000';END IF;END $p$;
COMMIT;