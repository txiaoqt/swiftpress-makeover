-- Complete the dedicated AFA owner's column-level read boundary for the
-- shared canonical artifact resolver. The service_role remains EXECUTE-only.
GRANT SELECT (preview_generated_at, sha256_hex)
ON public.order_files
TO swiftpress_file_analysis_owner;
