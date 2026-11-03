-- Quarantine legacy physical removal contracts. No destructive authority.
BEGIN;SET LOCAL search_path=pg_catalog;SET LOCAL lock_timeout='3s';SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE quarantine_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE quarantine_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE quarantine_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE quarantine_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
CREATE TEMP TABLE quarantine_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $g$ BEGIN IF current_user<>'postgres' OR md5((SELECT jsonb_build_object('base',(SELECT jsonb_build_object('functions',(SELECT jsonb_agg(jsonb_build_object('name',oid::regprocedure::text,'definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text) ORDER BY oid::regprocedure::text) FROM pg_proc WHERE oid IN ('public.claim_guest_abandoned_file_cleanup(integer)'::regprocedure,'public.claim_guest_customer_removed_file_cleanup(integer)'::regprocedure,'public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)'::regprocedure,'public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure)),'owners',(SELECT jsonb_agg(to_jsonb(r)-'oid' ORDER BY rolname) FROM pg_roles r WHERE rolname IN ('swiftpress_function_owner','swiftpress_file_removal_owner')))),'tables',(SELECT jsonb_agg(jsonb_build_object('table',oid::regclass::text,'owner',pg_get_userbyid(relowner),'acl',relacl::text,'rls',relrowsecurity,'force',relforcerowsecurity) ORDER BY oid::regclass::text) FROM pg_class WHERE oid IN ('public.order_submissions'::regclass,'public.order_files'::regclass,'public.guest_sessions'::regclass)),'columns',(SELECT jsonb_agg(jsonb_build_object('table',attrelid::regclass::text,'column',attname,'acl',attacl::text) ORDER BY attrelid::regclass::text,attnum) FROM pg_attribute WHERE attnum>0 AND NOT attisdropped AND attrelid IN ('public.order_submissions'::regclass,'public.order_files'::regclass)),'policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY schemaname,tablename,policyname) FROM pg_policies p WHERE schemaname='public' AND tablename IN ('order_submissions','order_files','guest_sessions')),'helpers',(SELECT jsonb_agg(jsonb_build_object('name',oid::regprocedure::text,'definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text) ORDER BY oid::regprocedure::text) FROM pg_proc WHERE oid IN ('public.validate_guest_access_token(uuid,text)'::regprocedure,'public.swiftpress_is_service_role_request()'::regprocedure,'public.cp03a_file_path_matches(text,text)'::regprocedure,'public.has_unresolved_draft_writes(uuid,uuid)'::regprocedure))))::text)<>'eb851d1afada95ad0a463edcd2122de9'
 OR to_regprocedure('public.finalize_registered_customer_cancellation_retention(uuid)') IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled)
 OR has_schema_privilege('swiftpress_file_removal_owner','public','CREATE') OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Legacy removal predecessor requires review' USING ERRCODE='55000';END IF;END $g$;
GRANT swiftpress_function_owner,swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.claim_guest_abandoned_file_cleanup(p_limit integer DEFAULT 25)
 RETURNS TABLE(file_id uuid, cleanup_claim_id uuid, guest_session_id uuid, submission_id uuid, file_sequence integer, original_bucket text, original_object_path text, preview_bucket text, preview_object_path text, retention_delete_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup batch size is invalid'
      USING ERRCODE = '22023';
  END IF;

  -- Never issue legacy path-only dispatch authority, regardless of flags.
  RETURN;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.claim_guest_customer_removed_file_cleanup(p_limit integer DEFAULT 25)
 RETURNS TABLE(file_id uuid, cleanup_claim_id uuid, guest_session_id uuid, submission_id uuid, file_sequence integer, original_bucket text, original_object_path text, preview_bucket text, preview_object_path text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted Guest cleanup required' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>100 THEN
    RAISE EXCEPTION 'Invalid Guest cleanup batch size' USING ERRCODE='22023';
  END IF;
  -- Never issue legacy path-only dispatch authority, regardless of flags.
  RETURN;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.claim_guest_unregistered_staged_upload_cleanup(p_session_id uuid, p_access_token text, p_submission_id uuid, p_object_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb; s record; f record; o record; seq integer; parts text[];
  maximum_files integer; safe_size bigint:=1; file_id uuid;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted staged cleanup required' USING ERRCODE='42501';
  END IF;
  c:=public.validate_guest_access_token(p_session_id,p_access_token);
  parts:=pg_catalog.string_to_array(p_object_name,'/');
  IF p_submission_id IS NULL OR pg_catalog.cardinality(parts)<>4 OR
     parts[1]<>'walk-in' OR parts[2] IS DISTINCT FROM p_session_id::text OR
     parts[3] IS DISTINCT FROM p_submission_id::text OR
     parts[4]!~'^[1-9][0-9]{0,8}$' THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  seq:=parts[4]::integer;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:order-files:'||p_object_name,0));
  SELECT x.id,x.service_code INTO s FROM public.order_submissions x WHERE x.id=p_submission_id
    AND x.guest_session_id=p_session_id AND x.customer_id IS NULL AND
    x.branch_id=(c->>'branch_id')::uuid AND x.order_type='walk_in' AND
    x.status='draft' AND x.configuration_locked_at IS NULL AND
    x.expires_at>pg_catalog.clock_timestamp() FOR SHARE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','protected'); END IF;
  SELECT v.maximum_files INTO maximum_files FROM public.public_service_catalog v
    WHERE v.code=s.service_code;
  IF maximum_files IS NULL OR seq>maximum_files OR s.service_code='tarpaulin_printing' OR
     EXISTS (SELECT 1 FROM public.orders x WHERE x.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.payments x WHERE x.submission_id=s.id) THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  SELECT x.id,x.file_sequence,x.original_bucket,x.original_object_path,
    x.storage_scope,x.order_id,x.deleted_at,x.deletion_reason,x.validation_status,
    x.original_file_name,x.mime_type,x.extension,x.preview_bucket,x.preview_object_path
  INTO f FROM public.order_files x WHERE
    x.submission_id=s.id AND (x.file_sequence=seq OR
      (x.original_bucket='order-files' AND x.original_object_path=p_object_name))
    FOR UPDATE;
  IF FOUND THEN
    IF f.file_sequence IS DISTINCT FROM seq OR f.original_bucket IS DISTINCT FROM 'order-files'
      OR f.original_object_path IS DISTINCT FROM p_object_name OR
      f.storage_scope IS DISTINCT FROM 'walk_in_temporary' OR f.order_id IS NOT NULL THEN
      RETURN pg_catalog.jsonb_build_object('status','protected');
    END IF;
    IF f.deleted_at IS NOT NULL AND
       f.deletion_reason='customer_removed_before_proceed' AND
       f.validation_status='pending' AND
       f.original_file_name='Canceled staged upload' AND
       f.mime_type='application/octet-stream' AND f.extension='bin' AND
       f.preview_bucket IS NULL AND f.preview_object_path IS NULL THEN
      RETURN pg_catalog.jsonb_build_object('protocol',2,'status','logical_removed',
        'logical_removed',true,'file_id',f.id,'submission_id',s.id,
        'cleanup_pending',true,'physical_deleted',false);
    END IF;
    IF f.deleted_at IS NULL OR
       f.deletion_reason='customer_removed_before_proceed' THEN
      RETURN pg_catalog.jsonb_build_object('status','registered','file_id',f.id);
    END IF;
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  -- No qualified per-attempt provenance exists for this legacy unregistered
  -- path. Preserve unknown physical state; do not grant Storage schema access
  -- or manufacture an adopted file identity from catalog metadata.
  RETURN pg_catalog.jsonb_build_object('status','retryable','cleanup_pending',true,'physical_deleted',false);
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.customer_draft_file_removal_core(p_operation text, p_actor text, p_customer_id uuid, p_session_id uuid, p_access_token text, p_submission_id uuid, p_file_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s record; f record; c jsonb; expected_path text; preview_path text; expected_scope text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted file-removal boundary required' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL OR p_file_id IS NULL OR
    p_operation NOT IN ('prepare','finalize') OR p_actor NOT IN ('registered','guest') THEN
    RAISE EXCEPTION 'Invalid file-removal request' USING ERRCODE='22023';
  END IF;
  IF p_actor='guest' THEN
    c:=public.validate_guest_access_token(p_session_id,p_access_token);
  ELSIF p_customer_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:file-analysis:file:'||p_file_id::text,0));
  SELECT x.id,x.service_code,x.photo_option_id,x.calculation_snapshot
  INTO s FROM public.order_submissions x
  WHERE x.id=p_submission_id AND x.status='draft' AND
    x.configuration_locked_at IS NULL AND
    (x.branch_locked_at IS NOT NULL OR
      (p_operation='finalize' AND p_actor='guest' AND EXISTS
        (SELECT 1 FROM public.order_files staged WHERE staged.id=p_file_id AND
          staged.submission_id=x.id AND staged.deleted_at IS NOT NULL AND
          staged.deletion_reason='customer_removed_before_proceed' AND
          staged.validation_status='pending'))) AND
    ((p_actor='registered' AND x.order_type='registered' AND
      x.customer_id=p_customer_id AND x.guest_session_id IS NULL) OR
     (p_actor='guest' AND x.order_type='walk_in' AND x.customer_id IS NULL AND
      x.guest_session_id=p_session_id AND x.branch_id=(c->>'branch_id')::uuid AND
      x.expires_at>pg_catalog.clock_timestamp()))
  FOR SHARE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','protected'); END IF;
  SELECT x.id,x.file_sequence,x.order_id,x.original_bucket,x.original_object_path,
    x.storage_scope,x.cleanup_claimed_at,x.cleanup_claim_id,x.deleted_at,
    x.deletion_reason,x.extension,x.preview_bucket,x.preview_object_path
  INTO f FROM public.order_files x
    WHERE x.id=p_file_id AND x.submission_id=p_submission_id FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','already_removed'); END IF;
  expected_path:=pg_catalog.format('%s/%s/%s/%s',
    CASE WHEN p_actor='guest' THEN 'walk-in' ELSE 'registered' END,
    CASE WHEN p_actor='guest' THEN p_session_id ELSE p_customer_id END,
    p_submission_id,f.file_sequence);
  IF public.cp03a_file_path_matches(f.original_object_path,expected_path) THEN expected_path:=f.original_object_path; END IF;
  expected_scope:=CASE WHEN p_actor='guest' THEN 'walk_in_temporary' ELSE 'registered' END;
  IF f.order_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files' OR
    f.original_object_path IS DISTINCT FROM expected_path OR
    f.storage_scope::text IS DISTINCT FROM
      expected_scope OR
    f.cleanup_claimed_at IS NOT NULL OR f.cleanup_claim_id IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF cardinality(string_to_array(f.original_object_path,'/'))=5
    AND public.has_unresolved_draft_writes(p_submission_id,p_file_id) THEN
    RETURN pg_catalog.jsonb_build_object('status','retryable');
  END IF;
  IF EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id) OR
     EXISTS (SELECT 1 FROM public.submission_finishing_items i
       WHERE i.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.submission_cost_items i
       WHERE i.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id) OR
     (s.service_code='photo_print' AND
       (s.photo_option_id IS NOT NULL OR
        s.calculation_snapshot ? 'draft_photo_configuration' OR
        s.calculation_snapshot ? 'photo_configuration')) OR
     (s.service_code='tarpaulin_printing' AND
       (EXISTS (SELECT 1 FROM public.submission_tarpaulin_details d WHERE d.submission_id=s.id) OR
        EXISTS (SELECT 1 FROM public.submission_tarpaulin_addons a WHERE a.submission_id=s.id) OR
        s.calculation_snapshot ? 'draft_tarpaulin_configuration' OR
        s.calculation_snapshot ? 'tarpaulin_configuration')) THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF f.deleted_at IS NOT NULL AND
     f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed' THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  preview_path:=CASE WHEN f.extension='docx' THEN
    pg_catalog.format('validation-previews/registered/%s/%s.pdf',s.id,f.id)
    ELSE NULL END;
  IF cardinality(string_to_array(f.original_object_path,'/'))=5 THEN
    IF f.preview_object_path IS NULL OR public.cp03a_file_path_matches(f.preview_object_path,preview_path) THEN preview_path:=f.preview_object_path; END IF;
  ELSIF f.preview_object_path IS NOT NULL AND public.cp03a_file_path_matches(f.preview_object_path,preview_path) THEN preview_path:=f.preview_object_path; END IF;
  IF f.preview_object_path IS NOT NULL AND
     (f.preview_bucket IS DISTINCT FROM 'order-files' OR
      f.preview_object_path IS DISTINCT FROM preview_path) THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF p_operation='prepare' AND f.deleted_at IS NULL THEN
    UPDATE public.order_files x SET deleted_at=pg_catalog.clock_timestamp(),
      deletion_reason='customer_removed_before_proceed',retention_delete_at=NULL
    WHERE x.id=f.id;
  END IF;
  IF p_operation='finalize' THEN
    IF f.deleted_at IS NULL OR
       f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed' THEN
      RETURN pg_catalog.jsonb_build_object('status','protected');
    END IF;
    -- Catalog absence is not physical-finality evidence. Retain the row and
    -- all exact paths even when a historical signed capability may arrive late.
    RETURN pg_catalog.jsonb_build_object('status','retryable','cleanup_pending',true,'physical_deleted',false);
  END IF;
  RETURN pg_catalog.jsonb_build_object('protocol',2,'status','logical_removed',
    'logical_removed',true,'file_id',f.id,'submission_id',s.id,
    'cleanup_pending',true,'physical_deleted',false);
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_file_removal_owner;
REVOKE swiftpress_function_owner,swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;
DO $p$ BEGIN IF EXISTS(SELECT 1 FROM quarantine_functions b JOIN pg_proc p USING(oid) WHERE CASE WHEN p.oid IN ('public.claim_guest_abandoned_file_cleanup(integer)'::regprocedure,'public.claim_guest_customer_removed_file_cleanup(integer)'::regprocedure,'public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)'::regprocedure,'public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure) THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM b.metadata END)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM quarantine_members) UNION ALL (SELECT * FROM quarantine_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM quarantine_policies b FULL JOIN pg_policy p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS(SELECT 1 FROM quarantine_triggers b FULL JOIN pg_trigger t USING(oid) WHERE to_jsonb(t) IS DISTINCT FROM b.metadata)
 OR (SELECT nspacl FROM pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM quarantine_schema)
 THEN RAISE EXCEPTION 'Legacy quarantine changed protected metadata' USING ERRCODE='55000';END IF;END $p$;
COMMIT;