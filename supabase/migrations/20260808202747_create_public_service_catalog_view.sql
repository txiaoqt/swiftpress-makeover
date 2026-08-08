BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Public-safe active service catalog read surface.
--
-- Browser-facing roles remain denied direct access to the
-- underlying public.services base table.
--
-- This view exposes only the approved public-safe service
-- discovery fields and excludes inactive services.
--
-- This migration intentionally does not:
--   - grant direct access to public.services
--   - enable or disable Row Level Security
--   - create or modify RLS policies
--   - create or modify functions
--   - create or modify triggers
--   - insert or update service configuration
-- ============================================================

CREATE VIEW public.public_service_catalog
AS
SELECT
  service_record.code,
  service_record.display_name,
  service_record.allows_registered_orders,
  service_record.allows_walk_in_orders,
  service_record.maximum_files,
  service_record.maximum_file_size_bytes,
  service_record.allowed_extensions,
  service_record.allowed_mime_types,
  service_record.sort_order
FROM public.services AS service_record
WHERE service_record.is_active = true;

REVOKE ALL PRIVILEGES
ON TABLE public.public_service_catalog
FROM PUBLIC, anon, authenticated;

GRANT SELECT
ON TABLE public.public_service_catalog
TO anon, authenticated;

COMMIT;