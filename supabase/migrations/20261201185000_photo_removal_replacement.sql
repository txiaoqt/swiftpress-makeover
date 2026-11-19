-- Complete Registered/Guest Photo generations; active limit remains one. Historical rows and uncertain writes are retained.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE photo_before_functions ON COMMIT DROP AS SELECT oid,proowner,proacl,proconfig,prosecdef FROM pg_proc;
CREATE TEMP TABLE photo_before_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE photo_before_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $guard$ BEGIN IF current_user<>'postgres' OR (SELECT count(*) FROM supabase_migrations.schema_migrations)<>311 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_file_removal_owner','swiftpress_registered_order_owner') AND (rolcanlogin OR rolsuper OR rolbypassrls)) OR md5(pg_get_functiondef('public.get_registered_customer_upload_context(uuid)'::regprocedure))<> 'e64480902d1fd563d4f4cce1965a3973' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure) OR
md5(pg_get_functiondef('public.get_guest_upload_context(uuid,text,uuid)'::regprocedure))<> 'a7f89df750017160b62861f354970de8' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,service_role=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.get_guest_upload_context(uuid,text,uuid)'::regprocedure) OR
md5(pg_get_functiondef('public.admit_registered_draft_write(uuid,text)'::regprocedure))<> '7b41d6862e929981aa51412d8c43819f' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.admit_registered_draft_write(uuid,text)'::regprocedure) OR
md5(pg_get_functiondef('public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure))<> '6fca0e712072559adc22a514b7dcd068' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,service_role=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure) OR
md5(pg_get_functiondef('public.can_stage_registered_customer_storage_object(text)'::regprocedure))<> '17ff5d0dd785c1d79cdf6478fe4be1de' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.can_stage_registered_customer_storage_object(text)'::regprocedure) OR
md5(pg_get_functiondef('public.register_registered_customer_staged_file(text,text)'::regprocedure))<> '053a6b8336f9f15541d8ccee128461fe' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.register_registered_customer_staged_file(text,text)'::regprocedure) OR
md5(pg_get_functiondef('public.register_guest_staged_file(uuid,text,text,text)'::regprocedure))<> '5b98fa6cc7fcfa24a31fadc2931dcc45' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner,service_role=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.register_guest_staged_file(uuid,text,text,text)'::regprocedure) OR
md5(pg_get_functiondef('public.validate_service_file_limit()'::regprocedure))<> '67492ad3a5f7f1c09971068a76434ac8' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='public.validate_service_file_limit()'::regprocedure) OR
md5(pg_get_functiondef('public.guard_customer_removal_pending_active_file()'::regprocedure))<> 'b453a79f55d9668d8ca57026cf62bd2e' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_file_removal_owner' OR coalesce(proacl::text,'')<>'{swiftpress_file_removal_owner=X/swiftpress_file_removal_owner}' FROM pg_proc WHERE oid='public.guard_customer_removal_pending_active_file()'::regprocedure) OR
md5(pg_get_functiondef('public.guard_customer_removal_pending_continuation()'::regprocedure))<> '552c182a2ae9d5dbe3fd026876aa8f90' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_file_removal_owner' OR coalesce(proacl::text,'')<>'{swiftpress_file_removal_owner=X/swiftpress_file_removal_owner}' FROM pg_proc WHERE oid='public.guard_customer_removal_pending_continuation()'::regprocedure) OR
md5(pg_get_functiondef('public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure))<> 'd3023f088855738b4ee477a5cd1c5c11' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_file_removal_owner' OR coalesce(proacl::text,'')<>'{swiftpress_file_removal_owner=X/swiftpress_file_removal_owner}' FROM pg_proc WHERE oid='public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure) OR
md5(pg_get_functiondef('swiftpress_file_retention.classify(text)'::regprocedure))<> '418502b365d84875504efe1348467088' OR (SELECT pg_get_userbyid(proowner)<>'swiftpress_function_owner' OR coalesce(proacl::text,'')<>'{swiftpress_function_owner=X/swiftpress_function_owner}' FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure) THEN RAISE EXCEPTION 'Photo lifecycle predecessor requires review' USING ERRCODE='PT409'; END IF; END $guard$;
GRANT UPDATE(photo_option_id,photo_material,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,uses_provisional_configuration) ON public.order_submissions TO swiftpress_file_removal_owner;
GRANT SELECT(service_code),DELETE ON public.submission_cost_items TO swiftpress_file_removal_owner;
CREATE POLICY submission_cost_file_removal_photo_invalidation ON public.submission_cost_items FOR DELETE TO swiftpress_file_removal_owner
USING(service_code='photo_print' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND s.service_code='photo_print' AND s.status='draft' AND s.configuration_locked_at IS NULL AND s.expires_at>clock_timestamp() AND s.branch_locked_at IS NOT NULL AND s.order_type IN('registered','walk_in') AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id) AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)));
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_function_owner;
GRANT USAGE ON SCHEMA swiftpress_abandoned_drafts TO swiftpress_registered_order_owner;
GRANT SELECT(submission_id,logical_file_sequence) ON swiftpress_abandoned_drafts.writes TO swiftpress_registered_order_owner;
GRANT USAGE ON SCHEMA swiftpress_abandoned_drafts TO swiftpress_file_removal_owner;
GRANT SELECT(submission_id,logical_file_sequence,object_path,logical_file_id,registration_blocked_at,managed,writer) ON swiftpress_abandoned_drafts.writes TO swiftpress_file_removal_owner;
CREATE POLICY photo_removal_attempt_read ON swiftpress_abandoned_drafts.writes FOR SELECT TO swiftpress_file_removal_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=writes.submission_id AND s.service_code='photo_print' AND s.status='draft' AND s.configuration_locked_at IS NULL AND s.expires_at>clock_timestamp()));
CREATE POLICY photo_context_attempt_read ON swiftpress_abandoned_drafts.writes FOR SELECT TO swiftpress_registered_order_owner USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=writes.submission_id AND s.service_code='photo_print' AND s.order_type='registered' AND s.customer_id=public.current_profile_id()));
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_upload_context(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_customer_id uuid;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_file_count integer;
  v_files jsonb;
  v_pending_removals jsonb;

  v_next_file_sequence integer;
  v_next_storage_object_name text;
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress upload-context read requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- The existing protected-owner order_submissions SELECT policy
  -- makes another customer's Registered submission invisible.
  --
  -- Missing and other-customer submissions therefore share the
  -- same externally observable result.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts upload-context reads'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  -- This is a read-only context operation.
  --
  -- Do not add FOR UPDATE or FOR SHARE. Storage admission and
  -- active-file registration remain the authoritative write-time
  -- revalidation boundaries.
  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission branch does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is inactive'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes,
    service_record.allowed_extensions,
    service_record.allowed_mime_types
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes,
    v_allowed_extensions,
    v_allowed_mime_types
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code =
      v_service_code
    AND service_record.allows_registered_orders = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission service is inactive or does not allow Registered-Customer ordering'
      USING ERRCODE = '55000';
  END IF;

  -- Return only active file metadata to the customer-facing
  -- context.
  --
  -- Deleted rows remain internally visible to the protected
  -- owner so that an occupied UNIQUE(submission_id,file_sequence)
  -- slot is never accidentally proposed again.
  SELECT
    (
      count(*) FILTER (
        WHERE file_record.deleted_at IS NULL
      )
    )::integer,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'id',
          file_record.id,
          'file_sequence',
          file_record.file_sequence,
          'original_file_name',
          file_record.original_file_name,
          'mime_type',
          file_record.mime_type,
          'extension',
          file_record.extension,
          'size_bytes',
          file_record.size_bytes,
          'validation_status',
          file_record.validation_status,
          'validation_message',
          file_record.validation_message
        )
        ORDER BY file_record.file_sequence
      ) FILTER (
        WHERE file_record.deleted_at IS NULL
      ),
      '[]'::jsonb
    )
  INTO
    v_file_count,
    v_files
  FROM public.order_files AS file_record
  WHERE file_record.submission_id =
    p_submission_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id',f.id,'file_sequence',f.file_sequence,
    'original_file_name',f.original_file_name) ORDER BY f.file_sequence),'[]'::jsonb)
  INTO v_pending_removals FROM public.order_files f
  WHERE f.submission_id=p_submission_id AND f.deleted_at IS NOT NULL
    AND f.deletion_reason='customer_removed_before_proceed';
  IF v_service_code<>'photo_print' AND pg_catalog.jsonb_array_length(v_pending_removals)>0 THEN
    v_next_file_sequence:=NULL;
    v_next_storage_object_name:=NULL;
  ELSE
  -- Select the lowest currently unoccupied physical file slot.
  --
  -- This intentionally does not use MAX(file_sequence) + 1.
  -- A caller may already have an occupied later slot, and the
  -- UNIQUE(submission_id,file_sequence) contract means only an
  -- actually unused slot is safe to propose.
  IF v_service_code='photo_print' THEN
    IF v_file_count=0 THEN SELECT greatest(coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=p_submission_id),0),coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=p_submission_id),0))+1 INTO v_next_file_sequence; END IF;
  ELSE
  SELECT slot_record.file_sequence
  INTO v_next_file_sequence
  FROM pg_catalog.generate_series(
    1,
    v_maximum_files::integer
  ) AS slot_record(file_sequence)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.order_files AS occupied_file
    WHERE occupied_file.submission_id =
        p_submission_id
      AND occupied_file.file_sequence =
        slot_record.file_sequence
  )
  ORDER BY slot_record.file_sequence
  LIMIT 1;

  END IF;
  IF v_next_file_sequence IS NOT NULL THEN
    v_next_storage_object_name :=
      pg_catalog.format(
        'registered/%s/%s/%s',
        v_customer_id,
        p_submission_id,
        v_next_file_sequence
      );
  ELSE
    v_next_storage_object_name := NULL;
  END IF;
  END IF;

  RETURN (CASE WHEN v_service_code='photo_print' THEN '{"photo_lifecycle_version":1}'::jsonb ELSE '{}'::jsonb END)||jsonb_build_object(
    'submission_id',
    p_submission_id,
    'branch_id',
    v_branch_id,
    'service_code',
    v_service_code,
    'branch_locked',
    v_branch_locked_at IS NOT NULL,
    'maximum_files',
    v_maximum_files,
    'maximum_file_size_bytes',
    v_maximum_file_size_bytes,
    'allowed_extensions',
    v_allowed_extensions,
    'allowed_mime_types',
    v_allowed_mime_types,
    'file_count',
    v_file_count,
    'can_upload_more',
    v_next_file_sequence IS NOT NULL,
    'next_file_sequence',
    v_next_file_sequence,
    'next_storage_object_name',
    v_next_storage_object_name,
    'pending_removals',
    v_pending_removals,
    'files',
    v_files
  );
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.get_guest_upload_context(p_session_id uuid, p_access_token text, p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s record; c jsonb; result jsonb; next_seq integer; pending_count integer;
BEGIN
 IF NOT swiftpress_file_retention.submission_open(p_submission_id) THEN RAISE EXCEPTION 'This order setup has expired' USING ERRCODE='55000'; END IF;

  c:=public.validate_guest_access_token($1,$2);
  SELECT submission_record.id,submission_record.branch_id,submission_record.guest_session_id,
    submission_record.service_code,submission_record.order_type,submission_record.status,
    submission_record.expires_at,submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO s FROM public.order_submissions submission_record
  WHERE submission_record.id=$3 AND submission_record.guest_session_id=$1
    AND submission_record.branch_id=(c->>'branch_id')::uuid
    AND submission_record.order_type='walk_in';
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest submission is unavailable' USING ERRCODE='P0002'; END IF;
  SELECT pg_catalog.count(*) INTO pending_count FROM public.order_files f
    WHERE f.submission_id=s.id AND f.deleted_at IS NOT NULL
      AND f.deletion_reason='customer_removed_before_proceed';
  IF pending_count=0 OR s.service_code='photo_print' THEN
  IF s.service_code='photo_print' THEN
    IF NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL) THEN SELECT greatest(coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id),0),coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=s.id),0))+1 INTO next_seq; END IF;
  ELSE
  SELECT slot.file_sequence INTO next_seq
    FROM pg_catalog.generate_series(1,(SELECT v.maximum_files FROM public.public_service_catalog v
      WHERE v.code=s.service_code AND v.allows_walk_in_orders)) slot(file_sequence)
    WHERE NOT EXISTS (SELECT 1 FROM public.order_files f
      WHERE f.submission_id=s.id AND f.file_sequence=slot.file_sequence)
    ORDER BY slot.file_sequence LIMIT 1;
  END IF;
  END IF;
  SELECT (CASE WHEN s.service_code='photo_print' THEN '{"photo_lifecycle_version":1}'::jsonb ELSE '{}'::jsonb END)||pg_catalog.jsonb_build_object('submission_id',s.id,'branch_id',s.branch_id,
    'service_code',s.service_code,'status',s.status,'expires_at',s.expires_at,
    'branch_locked_at',s.branch_locked_at,'configuration_locked_at',s.configuration_locked_at,
    'maximum_files',v.maximum_files,'maximum_file_size_bytes',v.maximum_file_size_bytes,
    'allowed_extensions',v.allowed_extensions,'allowed_mime_types',v.allowed_mime_types,
    'next_file_sequence',CASE WHEN next_seq IS NOT NULL THEN next_seq ELSE NULL END,
    'next_storage_object_name',CASE WHEN next_seq IS NOT NULL THEN pg_catalog.format('walk-in/%s/%s/%s',$1,s.id,next_seq) ELSE NULL END,
    'can_upload_more',s.status='draft' AND s.configuration_locked_at IS NULL
      AND s.expires_at>pg_catalog.clock_timestamp() AND next_seq IS NOT NULL,
    'pending_removals',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name)
      ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed'),'[]'::jsonb),
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,
      'mime_type',f.mime_type,'extension',f.extension,'size_bytes',f.size_bytes,
      'validation_status',f.validation_status,'validation_message',f.validation_message)
      ORDER BY f.file_sequence) FROM public.order_files f
      WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
  INTO result FROM public.public_service_catalog v
  WHERE v.code=s.service_code AND v.allows_walk_in_orders;
  IF result IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest service is unavailable' USING ERRCODE='55000'; END IF;
  RETURN result;
END;$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.admit_registered_draft_write(p_submission_id uuid, p_object_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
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
 IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='photo_print') THEN
  IF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL)
    OR split_part(p_object_path,'/',4)::integer IS DISTINCT FROM (greatest(coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=p_submission_id),0),coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=p_submission_id),0))+1)
    OR NOT EXISTS(SELECT 1 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id AND b.is_active WHERE s.id=p_submission_id AND s.expires_at>clock_timestamp()) THEN
    RAISE EXCEPTION 'Photo upload generation is stale' USING ERRCODE='PT409'; END IF;
  UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=clock_timestamp() WHERE submission_id=p_submission_id AND logical_file_id IS NULL AND registration_blocked_at IS NULL AND writer='registered_direct';
 END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(p_submission_id,substring(p_object_path FROM length(v_prefix)+1)::integer,'order-files',p_object_path,'registered_direct') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.admit_guest_draft_write(p_session_id uuid, p_access_token text, p_submission_id uuid, p_object_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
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
 IF v_context->>'photo_lifecycle_version'='1' THEN
  UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=clock_timestamp() WHERE submission_id=p_submission_id AND logical_file_id IS NULL AND registration_blocked_at IS NULL AND writer='guest_signed';
 END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(p_submission_id,split_part(p_object_path,'/',4)::integer,'order-files',p_object_path,'guest_signed') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.can_stage_registered_customer_storage_object(p_object_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_customer_id uuid;
  v_parts text[];
  v_submission_id uuid;
  v_file_sequence integer;
  v_maximum_files smallint;
BEGIN
  -- Database gate fences stale browsers independently of application flags.
  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND NOT writer_boundary_enabled) THEN
    RETURN false;
  END IF;
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RETURN false;
  END IF;

  IF p_object_name IS NULL
     OR p_object_name = '' THEN
    RETURN false;
  END IF;

  v_parts :=
    pg_catalog.string_to_array(
      p_object_name,
      '/'
    );

  IF pg_catalog.cardinality(v_parts) <> 4 THEN
    RETURN false;
  END IF;

  IF v_parts[1] <> 'registered' THEN
    RETURN false;
  END IF;

  IF v_parts[2] <> v_customer_id::text THEN
    RETURN false;
  END IF;

  IF v_parts[3] !~
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  THEN
    RETURN false;
  END IF;

  IF v_parts[4] !~ '^[1-9][0-9]*$'
     OR pg_catalog.length(v_parts[4]) > 9 THEN
    RETURN false;
  END IF;

  v_submission_id :=
    v_parts[3]::uuid;

  v_file_sequence :=
    v_parts[4]::integer;

  SELECT service_record.maximum_files
  INTO v_maximum_files
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id =
      submission_record.branch_id
   AND branch_record.is_active = true
  JOIN public.public_service_catalog AS service_record
    ON service_record.code =
      submission_record.service_code
   AND service_record.allows_registered_orders = true
  WHERE submission_record.id =
      v_submission_id
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
    AND NOT EXISTS (
      SELECT 1
      FROM public.order_files AS file_record
      WHERE file_record.submission_id =
          v_submission_id
        AND file_record.file_sequence =
          v_file_sequence
    );

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=v_submission_id AND s.service_code='photo_print' AND s.expires_at>clock_timestamp()) THEN
    RETURN NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=v_submission_id AND f.deleted_at IS NULL)
      AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_submission_id AND w.object_path=p_object_name AND w.logical_file_sequence=v_file_sequence AND w.writer='registered_direct' AND NOT w.managed AND w.logical_file_id IS NULL AND w.registration_blocked_at IS NULL);
  END IF;
  RETURN pg_catalog.length(v_parts[4])<=5 AND v_file_sequence <= v_maximum_files;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.register_registered_customer_staged_file(p_object_name text, p_original_file_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_customer_id uuid;

  v_path_parts text[];
  v_submission_id uuid;
  v_file_sequence integer;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_extension text;

  v_object_owner_id text;
  v_object_metadata jsonb;
  v_object_mime_type text;
  v_object_size_text text;
  v_object_size_numeric numeric;
  v_object_size_bytes bigint;

  v_file_id uuid := pg_catalog.gen_random_uuid();
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress file registration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_object_name IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress staged object name must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- Serialize registration against unregistered-stage recovery
  -- deletion for this exact private Storage object.
  --
  -- The transaction-level lock is automatically released when the
  -- registration transaction commits or rolls back.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:order-files:' || p_object_name,
      0::bigint
    )
  );

  IF NOT public.can_stage_registered_customer_storage_object(
    p_object_name
  ) THEN
    RAISE EXCEPTION
      'SwiftPress staged object is not admissible for this customer and submission'
      USING ERRCODE = '42501';
  END IF;

  v_path_parts :=
    pg_catalog.string_to_array(
      p_object_name,
      '/'
    );

  v_submission_id :=
    v_path_parts[3]::uuid;

  v_file_sequence :=
    v_path_parts[4]::integer;

  IF p_original_file_name IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress original file name must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_original_file_name = ''
     OR p_original_file_name IS DISTINCT FROM
       pg_catalog.btrim(p_original_file_name)
     OR pg_catalog.strpos(
       p_original_file_name,
       '/'
     ) > 0
     OR pg_catalog.strpos(
       p_original_file_name,
       E'\\'
     ) > 0
     OR p_original_file_name !~ '^.+\.[^.]+$' THEN
    RAISE EXCEPTION
      'SwiftPress original file name is invalid'
      USING ERRCODE = '22023';
  END IF;

  v_extension :=
    pg_catalog.lower(
      pg_catalog.regexp_replace(
        p_original_file_name,
        '^.*\.',
        ''
      )
    );

  -- Read the caller-owned submission through the existing
  -- protected-owner SELECT policy.
  --
  -- Do not use a row-locking SELECT here. After the first active
  -- file, the intentionally narrow UPDATE policies no longer make
  -- the already-locked submission UPDATE-visible.
  --
  -- Pre-upload branch reassignment and first-file branch locking
  -- remain ordered by their conditional UPDATE operations on the
  -- same order_submissions row.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    v_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts file registration'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission branch does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is inactive'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes,
    service_record.allowed_extensions,
    service_record.allowed_mime_types
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes,
    v_allowed_extensions,
    v_allowed_mime_types
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code =
      v_service_code
    AND service_record.allows_registered_orders = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission service is inactive or does not allow Registered-Customer ordering'
      USING ERRCODE = '55000';
  END IF;

  IF v_service_code<>'photo_print' AND v_file_sequence > v_maximum_files THEN
    RAISE EXCEPTION
      'SwiftPress staged file slot exceeds the current service maximum'
      USING ERRCODE = '23514';
  END IF;

  IF NOT (
    v_extension =
    ANY (v_allowed_extensions)
  ) THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress file extension %s is not allowed for service %s',
          v_extension,
          v_service_code
        ),
        ERRCODE = '22023';
  END IF;

  SELECT
    object_record.owner_id,
    object_record.metadata
  INTO
    v_object_owner_id,
    v_object_metadata
  FROM storage.objects AS object_record
  WHERE object_record.bucket_id =
      'order-files'
    AND object_record.name =
      p_object_name;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object does not exist or is not accessible'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_object_owner_id IS DISTINCT FROM
     v_customer_id::text THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object is not owned by the current customer'
      USING ERRCODE = '42501';
  END IF;

  IF v_object_metadata IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object metadata is unavailable'
      USING ERRCODE = '22023';
  END IF;

  v_object_mime_type :=
    pg_catalog.lower(
      pg_catalog.btrim(
        COALESCE(
          v_object_metadata ->> 'mimetype',
          ''
        )
      )
    );

  v_object_size_text :=
    v_object_metadata ->> 'size';

  IF v_object_mime_type = '' THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object has no usable MIME metadata'
      USING ERRCODE = '22023';
  END IF;

  IF NOT (
    v_object_mime_type =
    ANY (v_allowed_mime_types)
  ) THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress MIME type %s is not allowed for service %s',
          v_object_mime_type,
          v_service_code
        ),
        ERRCODE = '22023';
  END IF;

  IF v_object_size_text IS NULL
     OR v_object_size_text !~ '^[1-9][0-9]*$' THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object has invalid size metadata'
      USING ERRCODE = '22023';
  END IF;

  v_object_size_numeric :=
    v_object_size_text::numeric;

  IF v_object_size_numeric >
     v_maximum_file_size_bytes::numeric THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress staged file exceeds the service maximum size of %s bytes',
          v_maximum_file_size_bytes
        ),
        ERRCODE = '23514';
  END IF;

  v_object_size_bytes :=
    v_object_size_numeric::bigint;

  INSERT INTO public.order_files (
    id,
    submission_id,
    file_sequence,
    storage_scope,
    original_file_name,
    mime_type,
    extension,
    size_bytes,
    original_bucket,
    original_object_path
  )
  VALUES (
    v_file_id,
    v_submission_id,
    v_file_sequence,
    'registered'::public.storage_scope,
    p_original_file_name,
    v_object_mime_type,
    v_extension,
    v_object_size_bytes,
    'order-files',
    p_object_name
  );

  RETURN v_file_id;
END;
$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.register_guest_staged_file(p_session_id uuid, p_access_token text, p_object_name text, p_original_file_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb; parts text[]; s record; v record; o record; seq integer; ext text;
  file_id uuid:=pg_catalog.gen_random_uuid();
BEGIN
  c:=public.validate_guest_access_token($1,$2); parts:=pg_catalog.string_to_array($3,'/');
  -- Credential validation above is preserved; older service facades cannot adopt legacy files.
  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND NOT writer_boundary_enabled) THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed upload registration required';
  END IF;
  IF pg_catalog.cardinality(parts)<>4 OR parts[1]<>'walk-in' OR parts[2]<>$1::text
    OR parts[3]!~'^[0-9a-f-]{36}$' OR parts[4]!~'^[1-9][0-9]*$' THEN
    RAISE EXCEPTION 'SwiftPress Guest staged object path is invalid' USING ERRCODE='22023'; END IF;
  seq:=parts[4]::integer;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:order-files:' || p_object_name,0));
  SELECT submission_record.id,submission_record.branch_id,submission_record.guest_session_id,
    submission_record.service_code,submission_record.order_type,submission_record.status,
    submission_record.expires_at,submission_record.configuration_locked_at
  INTO s FROM public.order_submissions submission_record
  WHERE submission_record.id=parts[3]::uuid AND submission_record.guest_session_id=$1
    AND submission_record.branch_id=(c->>'branch_id')::uuid
    AND submission_record.order_type='walk_in' AND submission_record.status='draft'
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp();
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest submission does not accept uploads' USING ERRCODE='55000'; END IF;
  IF $4 IS NULL OR $4='' OR $4<>pg_catalog.btrim($4) OR pg_catalog.strpos($4,'/')>0
    OR pg_catalog.strpos($4,E'\\')>0 OR $4!~'^.+\.[^.]+$' THEN
    RAISE EXCEPTION 'SwiftPress original file name is invalid' USING ERRCODE='22023'; END IF;
  ext:=pg_catalog.lower(pg_catalog.regexp_replace($4,'^.*\.',''));
  SELECT maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types INTO v
    FROM public.public_service_catalog WHERE code=s.service_code AND allows_walk_in_orders;
  IF NOT FOUND OR (s.service_code<>'photo_print' AND seq>v.maximum_files) OR NOT ext=ANY(v.allowed_extensions) THEN
    RAISE EXCEPTION 'SwiftPress file does not meet Guest service rules' USING ERRCODE='23514'; END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=s.id
      AND (f.file_sequence=seq OR (f.original_bucket='order-files' AND
        f.original_object_path=p_object_name))) THEN
    RAISE EXCEPTION 'SwiftPress Guest physical file slot is occupied'
      USING ERRCODE='23505';
  END IF;
  SELECT object_record.metadata INTO o FROM storage.objects object_record
    WHERE object_record.bucket_id='order-files' AND object_record.name=$3;
  IF NOT FOUND OR o.metadata IS NULL
    OR NOT (lower(btrim(COALESCE(o.metadata->>'mimetype','')))=ANY(v.allowed_mime_types))
    OR COALESCE(o.metadata->>'size','')!~'^[1-9][0-9]*$'
    OR (o.metadata->>'size')::numeric>v.maximum_file_size_bytes THEN
    RAISE EXCEPTION 'SwiftPress staged object metadata is invalid' USING ERRCODE='22023'; END IF;
  IF s.service_code='photo_print' AND (EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL)
    OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=s.id AND w.object_path=$3 AND w.logical_file_sequence=seq AND w.writer='guest_signed' AND NOT w.managed AND w.logical_file_id IS NULL AND w.registration_blocked_at IS NULL)) THEN
    RAISE EXCEPTION 'Photo upload attempt is stale or not admitted' USING ERRCODE='PT409'; END IF;
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
    original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
  VALUES(file_id,s.id,seq,'walk_in_temporary',$4,lower(btrim(o.metadata->>'mimetype')),
    ext,(o.metadata->>'size')::bigint,'order-files',$3);
  RETURN file_id;
END;$function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.validate_service_file_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_maximum_files smallint; v_maximum_file_size_bytes bigint;
BEGIN
  IF TG_OP='INSERT' AND NEW.deleted_at IS NOT NULL AND
     NEW.deletion_reason='customer_removed_before_proceed' THEN
    RETURN NEW;
  END IF;
  SELECT service_record.maximum_files,service_record.maximum_file_size_bytes
  INTO v_maximum_files,v_maximum_file_size_bytes
  FROM public.order_submissions AS submission_record
  JOIN public.public_service_catalog AS service_record
    ON service_record.code=submission_record.service_code
  WHERE submission_record.id=NEW.submission_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress service file-limit context is unavailable'
      USING ERRCODE='23514';
  END IF;
  IF (NEW.file_sequence>v_maximum_files AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code='photo_print'))
    OR EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code='photo_print' AND NEW.deleted_at IS NULL AND EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL AND f.id<>NEW.id)) THEN
    RAISE EXCEPTION USING MESSAGE=pg_catalog.format(
      'SwiftPress file sequence %s exceeds service maximum %s',
      NEW.file_sequence,v_maximum_files),ERRCODE='23514';
  END IF;
  IF NEW.size_bytes>v_maximum_file_size_bytes THEN
    RAISE EXCEPTION USING MESSAGE=pg_catalog.format(
      'SwiftPress file size %s exceeds service maximum %s bytes',
      NEW.size_bytes,v_maximum_file_size_bytes),ERRCODE='23514';
  END IF;
  RETURN NEW;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.guard_customer_removal_pending_active_file()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF NEW.deleted_at IS NOT NULL THEN RETURN NEW; END IF;
  PERFORM 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id FOR UPDATE;
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code='photo_print') THEN
    IF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=NEW.submission_id AND f.deleted_at IS NULL)
      OR NEW.file_sequence<=coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=NEW.submission_id),0)
      OR NEW.order_id IS NOT NULL OR (cardinality(string_to_array(NEW.original_object_path,'/'))=4 AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=NEW.submission_id AND w.object_path=NEW.original_object_path AND w.logical_file_sequence=NEW.file_sequence AND w.logical_file_id IS NULL AND w.registration_blocked_at IS NULL AND NOT w.managed AND w.writer IN ('registered_direct','guest_signed'))) THEN RAISE EXCEPTION 'Photo generation is stale or already active' USING ERRCODE='PT409'; END IF;
    RETURN NEW;
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=NEW.submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed') THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before uploading'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.guard_customer_removal_pending_continuation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_submission_id uuid;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN
    v_submission_id:=NEW.id;
  ELSE
    v_submission_id:=NEW.submission_id;
    PERFORM 1 FROM public.order_submissions s WHERE s.id=v_submission_id FOR UPDATE;
  END IF;
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=v_submission_id AND s.service_code='photo_print') THEN
    IF TG_TABLE_NAME='order_submissions' THEN
      IF NEW.photo_option_id IS NULL AND NEW.calculation_snapshot='{}'::jsonb AND NEW.total_amount=0 AND NEW.configuration_locked_at IS NULL THEN RETURN NEW; END IF;
    END IF;
    IF (SELECT count(*) FROM public.order_files f WHERE f.submission_id=v_submission_id AND f.deleted_at IS NULL AND f.validation_status='valid')=1 THEN RETURN NEW; END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=v_submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed') THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before continuing'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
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
    x.configuration_locked_at IS NULL AND x.expires_at>pg_catalog.clock_timestamp() AND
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
  FOR UPDATE;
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
     (s.service_code<>'photo_print' AND EXISTS (SELECT 1 FROM public.submission_cost_items i
       WHERE i.submission_id=s.id)) OR
     EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id) OR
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
  IF p_operation='prepare' AND f.deleted_at IS NULL AND s.service_code='photo_print' THEN
    IF EXISTS(SELECT 1 FROM public.submission_cost_items WHERE submission_id=s.id AND service_code<>'photo_print') THEN RAISE EXCEPTION 'Unexpected Photo cost dependency' USING ERRCODE='PT409'; END IF;
    DELETE FROM public.submission_cost_items WHERE submission_id=s.id AND service_code='photo_print';
    UPDATE public.order_submissions SET photo_option_id=NULL,photo_material=NULL,quantity=1,total_pages=NULL,
      subtotal_amount=0,finishing_amount=0,addon_amount=0,total_amount=0,calculation_snapshot='{}'::jsonb,uses_provisional_configuration=false WHERE id=s.id;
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
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_file_retention.classify(p_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid; oid uuid; s record; o record; deadline timestamptz; kind text; reason text;
 owners integer; w record; removed_photo record; revision_order uuid; expected_path text;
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
 -- Explicit Photo retirement is independent of the active replacement. Only
 -- genuine current-model, closed exact-version writer evidence admits cleanup.
 IF s.service_code='photo_print' AND o.id IS NULL AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid) THEN
  SELECT f.* INTO removed_photo FROM public.order_files f WHERE f.submission_id=sid AND f.original_bucket='order-files' AND f.original_object_path=p_path AND f.order_id IS NULL AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND f.cleanup_claimed_at IS NULL AND f.cleanup_claim_id IS NULL;
  IF FOUND THEN
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.logical_file_id IS DISTINCT FROM removed_photo.id OR w.logical_file_sequence IS DISTINCT FROM removed_photo.file_sequence
    OR w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at OR nullif(btrim(w.finality_reference),'') IS NULL
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL OR public.has_unresolved_draft_writes(sid,removed_photo.id) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','writer_finality_missing');
   END IF;
   expected_path:=CASE WHEN s.order_type='registered' AND w.writer='registered_direct' THEN 'registered/'||s.customer_id::text ELSE CASE WHEN s.order_type='walk_in' AND w.writer='guest_signed' THEN 'walk-in/'||s.guest_session_id::text END END||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
   IF expected_path IS DISTINCT FROM p_path OR EXISTS(SELECT 1 FROM public.order_files f WHERE f.id<>removed_photo.id AND (f.original_object_path=p_path OR f.preview_object_path=p_path OR f.tarpaulin_layout_revision_object_path=p_path))
    OR NOT EXISTS(SELECT 1 FROM storage.objects x WHERE x.bucket_id='order-files' AND x.name=p_path AND x.id=w.storage_object_id AND x.version=w.storage_version) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','identity_or_shared_reference_review');
   END IF;
   RETURN jsonb_build_object('classification','photo_removed_due','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',true,'reason',NULL);
  END IF;
 END IF;
 IF o.id IS NOT NULL THEN
  IF o.status IN ('pending','confirmed','processing','ready_for_claiming') THEN kind:='protected_order';
  ELSIF o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at) AND o.completed_at>=o.created_at THEN
   deadline:=o.completed_at+interval '1 hour';
   kind:=CASE WHEN deadline>statement_timestamp() THEN 'completed_retained' ELSE 'completed_due' END;
  ELSE kind:='review'; reason:='order_lifecycle'; END IF;
 ELSE
  deadline:=s.created_at+interval '24 hours';
  kind:=CASE WHEN deadline>statement_timestamp() THEN 'active_draft' ELSE 'expired_draft' END;
  IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)) THEN
   kind:='payment_review'; reason:='payment_finality_or_recovery';
  END IF;
 END IF;

 IF kind IN ('completed_due','expired_draft') AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
  WHERE submission_id=sid AND expires_at>statement_timestamp()) THEN
  kind:='review'; reason:='active_participant';
 END IF;
 IF kind='completed_due' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND (p.status='pending' OR p.exceptional_receipt OR (p.status<>'successful'
   AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)))) THEN
  kind:='payment_review'; reason:='payment_finality_or_recovery';
 END IF;
 IF kind IN ('completed_due','expired_draft') THEN
  IF o.id IS NULL AND s.status<>'expired' THEN reason:='expiration_pending';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND f.order_id IS NOT NULL AND f.order_id IS DISTINCT FROM o.id) THEN reason:='conflicting_order_reference';
  ELSIF revision_order IS NOT NULL AND revision_order IS DISTINCT FROM o.id THEN reason:='revision_order_mismatch';
  ELSIF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=sid AND validation_status='pending') THEN reason:='validation_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=sid AND a.status IN ('queued','processing')) THEN reason:='analysis_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND public.has_unresolved_draft_writes(sid,f.id)) THEN reason:='writer_finality_missing';

  ELSIF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=sid) OR
    EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=sid) THEN reason:='existing_cleanup_authority';
  ELSIF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes x WHERE x.submission_id=sid AND
    (x.state NOT IN ('resolved','retired') OR x.admission_closed_at IS NULL OR x.finality_verified_at IS NULL
     OR x.finality_verified_at<x.admission_closed_at OR nullif(btrim(x.finality_reference),'') IS NULL
     OR (x.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(x.attempt_id)))) THEN reason:='writer_unresolved';
  ELSIF revision_order IS NOT NULL THEN
   IF s.service_code IS DISTINCT FROM 'tarpaulin_printing'
    OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.order_id=o.id
      AND f.submission_id=sid AND f.deleted_at IS NULL
      AND swiftpress_file_retention.tarpaulin_revision_safe_after(
        o.status::text,o.completed_at,f.tarpaulin_layout_revision_approved_at,
        f.tarpaulin_layout_revision_version,statement_timestamp()))
   THEN reason:='revision_upload_window_or_approval_unproven'; END IF;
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
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE FUNCTION public.guard_private_photo_removal_update() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $guard$
BEGIN
 IF current_user='swiftpress_file_removal_owner' AND (NEW.photo_option_id,NEW.photo_material,NEW.quantity,NEW.total_pages,NEW.subtotal_amount,NEW.finishing_amount,NEW.addon_amount,NEW.total_amount,NEW.calculation_snapshot,NEW.uses_provisional_configuration) IS DISTINCT FROM (OLD.photo_option_id,OLD.photo_material,OLD.quantity,OLD.total_pages,OLD.subtotal_amount,OLD.finishing_amount,OLD.addon_amount,OLD.total_amount,OLD.calculation_snapshot,OLD.uses_provisional_configuration) THEN
  IF OLD.service_code<>'photo_print' OR OLD.status<>'draft' OR OLD.configuration_locked_at IS NOT NULL OR OLD.expires_at<=clock_timestamp()
    OR NEW.photo_option_id IS NOT NULL OR NEW.photo_material IS NOT NULL OR NEW.quantity<>1 OR NEW.total_pages IS NOT NULL OR NEW.subtotal_amount<>0 OR NEW.finishing_amount<>0 OR NEW.addon_amount<>0 OR NEW.total_amount<>0 OR NEW.calculation_snapshot<>'{}'::jsonb OR NEW.uses_provisional_configuration THEN RAISE EXCEPTION 'Private Photo invalidation only' USING ERRCODE='42501'; END IF;
 END IF;RETURN NEW;
END $guard$;
REVOKE ALL ON FUNCTION public.guard_private_photo_removal_update() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.guard_private_photo_removal_update() TO postgres;
RESET ROLE;
CREATE TRIGGER guard_private_photo_removal_update BEFORE UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.guard_private_photo_removal_update();
SET LOCAL ROLE swiftpress_file_removal_owner;
REVOKE EXECUTE ON FUNCTION public.guard_private_photo_removal_update() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_before_members) UNION ALL (SELECT * FROM photo_before_members EXCEPT SELECT * FROM pg_auth_members)) OR (SELECT nspacl FROM pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM photo_before_schema)
OR EXISTS(SELECT 1 FROM pg_proc p JOIN photo_before_functions b USING(oid) WHERE (p.proowner,p.proacl,p.proconfig,p.prosecdef) IS DISTINCT FROM (b.proowner,b.proacl,b.proconfig,b.prosecdef)) THEN RAISE EXCEPTION 'Photo lifecycle changed protected function metadata or installer authority' USING ERRCODE='PT409'; END IF; END $verify$;
COMMIT;
