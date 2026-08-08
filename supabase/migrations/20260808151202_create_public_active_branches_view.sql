BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Public-safe active branch read surface.
--
-- This view exposes only the approved branch-selection fields:
--   - id
--   - name
--   - address
--
-- Only active branches are exposed.
--
-- The underlying public.branches table remains locked down.
-- ============================================================

CREATE VIEW public.public_active_branches
AS
SELECT
  branch_record.id,
  branch_record.name,
  branch_record.address
FROM public.branches AS branch_record
WHERE branch_record.is_active = true;

-- Rebuild the view ACL explicitly.
--
-- PUBLIC receives no access.
-- Browser-facing application roles receive read-only access to
-- the approved safe view, not to public.branches itself.
REVOKE ALL PRIVILEGES
ON TABLE public.public_active_branches
FROM PUBLIC, anon, authenticated;

GRANT SELECT
ON TABLE public.public_active_branches
TO anon, authenticated;

COMMIT;