-- Photo admission: combine three identical RLS-filtered file scans into one.
-- No row-visibility, identity, mutation, timeout, grant, ownership or finality changes.
-- Guest scan candidate rejected: no consistent measured benefit. Guest source stays unchanged.
-- Evidence and rollback: photo-admission-20261118. Applied migration 312 is immutable.
BEGIN;
CREATE TEMP TABLE photo_context_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE photo_context_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE photo_context_metadata ON COMMIT DROP AS SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile,proisstrict,proleakproof,proparallel,procost FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(pg_get_functiondef('public.get_registered_customer_upload_context(uuid)'::regprocedure))<>'0713b39b9e5966d67f7901be673e304c'
 OR (SELECT proowner FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure)<>'swiftpress_function_owner'::regrole
 OR (SELECT proacl::text FROM pg_proc WHERE oid='public.get_registered_customer_upload_context(uuid)'::regprocedure)<>'{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner}'
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND (rolcanlogin OR rolsuper OR rolbypassrls))
 THEN RAISE EXCEPTION 'Photo context predecessor/installer/authority differs' USING ERRCODE='PT409'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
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

  v_max_file_sequence integer;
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
  -- One identical RLS-filtered relation supplies active, retired and sequence metadata.
  SELECT count(*) FILTER (WHERE f.deleted_at IS NULL)::integer,
    coalesce(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,
      'original_file_name',f.original_file_name,'mime_type',f.mime_type,
      'extension',f.extension,'size_bytes',f.size_bytes,'validation_status',f.validation_status,
      'validation_message',f.validation_message) ORDER BY f.file_sequence)
      FILTER (WHERE f.deleted_at IS NULL),'[]'::jsonb),
    coalesce(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,
      'original_file_name',f.original_file_name) ORDER BY f.file_sequence)
      FILTER (WHERE f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed'),'[]'::jsonb),
    coalesce(max(f.file_sequence),0)
  INTO v_file_count,v_files,v_pending_removals,v_max_file_sequence
  FROM public.order_files f WHERE f.submission_id=p_submission_id;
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
    IF v_file_count=0 THEN SELECT greatest(v_max_file_sequence,coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=p_submission_id),0))+1 INTO v_next_file_sequence; END IF;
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
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM photo_context_members EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_context_members))
 OR (SELECT nspacl FROM pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM photo_context_schema)
 OR EXISTS(SELECT 1 FROM photo_context_metadata a JOIN pg_proc b USING(oid) WHERE ROW(a.proowner,a.proacl,a.proconfig,a.prosecdef,a.provolatile,a.proisstrict,a.proleakproof,a.proparallel,a.procost) IS DISTINCT FROM ROW(b.proowner,b.proacl,b.proconfig,b.prosecdef,b.provolatile,b.proisstrict,b.proleakproof,b.proparallel,b.procost))
 THEN RAISE EXCEPTION 'Photo context authority/metadata changed' USING ERRCODE='PT409'; END IF;
END $verify$;
COMMIT;
