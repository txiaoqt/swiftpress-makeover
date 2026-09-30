BEGIN;

-- A deleted order_files row is the durable barrier between a Guest staged
-- object claim and the later private Storage API deletion.
DO $do$
DECLARE r pg_catalog.pg_roles%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_file_removal_owner') THEN
    CREATE ROLE swiftpress_file_removal_owner NOLOGIN NOINHERIT NOSUPERUSER
      NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  END IF;
  SELECT * INTO r FROM pg_catalog.pg_roles WHERE rolname='swiftpress_file_removal_owner';
  IF r.rolcanlogin OR r.rolinherit OR r.rolsuper OR r.rolcreatedb OR
     r.rolcreaterole OR r.rolreplication OR r.rolbypassrls THEN
    RAISE EXCEPTION 'Unsafe file-removal owner role' USING ERRCODE='42501';
  END IF;
END $do$;

GRANT USAGE ON SCHEMA public, storage TO swiftpress_file_removal_owner;
GRANT USAGE ON TYPE public.storage_scope, public.file_validation_status,
  public.submission_status, public.order_type TO swiftpress_file_removal_owner;
GRANT SELECT (id,branch_id,customer_id,guest_session_id,service_code,order_type,
  status,expires_at,branch_locked_at,configuration_locked_at,photo_option_id,
  calculation_snapshot) ON public.order_submissions TO swiftpress_file_removal_owner;
GRANT UPDATE (id) ON public.order_submissions TO swiftpress_file_removal_owner;
GRANT SELECT (id,submission_id,order_id,file_sequence,storage_scope,
  original_file_name,mime_type,extension,size_bytes,original_bucket,
  original_object_path,preview_bucket,preview_object_path,validation_status,
  deleted_at,deletion_reason,retention_delete_at,cleanup_claimed_at,cleanup_claim_id)
  ON public.order_files TO swiftpress_file_removal_owner;
GRANT UPDATE (deleted_at,deletion_reason,retention_delete_at)
  ON public.order_files TO swiftpress_file_removal_owner;
GRANT INSERT (id,submission_id,file_sequence,storage_scope,original_file_name,
  mime_type,extension,size_bytes,original_bucket,original_object_path,
  validation_status,deleted_at,deletion_reason,retention_delete_at)
  ON public.order_files TO swiftpress_file_removal_owner;
GRANT DELETE ON public.order_files TO swiftpress_file_removal_owner;
GRANT SELECT (file_id) ON public.file_analyses TO swiftpress_file_removal_owner;
GRANT SELECT (submission_id,target_file_id) ON public.submission_finishing_items
  TO swiftpress_file_removal_owner;
GRANT SELECT (submission_id) ON public.submission_cost_items,
  public.submission_tarpaulin_details,public.submission_tarpaulin_addons,
  public.orders,public.payments TO swiftpress_file_removal_owner;
GRANT SELECT (bucket_id,name,metadata) ON storage.objects TO swiftpress_file_removal_owner;
GRANT SELECT (code,maximum_files,maximum_file_size_bytes)
  ON public.public_service_catalog TO swiftpress_file_removal_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.validate_guest_access_token(uuid,text)
  TO swiftpress_file_removal_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request()
  TO swiftpress_file_removal_owner;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

CREATE POLICY order_submissions_file_removal_read ON public.order_submissions
  FOR SELECT TO swiftpress_file_removal_owner
  USING (status='draft' AND (branch_locked_at IS NOT NULL OR order_type='walk_in') AND
    configuration_locked_at IS NULL AND order_type IN ('registered','walk_in'));
CREATE POLICY order_submissions_file_removal_lock ON public.order_submissions
  FOR UPDATE TO swiftpress_file_removal_owner
  USING (status='draft' AND (branch_locked_at IS NOT NULL OR order_type='walk_in') AND
    configuration_locked_at IS NULL AND order_type IN ('registered','walk_in'))
  WITH CHECK (status='draft' AND (branch_locked_at IS NOT NULL OR order_type='walk_in') AND
    configuration_locked_at IS NULL AND order_type IN ('registered','walk_in'));
CREATE POLICY order_files_file_removal_read ON public.order_files
  FOR SELECT TO swiftpress_file_removal_owner
  USING (order_id IS NULL AND storage_scope IN ('registered','walk_in_temporary')
    AND EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY order_files_file_removal_update ON public.order_files
  FOR UPDATE TO swiftpress_file_removal_owner
  USING (order_id IS NULL AND (deleted_at IS NULL OR
    deletion_reason='customer_removed_before_proceed') AND
    EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id))
  WITH CHECK (order_id IS NULL AND deleted_at IS NOT NULL AND
    deletion_reason='customer_removed_before_proceed' AND retention_delete_at IS NULL
    AND EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY order_files_file_removal_delete ON public.order_files
  FOR DELETE TO swiftpress_file_removal_owner
  USING (order_id IS NULL AND deleted_at IS NOT NULL AND
    deletion_reason='customer_removed_before_proceed' AND
    EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY order_files_file_removal_staged_claim ON public.order_files
  FOR INSERT TO swiftpress_file_removal_owner
  WITH CHECK (storage_scope='walk_in_temporary' AND order_id IS NULL AND
    original_bucket='order-files' AND validation_status='pending' AND
    deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed' AND
    retention_delete_at IS NULL AND cleanup_claimed_at IS NULL AND
    cleanup_claim_id IS NULL AND preview_bucket IS NULL AND
    preview_object_path IS NULL AND page_count IS NULL AND sha256_hex IS NULL AND
    original_object_path=(SELECT pg_catalog.format('walk-in/%s/%s/%s',
      s.guest_session_id,submission_id,file_sequence)
      FROM public.order_submissions s WHERE s.id=submission_id AND
      s.order_type='walk_in' AND s.customer_id IS NULL));

CREATE POLICY file_analyses_file_removal_read ON public.file_analyses
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_files f WHERE f.id=file_id));
CREATE POLICY submission_finishing_file_removal_read ON public.submission_finishing_items
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY submission_cost_file_removal_read ON public.submission_cost_items
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY submission_tarpaulin_details_file_removal_read ON public.submission_tarpaulin_details
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY submission_tarpaulin_addons_file_removal_read ON public.submission_tarpaulin_addons
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY orders_file_removal_read ON public.orders
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY payments_file_removal_read ON public.payments
  FOR SELECT TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY storage_objects_file_removal_read ON storage.objects
  FOR SELECT TO swiftpress_file_removal_owner
  USING (bucket_id='order-files' AND
    (name LIKE 'registered/%' OR name LIKE 'walk-in/%' OR
     name LIKE 'validation-previews/registered/%'));

-- Keep active-row limits unchanged. Only a row already retired for this exact
-- cleanup purpose may bypass the active admission checks.
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.validate_service_file_limit()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path=pg_catalog AS $function$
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
  IF NEW.file_sequence>v_maximum_files THEN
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
END $function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- Internal checker. Only the service-role wrappers below are exposed.
CREATE FUNCTION public.customer_draft_file_removal_core(
  p_operation text,p_actor text,p_customer_id uuid,p_session_id uuid,
  p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog
AS $function$
DECLARE s record; f record; c jsonb; expected_path text; preview_path text;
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
  IF f.order_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files' OR
    f.original_object_path IS DISTINCT FROM expected_path OR
    f.storage_scope::text IS DISTINCT FROM
      (CASE WHEN p_actor='guest' THEN 'walk_in_temporary' ELSE 'registered' END) OR
    f.cleanup_claimed_at IS NOT NULL OR f.cleanup_claim_id IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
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
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'swiftpress:order-files:'||expected_path,0));
    IF EXISTS (SELECT 1 FROM storage.objects o
      WHERE o.bucket_id='order-files' AND o.name IN (expected_path,preview_path)) THEN
      RETURN pg_catalog.jsonb_build_object('status','retryable');
    END IF;
    DELETE FROM public.order_files x WHERE x.id=f.id;
    RETURN pg_catalog.jsonb_build_object('status','removed');
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','prepared','file_id',f.id,
    'submission_id',s.id,'file_sequence',f.file_sequence,
    'storage_scope',f.storage_scope,'original_bucket','order-files',
    'original_object_path',expected_path,'preview_bucket',
    CASE WHEN preview_path IS NULL THEN NULL ELSE 'order-files' END,
    'preview_object_path',preview_path);
END $function$;

CREATE FUNCTION public.prepare_registered_customer_draft_file_removal(
  p_customer_id uuid,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
  SELECT public.customer_draft_file_removal_core('prepare','registered',$1,NULL,NULL,$2,$3)
$f$;
CREATE FUNCTION public.finalize_registered_customer_draft_file_removal(
  p_customer_id uuid,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
  SELECT public.customer_draft_file_removal_core('finalize','registered',$1,NULL,NULL,$2,$3)
$f$;
CREATE FUNCTION public.prepare_guest_draft_file_removal(
  p_session_id uuid,p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
  SELECT public.customer_draft_file_removal_core('prepare','guest',NULL,$1,$2,$3,$4)
$f$;
CREATE FUNCTION public.finalize_guest_draft_file_removal(
  p_session_id uuid,p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
  SELECT public.customer_draft_file_removal_core('finalize','guest',NULL,$1,$2,$3,$4)
$f$;

CREATE FUNCTION public.claim_guest_unregistered_staged_upload_cleanup(
  p_session_id uuid,p_access_token text,p_submission_id uuid,p_object_name text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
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
      RETURN pg_catalog.jsonb_build_object('status','claimed','file_id',f.id,
        'submission_id',s.id,'file_sequence',seq,'storage_scope','walk_in_temporary',
        'original_bucket','order-files','original_object_path',p_object_name,
        'preview_bucket',NULL,'preview_object_path',NULL);
    END IF;
    IF f.deleted_at IS NULL OR
       f.deletion_reason='customer_removed_before_proceed' THEN
      RETURN pg_catalog.jsonb_build_object('status','registered','file_id',f.id);
    END IF;
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  SELECT x.metadata INTO o FROM storage.objects x
    WHERE x.bucket_id='order-files' AND x.name=p_object_name;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','already_absent'); END IF;
  IF o.metadata->>'size' ~ '^[1-9][0-9]{0,17}$' THEN
    safe_size:=(o.metadata->>'size')::bigint;
  END IF;
  file_id:=pg_catalog.gen_random_uuid();
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
    original_file_name,mime_type,extension,size_bytes,original_bucket,
    original_object_path,validation_status,deleted_at,deletion_reason,
    retention_delete_at)
  VALUES(file_id,s.id,seq,'walk_in_temporary','Canceled staged upload',
    'application/octet-stream','bin',safe_size,'order-files',p_object_name,
    'pending',pg_catalog.clock_timestamp(),'customer_removed_before_proceed',NULL);
  RETURN pg_catalog.jsonb_build_object('status','claimed','file_id',file_id,
    'submission_id',s.id,'file_sequence',seq,'storage_scope','walk_in_temporary',
    'original_bucket','order-files','original_object_path',p_object_name,
    'preview_bucket',NULL,'preview_object_path',NULL);
END $function$;

-- Temporary owner membership is needed only to transfer the new functions.
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
GRANT swiftpress_file_removal_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)
  OWNER TO swiftpress_file_removal_owner;
ALTER FUNCTION public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid)
  OWNER TO swiftpress_file_removal_owner;
ALTER FUNCTION public.finalize_registered_customer_draft_file_removal(uuid,uuid,uuid)
  OWNER TO swiftpress_file_removal_owner;
ALTER FUNCTION public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid)
  OWNER TO swiftpress_file_removal_owner;
ALTER FUNCTION public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid)
  OWNER TO swiftpress_file_removal_owner;
ALTER FUNCTION public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)
  OWNER TO swiftpress_file_removal_owner;
SET ROLE swiftpress_file_removal_owner;
REVOKE ALL ON FUNCTION
  public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid),
  public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid),
  public.finalize_registered_customer_draft_file_removal(uuid,uuid,uuid),
  public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid),
  public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid),
  public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION
  public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid),
  public.finalize_registered_customer_draft_file_removal(uuid,uuid,uuid),
  public.prepare_guest_draft_file_removal(uuid,text,uuid,uuid),
  public.finalize_guest_draft_file_removal(uuid,text,uuid,uuid),
  public.claim_guest_unregistered_staged_upload_cleanup(uuid,text,uuid,text)
  TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres;

GRANT SELECT (deletion_reason) ON public.order_files TO swiftpress_function_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_upload_context(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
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
          file_record.validation_status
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
  IF pg_catalog.jsonb_array_length(v_pending_removals)>0 THEN
    v_next_file_sequence:=NULL;
    v_next_storage_object_name:=NULL;
  ELSE
  -- Select the lowest currently unoccupied physical file slot.
  --
  -- This intentionally does not use MAX(file_sequence) + 1.
  -- A caller may already have an occupied later slot, and the
  -- UNIQUE(submission_id,file_sequence) contract means only an
  -- actually unused slot is safe to propose.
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

  RETURN jsonb_build_object(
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
$function$;

CREATE OR REPLACE FUNCTION public.get_guest_upload_context(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER VOLATILE SET search_path=pg_catalog AS $f$
DECLARE s record; c jsonb; result jsonb; next_seq integer; pending_count integer;
BEGIN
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
  IF pending_count=0 THEN
  SELECT slot.file_sequence INTO next_seq
    FROM pg_catalog.generate_series(1,(SELECT v.maximum_files FROM public.public_service_catalog v
      WHERE v.code=s.service_code AND v.allows_walk_in_orders)) slot(file_sequence)
    WHERE NOT EXISTS (SELECT 1 FROM public.order_files f
      WHERE f.submission_id=s.id AND f.file_sequence=slot.file_sequence)
    ORDER BY slot.file_sequence LIMIT 1;
  END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'branch_id',s.branch_id,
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
END;$f$;
CREATE OR REPLACE FUNCTION public.register_guest_staged_file(
  p_session_id uuid,
  p_access_token text,
  p_object_name text,
  p_original_file_name text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE c jsonb; parts text[]; s record; v record; o record; seq integer; ext text;
  file_id uuid:=pg_catalog.gen_random_uuid();
BEGIN
  c:=public.validate_guest_access_token($1,$2); parts:=pg_catalog.string_to_array($3,'/');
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
  IF NOT FOUND OR seq>v.maximum_files OR NOT ext=ANY(v.allowed_extensions) THEN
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
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
    original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
  VALUES(file_id,s.id,seq,'walk_in_temporary',$4,lower(btrim(o.metadata->>'mimetype')),
    ext,(o.metadata->>'size')::bigint,'order-files',$3);
  RETURN file_id;
END;$f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- A customer-removal tombstone can outlive the Guest credential. Preserve the
-- historical claim pair while allowing only this exact retired state to be
-- claimed by trusted terminal cleanup.
ALTER TABLE public.order_files DROP CONSTRAINT order_files_cleanup_claim_deleted_check;
ALTER TABLE public.order_files ADD CONSTRAINT order_files_cleanup_claim_deleted_check
  CHECK (deleted_at IS NULL OR (cleanup_claimed_at IS NULL AND cleanup_claim_id IS NULL)
    OR deletion_reason='customer_removed_before_proceed');

GRANT SELECT (id,status,sanitized_at,submission_expires_at,fallback_expires_at)
  ON public.guest_sessions TO swiftpress_file_removal_owner;
GRANT UPDATE (cleanup_claimed_at,cleanup_claim_id)
  ON public.order_files TO swiftpress_file_removal_owner;
CREATE POLICY guest_sessions_file_removal_terminal_read ON public.guest_sessions
  FOR SELECT TO swiftpress_file_removal_owner USING (true);
CREATE POLICY order_submissions_file_removal_terminal_read ON public.order_submissions
  FOR SELECT TO swiftpress_file_removal_owner
  USING (order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL
    AND status IN ('draft','expired'));
CREATE POLICY order_submissions_file_removal_terminal_lock ON public.order_submissions
  FOR UPDATE TO swiftpress_file_removal_owner
  USING (order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL
    AND status IN ('draft','expired'))
  WITH CHECK (order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL
    AND status IN ('draft','expired'));

-- Trigger guard shares the submission row lock with removal preparation, so
-- configuration and retirement cannot each pass an independent stale read.
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
GRANT swiftpress_file_removal_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_file_removal_owner;
CREATE FUNCTION public.guard_customer_removal_pending_continuation()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_submission_id uuid;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN
    v_submission_id:=NEW.id;
  ELSE
    v_submission_id:=NEW.submission_id;
    PERFORM 1 FROM public.order_submissions s WHERE s.id=v_submission_id FOR UPDATE;
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=v_submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed') THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before continuing'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END $function$;
CREATE FUNCTION public.guard_customer_removal_pending_active_file()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
  IF NEW.deleted_at IS NOT NULL THEN RETURN NEW; END IF;
  PERFORM 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=NEW.submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed') THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before uploading'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION public.guard_customer_removal_pending_continuation()
  FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.guard_customer_removal_pending_active_file()
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.guard_customer_removal_pending_continuation() TO postgres;
GRANT EXECUTE ON FUNCTION public.guard_customer_removal_pending_active_file() TO postgres;
RESET ROLE;
CREATE TRIGGER guard_customer_removal_pending_submission_configuration
  BEFORE UPDATE OF service_code,quantity,photo_option_id,photo_material,
    calculation_snapshot,configuration_locked_at ON public.order_submissions
  FOR EACH ROW EXECUTE FUNCTION public.guard_customer_removal_pending_continuation();
CREATE TRIGGER guard_customer_removal_pending_tarpaulin_detail
  BEFORE INSERT OR UPDATE ON public.submission_tarpaulin_details
  FOR EACH ROW EXECUTE FUNCTION public.guard_customer_removal_pending_continuation();
CREATE TRIGGER guard_customer_removal_pending_tarpaulin_addon
  BEFORE INSERT OR UPDATE ON public.submission_tarpaulin_addons
  FOR EACH ROW EXECUTE FUNCTION public.guard_customer_removal_pending_continuation();
CREATE TRIGGER guard_customer_removal_pending_order
  BEFORE INSERT OR UPDATE OF submission_id ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.guard_customer_removal_pending_continuation();
CREATE TRIGGER guard_customer_removal_pending_active_file
  BEFORE INSERT ON public.order_files
  FOR EACH ROW EXECUTE FUNCTION public.guard_customer_removal_pending_active_file();
SET ROLE swiftpress_file_removal_owner;
REVOKE EXECUTE ON FUNCTION public.guard_customer_removal_pending_continuation() FROM postgres;
REVOKE EXECUTE ON FUNCTION public.guard_customer_removal_pending_active_file() FROM postgres;
RESET ROLE;

SET ROLE swiftpress_file_removal_owner;
CREATE FUNCTION public.guest_customer_removed_cleanup_eligible(p_file_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
  SELECT EXISTS (
    SELECT 1 FROM public.order_files f
    JOIN public.order_submissions s ON s.id=f.submission_id
    JOIN public.guest_sessions g ON g.id=s.guest_session_id
    WHERE f.id=p_file_id AND f.deleted_at IS NOT NULL
      AND f.deletion_reason='customer_removed_before_proceed' AND f.order_id IS NULL
      AND f.storage_scope='walk_in_temporary' AND f.original_bucket='order-files'
      AND f.original_object_path=pg_catalog.format('walk-in/%s/%s/%s',g.id,s.id,f.file_sequence)
      AND ((f.preview_bucket IS NULL AND f.preview_object_path IS NULL) OR
        (f.preview_bucket='order-files' AND f.preview_object_path=
          pg_catalog.format('validation-previews/registered/%s/%s.pdf',s.id,f.id)))
      AND s.order_type='walk_in' AND s.customer_id IS NULL
      AND s.service_code IN ('book_binding','bw_print','colored_print','photo_print')
      AND s.status IN ('draft','expired') AND s.configuration_locked_at IS NULL
      AND (g.status='terminated' OR g.sanitized_at IS NOT NULL OR
        (g.status='open' AND g.submission_expires_at<=pg_catalog.clock_timestamp()) OR
        (g.status='anchored' AND g.fallback_expires_at<=pg_catalog.clock_timestamp()) OR
        s.expires_at<=pg_catalog.clock_timestamp())
      AND s.photo_option_id IS NULL
      AND NOT (s.calculation_snapshot ?| ARRAY['draft_photo_configuration',
        'photo_configuration','draft_tarpaulin_configuration','tarpaulin_configuration'])
      AND NOT EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_finishing_items i WHERE i.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_cost_items i WHERE i.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_tarpaulin_details d WHERE d.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_tarpaulin_addons a WHERE a.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)
  )
$f$;

CREATE FUNCTION public.claim_guest_customer_removed_file_cleanup(p_limit integer DEFAULT 25)
RETURNS TABLE(file_id uuid,cleanup_claim_id uuid,guest_session_id uuid,
  submission_id uuid,file_sequence integer,original_bucket text,
  original_object_path text,preview_bucket text,preview_object_path text)
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
SET statement_timeout='60s' AS $function$
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted Guest cleanup required' USING ERRCODE='42501';
  END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>100 THEN
    RAISE EXCEPTION 'Invalid Guest cleanup batch size' USING ERRCODE='22023';
  END IF;
  RETURN QUERY WITH eligible AS (
    SELECT f.id FROM public.order_files f
    WHERE public.guest_customer_removed_cleanup_eligible(f.id)
      AND (f.cleanup_claimed_at IS NULL OR
        f.cleanup_claimed_at<=pg_catalog.clock_timestamp()-interval '15 minutes')
    ORDER BY f.deleted_at,f.id LIMIT p_limit FOR UPDATE OF f SKIP LOCKED
  ), claimed AS (
    UPDATE public.order_files f SET cleanup_claimed_at=pg_catalog.clock_timestamp(),
      cleanup_claim_id=pg_catalog.gen_random_uuid() FROM eligible e
    WHERE f.id=e.id AND public.guest_customer_removed_cleanup_eligible(f.id)
    RETURNING f.id,f.cleanup_claim_id,f.submission_id,f.file_sequence,
      f.original_bucket,f.original_object_path,f.preview_bucket,f.preview_object_path
  )
  SELECT f.id,f.cleanup_claim_id,s.guest_session_id,s.id,f.file_sequence,
    f.original_bucket,f.original_object_path,f.preview_bucket,f.preview_object_path
  FROM claimed f JOIN public.order_submissions s ON s.id=f.submission_id;
END $function$;

CREATE FUNCTION public.release_guest_customer_removed_file_cleanup(
  p_file_id uuid,p_cleanup_claim_id uuid)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted Guest cleanup required' USING ERRCODE='42501';
  END IF;
  UPDATE public.order_files f SET cleanup_claimed_at=NULL,cleanup_claim_id=NULL
  WHERE f.id=p_file_id AND f.cleanup_claim_id=p_cleanup_claim_id
    AND f.cleanup_claimed_at IS NOT NULL AND f.deleted_at IS NOT NULL
    AND f.deletion_reason='customer_removed_before_proceed' AND f.order_id IS NULL;
  RETURN FOUND;
END $function$;

CREATE FUNCTION public.finalize_guest_customer_removed_file_cleanup(
  p_file_id uuid,p_cleanup_claim_id uuid)
RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE f record;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted Guest cleanup required' USING ERRCODE='42501';
  END IF;
  SELECT x.id,x.submission_id,x.original_bucket,x.original_object_path,
    x.preview_bucket,x.preview_object_path,x.cleanup_claim_id,x.cleanup_claimed_at
  INTO f FROM public.order_files x WHERE x.id=p_file_id FOR UPDATE;
  IF NOT FOUND OR f.cleanup_claim_id IS DISTINCT FROM p_cleanup_claim_id OR
    f.cleanup_claimed_at IS NULL OR
    NOT public.guest_customer_removed_cleanup_eligible(p_file_id) THEN RETURN false; END IF;
  PERFORM 1 FROM public.order_submissions s WHERE s.id=f.submission_id FOR UPDATE;
  IF NOT public.guest_customer_removed_cleanup_eligible(p_file_id) THEN RETURN false; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:order-files:'||f.original_object_path,0));
  IF EXISTS (SELECT 1 FROM storage.objects o WHERE o.bucket_id=f.original_bucket
      AND o.name=f.original_object_path) OR
     (f.preview_object_path IS NOT NULL AND EXISTS
       (SELECT 1 FROM storage.objects o WHERE o.bucket_id=f.preview_bucket
         AND o.name=f.preview_object_path)) THEN RETURN false; END IF;
  DELETE FROM public.order_files x WHERE x.id=p_file_id
    AND x.cleanup_claim_id=p_cleanup_claim_id AND x.deleted_at IS NOT NULL
    AND x.deletion_reason='customer_removed_before_proceed' AND x.order_id IS NULL;
  RETURN FOUND;
END $function$;
REVOKE ALL ON FUNCTION public.guest_customer_removed_cleanup_eligible(uuid),
  public.claim_guest_customer_removed_file_cleanup(integer),
  public.release_guest_customer_removed_file_cleanup(uuid,uuid),
  public.finalize_guest_customer_removed_file_cleanup(uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_guest_customer_removed_file_cleanup(integer),
  public.release_guest_customer_removed_file_cleanup(uuid,uuid),
  public.finalize_guest_customer_removed_file_cleanup(uuid,uuid) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres;

COMMIT;
