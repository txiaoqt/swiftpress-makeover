-- Permit the isolated secure-viewer function owner to resolve only trusted
-- canonical rows when invoked through the service-role-only RPC boundary.

CREATE POLICY order_files_canonical_secure_viewer_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  (
    COALESCE(
      NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb ->> 'role'
  ) = 'service_role'
  AND storage_scope = 'registered'
  AND deleted_at IS NULL
  AND validation_status = 'valid'
  AND canonical_sha256_hex IS NOT NULL
  AND page_count > 0
  AND CASE extension
    WHEN 'pdf' THEN
      mime_type = 'application/pdf'
      AND sha256_hex = canonical_sha256_hex
      AND original_bucket IS NOT NULL
      AND original_object_path IS NOT NULL
    WHEN 'docx' THEN
      mime_type = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
      AND preview_bucket IS NOT NULL
      AND preview_object_path IS NOT NULL
      AND preview_generated_at IS NOT NULL
    ELSE false
  END
);

COMMENT ON POLICY order_files_canonical_secure_viewer_owner_select
ON public.order_files IS
  'Allows only the service-role secure viewer resolver to read valid canonical PDF or DOCX artifact identity.';
