-- Forward-only canonical DOCX-to-PDF production artifact contract.
-- Historical locked rows remain nullable and unchanged.

ALTER TABLE public.order_files
ADD COLUMN canonical_sha256_hex text;

ALTER TABLE public.order_files
ADD CONSTRAINT order_files_canonical_sha256_check
CHECK (
  canonical_sha256_hex IS NULL
  OR canonical_sha256_hex ~ '^[0-9a-f]{64}$'
);

GRANT SELECT (canonical_sha256_hex) ON public.order_files
TO swiftpress_file_validation_owner,
   swiftpress_file_analysis_owner,
   swiftpress_registered_order_owner;

GRANT UPDATE (canonical_sha256_hex) ON public.order_files
TO swiftpress_file_validation_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_validation_owner;
GRANT swiftpress_file_validation_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_validation_owner;

CREATE FUNCTION public.get_registered_customer_canonical_artifact_state(p_file_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  SELECT pg_catalog.jsonb_build_object(
    'file_id', file_record.id,
    'canonical_sha256_hex', file_record.canonical_sha256_hex
  ) INTO v_result
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id=file_record.submission_id
  WHERE file_record.id=p_file_id
    AND file_record.storage_scope='registered'
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL
    AND submission_record.order_type='registered'
    AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact state is unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.record_registered_customer_canonical_artifact(
  p_file_id uuid,
  p_expected_original_object_path text,
  p_canonical_sha256_hex text
)
RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_file record;
  v_bucket text;
  v_path text;
BEGIN
  IF p_canonical_sha256_hex IS NULL
     OR p_canonical_sha256_hex !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact fingerprint is invalid' USING ERRCODE='22023';
  END IF;

  SELECT file_record.id,file_record.extension,file_record.mime_type,
    file_record.sha256_hex,file_record.page_count,file_record.original_bucket,
    file_record.original_object_path,file_record.preview_bucket,
    file_record.preview_object_path,file_record.preview_generated_at,
    file_record.canonical_sha256_hex
  INTO v_file
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id=file_record.submission_id
  WHERE file_record.id=p_file_id
    AND file_record.original_object_path=p_expected_original_object_path
    AND file_record.storage_scope='registered'
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status='valid'
    AND file_record.sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND submission_record.order_type='registered'
    AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE OF file_record;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress file is not eligible for canonical artifact completion' USING ERRCODE='P0002';
  END IF;

  IF v_file.extension='pdf' AND v_file.mime_type='application/pdf' THEN
    IF p_canonical_sha256_hex<>v_file.sha256_hex THEN
      RAISE EXCEPTION 'SwiftPress uploaded PDF fingerprint is inconsistent' USING ERRCODE='55000';
    END IF;
    v_bucket:=v_file.original_bucket;
    v_path:=v_file.original_object_path;
  ELSIF v_file.extension='docx'
    AND v_file.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    AND v_file.preview_bucket IS NOT NULL
    AND v_file.preview_object_path IS NOT NULL
    AND v_file.preview_generated_at IS NOT NULL THEN
    v_bucket:=v_file.preview_bucket;
    v_path:=v_file.preview_object_path;
  ELSE
    RAISE EXCEPTION 'SwiftPress canonical artifact format metadata is inconsistent' USING ERRCODE='55000';
  END IF;

  PERFORM 1 FROM storage.buckets AS bucket_record
  WHERE bucket_record.id=v_bucket AND bucket_record.public=false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact bucket is unavailable or public' USING ERRCODE='55000';
  END IF;
  PERFORM 1 FROM storage.objects AS object_record
  WHERE object_record.bucket_id=v_bucket AND object_record.name=v_path;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact object is unavailable' USING ERRCODE='55000';
  END IF;

  IF v_file.canonical_sha256_hex IS NOT NULL THEN
    IF v_file.canonical_sha256_hex<>p_canonical_sha256_hex THEN
      RAISE EXCEPTION 'SwiftPress canonical artifact cannot be substituted' USING ERRCODE='55000';
    END IF;
    RETURN v_file.id;
  END IF;

  UPDATE public.order_files
  SET canonical_sha256_hex=p_canonical_sha256_hex
  WHERE id=v_file.id AND canonical_sha256_hex IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact changed concurrently' USING ERRCODE='40001';
  END IF;
  RETURN v_file.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_registered_customer_canonical_artifact_state(uuid),
  public.record_registered_customer_canonical_artifact(uuid,text,text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_canonical_artifact_state(uuid),
  public.record_registered_customer_canonical_artifact(uuid,text,text)
TO service_role;

RESET ROLE;
REVOKE swiftpress_file_validation_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_validation_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.get_registered_customer_canonical_analysis_artifact(p_analysis_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  SELECT pg_catalog.jsonb_build_object(
    'file_id',file_record.id,
    'extension',file_record.extension,
    'canonical_bucket',CASE file_record.extension WHEN 'pdf' THEN file_record.original_bucket ELSE file_record.preview_bucket END,
    'canonical_object_path',CASE file_record.extension WHEN 'pdf' THEN file_record.original_object_path ELSE file_record.preview_object_path END,
    'canonical_mime_type','application/pdf',
    'canonical_sha256_hex',file_record.canonical_sha256_hex,
    'canonical_page_count',file_record.page_count
  ) INTO v_result
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id
  WHERE analysis_record.id=p_analysis_id
    AND analysis_record.status='processing'
    AND analysis_record.service_code IN ('bw_print','colored_print','book_binding')
    AND file_record.extension IN ('pdf','docx')
    AND file_record.validation_status='valid'
    AND file_record.canonical_sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND file_record.order_id IS NULL AND file_record.deleted_at IS NULL
    AND submission_record.status='draft'
    AND submission_record.configuration_locked_at IS NULL
    AND CASE file_record.extension
      WHEN 'pdf' THEN file_record.mime_type='application/pdf'
        AND file_record.canonical_sha256_hex=file_record.sha256_hex
        AND file_record.original_bucket IS NOT NULL AND file_record.original_object_path IS NOT NULL
      WHEN 'docx' THEN file_record.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        AND file_record.preview_bucket IS NOT NULL AND file_record.preview_object_path IS NOT NULL
        AND file_record.preview_generated_at IS NOT NULL
      ELSE false END;
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical analysis artifact is unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_registered_customer_canonical_analysis_artifact(uuid)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_canonical_analysis_artifact(uuid)
TO service_role;

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.enrich_canonical_artifact_snapshot()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_file jsonb; v_row public.order_files%ROWTYPE; v_files jsonb:='[]'::jsonb; v_count integer:=0;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.services AS service_record
    WHERE service_record.code=NEW.service_code
      AND service_record.requires_afa=true
      AND service_record.allowed_extensions @> ARRAY['docx']::text[]
  ) THEN
    RETURN NEW;
  END IF;
  IF NEW.configuration_locked_at IS NOT NULL
     OR NEW.calculation_snapshot IS NOT DISTINCT FROM OLD.calculation_snapshot
     OR pg_catalog.jsonb_typeof(NEW.calculation_snapshot->'files')<>'array'
     OR pg_catalog.jsonb_array_length(NEW.calculation_snapshot->'files')=0
     OR NOT EXISTS (
       SELECT 1 FROM public.order_files AS candidate
       WHERE candidate.submission_id=NEW.id
         AND candidate.deleted_at IS NULL
         AND candidate.extension IN ('pdf','docx')
     ) THEN
    RETURN NEW;
  END IF;
  FOR v_file IN SELECT value FROM pg_catalog.jsonb_array_elements(NEW.calculation_snapshot->'files') LOOP
    SELECT * INTO v_row FROM public.order_files
    WHERE id=(v_file->>'file_id')::uuid AND submission_id=NEW.id AND deleted_at IS NULL;
    IF NOT FOUND OR v_row.validation_status<>'valid' OR v_row.canonical_sha256_hex IS NULL OR v_row.page_count IS NULL THEN
      RETURN NEW;
    END IF;
    IF v_row.extension='pdf' AND v_row.mime_type='application/pdf' AND v_row.canonical_sha256_hex=v_row.sha256_hex THEN
      NULL;
    ELSIF v_row.extension='docx'
      AND v_row.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
      AND v_row.preview_bucket IS NOT NULL AND v_row.preview_object_path IS NOT NULL THEN
      NULL;
    ELSE
      RETURN NEW;
    END IF;
    v_files:=v_files||pg_catalog.jsonb_build_array(v_file||pg_catalog.jsonb_build_object(
      'canonical_artifact_contract',1,
      'canonical_object_identity_sha256',pg_catalog.encode(extensions.digest(
        pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_bucket ELSE v_row.preview_bucket END),'UTF8')||
        pg_catalog.decode('00','hex')||
        pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_object_path ELSE v_row.preview_object_path END),'UTF8'),
        'sha256'),'hex'),
      'canonical_mime_type','application/pdf',
      'canonical_sha256_hex',v_row.canonical_sha256_hex,
      'canonical_page_count',v_row.page_count
    ));
    v_count:=v_count+1;
  END LOOP;
  IF v_count=0 OR v_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=NEW.id AND deleted_at IS NULL) THEN
    RETURN NEW;
  END IF;
  NEW.calculation_snapshot:=pg_catalog.jsonb_set(NEW.calculation_snapshot,'{files}',v_files,false);
  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.enforce_canonical_artifact_lock()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_row public.order_files%ROWTYPE; v_identity text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.services AS service_record
    WHERE service_record.code=NEW.service_code
      AND service_record.requires_afa=true
      AND service_record.allowed_extensions @> ARRAY['docx']::text[]
  ) THEN
    RETURN NEW;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.order_files AS candidate
    WHERE candidate.submission_id=NEW.id
      AND candidate.deleted_at IS NULL
      AND candidate.extension IN ('pdf','docx')
  ) THEN
    RETURN NEW;
  END IF;
  IF OLD.configuration_locked_at IS NOT NULL OR NEW.configuration_locked_at IS NULL THEN RETURN NEW; END IF;
  FOR v_row IN SELECT * FROM public.order_files WHERE submission_id=NEW.id AND deleted_at IS NULL LOOP
    IF v_row.canonical_sha256_hex IS NULL THEN
      RAISE EXCEPTION 'SwiftPress canonical production artifact fingerprint is unavailable' USING ERRCODE='55000';
    END IF;
    v_identity:=pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_bucket ELSE v_row.preview_bucket END),'UTF8')||
      pg_catalog.decode('00','hex')||
      pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_object_path ELSE v_row.preview_object_path END),'UTF8'),
      'sha256'),'hex');
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(NEW.calculation_snapshot->'files') AS snapshot(value)
      WHERE snapshot.value->>'file_id'=v_row.id::text
        AND snapshot.value->>'canonical_artifact_contract'='1'
        AND snapshot.value->>'canonical_object_identity_sha256'=v_identity
        AND snapshot.value->>'canonical_mime_type'='application/pdf'
        AND snapshot.value->>'canonical_sha256_hex'=v_row.canonical_sha256_hex
        AND (snapshot.value->>'canonical_page_count')::integer=v_row.page_count) THEN
      RAISE EXCEPTION 'SwiftPress Proceed canonical artifact identity is inconsistent' USING ERRCODE='55000';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.prevent_locked_canonical_artifact_mutation()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
BEGIN
  IF EXISTS (SELECT 1 FROM public.order_submissions WHERE id=OLD.submission_id AND configuration_locked_at IS NOT NULL)
     OR OLD.order_id IS NOT NULL THEN
    RAISE EXCEPTION 'SwiftPress locked canonical production artifacts cannot be changed' USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END;
$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

CREATE TRIGGER canonical_10_enrich_artifact_snapshot
BEFORE UPDATE OF calculation_snapshot ON public.order_submissions
FOR EACH ROW EXECUTE FUNCTION public.enrich_canonical_artifact_snapshot();

CREATE TRIGGER canonical_20_enforce_artifact_lock
BEFORE UPDATE OF configuration_locked_at ON public.order_submissions
FOR EACH ROW EXECUTE FUNCTION public.enforce_canonical_artifact_lock();

CREATE TRIGGER prevent_locked_canonical_artifact_mutation
BEFORE UPDATE OF canonical_sha256_hex,sha256_hex,page_count,original_bucket,original_object_path,preview_bucket,preview_object_path,preview_generated_at
ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.prevent_locked_canonical_artifact_mutation();

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.can_view_canonical_artifact(p_file_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
  SELECT COALESCE(EXISTS(
    SELECT 1 FROM public.order_files AS f
    JOIN public.order_submissions AS s ON s.id=f.submission_id
    JOIN public.services AS service_record ON service_record.code=s.service_code
    LEFT JOIN public.orders AS o ON o.id=f.order_id
    WHERE f.id=p_file_id AND f.deleted_at IS NULL AND f.validation_status='valid'
      AND f.canonical_sha256_hex IS NOT NULL AND f.page_count>0
      AND (
        (public.current_user_role()='customer' AND (
          (s.customer_id=public.current_profile_id() AND s.status='draft' AND s.configuration_locked_at IS NULL
            AND (service_record.requires_afa=false OR EXISTS(SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id AND a.status='completed' AND a.total_pages=f.page_count)))
          OR (s.customer_id=public.current_profile_id() AND s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL
            AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(s.calculation_snapshot->'files') x(value)
              WHERE x.value->>'file_id'=f.id::text AND x.value->>'canonical_sha256_hex'=f.canonical_sha256_hex))
          OR (o.customer_id=public.current_profile_id() AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(o.pricing_snapshot->'files') x(value)
            WHERE x.value->>'file_id'=f.id::text AND x.value->>'canonical_sha256_hex'=f.canonical_sha256_hex))
        ))
        OR (public.current_user_role()='branch_admin' AND o.branch_id=public.current_branch_id()
          AND o.status IN ('confirmed','processing','ready_for_claiming','completed')
          AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(o.pricing_snapshot->'files') x(value)
            WHERE x.value->>'file_id'=f.id::text AND x.value->>'canonical_sha256_hex'=f.canonical_sha256_hex))
      )
  ),false)
$function$;

CREATE FUNCTION public.get_branch_order_canonical_files(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin' OR public.current_branch_id() IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Secure File Viewer requires an assigned Branch Admin' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name) ORDER BY f.file_sequence)
  INTO v_result FROM public.order_files f JOIN public.orders o ON o.id=f.order_id
  WHERE o.id=p_order_id AND o.branch_id=public.current_branch_id()
    AND o.status IN ('confirmed','processing','ready_for_claiming','completed')
    AND f.deleted_at IS NULL AND f.canonical_sha256_hex IS NOT NULL
    AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(o.pricing_snapshot->'files') x(value)
      WHERE x.value->>'file_id'=f.id::text AND x.value->>'canonical_sha256_hex'=f.canonical_sha256_hex);
  RETURN COALESCE(v_result,'[]'::jsonb);
END;
$function$;

REVOKE ALL ON FUNCTION public.can_view_canonical_artifact(uuid), public.get_branch_order_canonical_files(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_view_canonical_artifact(uuid), public.get_branch_order_canonical_files(uuid)
TO authenticated;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
