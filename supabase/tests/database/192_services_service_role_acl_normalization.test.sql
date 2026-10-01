BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(11);

SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20261001120000'),1::bigint,'services ACL migration applied once');
SELECT ok(NOT EXISTS (SELECT 1 FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) AS privilege(name) WHERE has_table_privilege('service_role','public.services',privilege.name)),'service_role has no services table privileges');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid='public.services'::regclass AND a.attnum>0 AND NOT a.attisdropped AND (has_column_privilege('service_role','public.services',a.attname,'SELECT') OR has_column_privilege('service_role','public.services',a.attname,'INSERT') OR has_column_privilege('service_role','public.services',a.attname,'UPDATE') OR has_column_privilege('service_role','public.services',a.attname,'REFERENCES'))),'service_role has no services column privileges');
SELECT ok(NOT has_column_privilege('service_role','public.services','allowed_mime_types','SELECT'),'validation MIME allowlist is not directly readable by service_role');
SELECT ok(has_function_privilege('service_role','public.get_registered_customer_file_validation_context(uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_registered_customer_file_validation_context(uuid)','EXECUTE'),'validation context remains protected and executable by gateway');
SELECT ok(has_function_privilege('service_role','public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)','EXECUTE') AND NOT has_function_privilege('anon','public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)','EXECUTE'),'validation completion remains protected and executable by gateway');
SELECT ok(has_column_privilege('swiftpress_file_validation_owner','public.services','allowed_mime_types','SELECT') AND has_column_privilege('swiftpress_file_validation_owner','public.services','code','SELECT'),'isolated validation owner retains narrow service dependencies');
SELECT ok(has_column_privilege('swiftpress_super_admin_configuration_owner','public.services','allowed_mime_types','SELECT') AND has_column_privilege('swiftpress_super_admin_configuration_owner','public.services','is_active','UPDATE'),'Super Admin configuration owner retains dependencies');
SELECT ok(has_table_privilege('anon','public.public_service_catalog','SELECT') AND has_table_privilege('authenticated','public.public_service_catalog','SELECT'),'approved public service catalog remains available');
SET LOCAL ROLE anon;
SELECT lives_ok($$SELECT code FROM public.public_service_catalog LIMIT 1$$,'anon catalog read continues through approved view');
RESET ROLE;
SELECT ok(NOT has_table_privilege('anon','public.services','SELECT') AND NOT has_table_privilege('authenticated','public.services','SELECT'),'browser roles have no direct services read');

SELECT * FROM finish();
ROLLBACK;
