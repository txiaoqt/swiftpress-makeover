-- Resolve a canonical artifact only for the protected server-side viewer route.
-- Customer and Branch Admin authorization remains in can_view_canonical_artifact().

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_canonical_artifact_for_secure_viewer(p_file_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_artifact jsonb;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'id', file_record.id,
    'extension', file_record.extension,
    'mime_type', file_record.mime_type,
    'sha256_hex', file_record.sha256_hex,
    'canonical_sha256_hex', file_record.canonical_sha256_hex,
    'original_bucket', file_record.original_bucket,
    'original_object_path', file_record.original_object_path,
    'preview_bucket', file_record.preview_bucket,
    'preview_object_path', file_record.preview_object_path,
    'page_count', file_record.page_count
  )
  INTO v_artifact
  FROM public.order_files AS file_record
  WHERE file_record.id = p_file_id
    AND file_record.storage_scope = 'registered'
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status = 'valid'
    AND file_record.canonical_sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND CASE file_record.extension
      WHEN 'pdf' THEN
        file_record.mime_type = 'application/pdf'
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND file_record.original_bucket IS NOT NULL
        AND file_record.original_object_path IS NOT NULL
      WHEN 'docx' THEN
        file_record.mime_type = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        AND file_record.preview_bucket IS NOT NULL
        AND file_record.preview_object_path IS NOT NULL
        AND file_record.preview_generated_at IS NOT NULL
      ELSE false
    END;

  IF v_artifact IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical viewer artifact is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_artifact;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_canonical_artifact_for_secure_viewer(uuid)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_canonical_artifact_for_secure_viewer(uuid)
TO service_role;

COMMENT ON FUNCTION public.get_canonical_artifact_for_secure_viewer(uuid) IS
  'Returns trusted canonical artifact identity only to the protected server-side viewer after separate customer or Branch Admin authorization.';

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
