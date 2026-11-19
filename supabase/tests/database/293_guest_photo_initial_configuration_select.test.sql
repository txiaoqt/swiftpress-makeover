-- Authorization regression for the approved initial Guest Photo read boundary.
-- No fixture privilege changes, writer activation, file writes or payment calls.
BEGIN;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(7);

SELECT ok(EXISTS (
  SELECT 1 FROM pg_catalog.pg_policy
  WHERE polrelid = 'public.order_submissions'::regclass
    AND polname = 'order_submissions_guest_photo_initial_configuration_select'
    AND polcmd = 'r' AND polpermissive AND polwithcheck IS NULL
    AND polroles = ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]
), 'initial Guest Photo visibility is SELECT-only for the private configuration owner');

SELECT is((SELECT md5(pg_catalog.pg_get_expr(polqual, polrelid))
  FROM pg_catalog.pg_policy
  WHERE polrelid = 'public.order_submissions'::regclass
    AND polname = 'order_submissions_photo_actor_engine_all'),
  '58b96d0169312a8d57d47c1942da178d',
  'existing branch-locked actor policy is unchanged');

SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_customer_configuration_owner'
    AND (rolcanlogin OR rolsuper OR rolbypassrls)
), 'configuration owner cannot log in or bypass RLS');

SELECT ok(NOT has_function_privilege('anon',
  'public.get_guest_photo_print_configuration(uuid,text,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated',
  'public.get_guest_photo_print_configuration(uuid,text,uuid)', 'EXECUTE'),
  'browser roles cannot invoke the service-only Guest facade directly');

SELECT ok(NOT has_function_privilege('anon',
  'public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated',
  'public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)', 'EXECUTE')
  AND NOT has_function_privilege('service_role',
  'public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)', 'EXECUTE'),
  'external roles cannot bypass credential validation through the private engine');

SELECT ok(NOT has_column_privilege('anon', 'public.order_submissions', 'photo_option_id', 'SELECT')
  AND NOT has_column_privilege('authenticated', 'public.order_submissions', 'photo_option_id', 'SELECT'),
  'the correction does not grant direct Photo configuration column reads to browsers');

SELECT ok(has_function_privilege('service_role',
  'public.get_guest_photo_print_configuration(uuid,text,uuid)', 'EXECUTE'),
  'validated service-only Guest facade remains available');

SELECT * FROM finish();
ROLLBACK;
