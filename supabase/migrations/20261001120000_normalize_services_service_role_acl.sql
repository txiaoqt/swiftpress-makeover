BEGIN;

-- The trusted validation gateway calls owner-run functions. It has no direct
-- service-catalog table authority.
REVOKE ALL PRIVILEGES ON TABLE public.services FROM service_role;

DO $acl$
DECLARE
  stale_column record;
  privilege_name text;
BEGIN
  -- A table REVOKE does not remove independent column ACLs.
  FOR stale_column IN
    SELECT attribute.attname, acl.privilege_type
    FROM pg_catalog.pg_attribute AS attribute
    CROSS JOIN LATERAL pg_catalog.aclexplode(attribute.attacl) AS acl
    WHERE attribute.attrelid = 'public.services'::regclass
      AND attribute.attnum > 0 AND NOT attribute.attisdropped
      AND acl.grantee = 'service_role'::regrole
  LOOP
    privilege_name := upper(stale_column.privilege_type);
    IF privilege_name NOT IN ('SELECT', 'INSERT', 'UPDATE', 'REFERENCES') THEN
      RAISE EXCEPTION 'Unexpected service_role services column privilege: %', privilege_name;
    END IF;
    EXECUTE pg_catalog.format(
      'REVOKE %s (%I) ON TABLE public.services FROM service_role',
      privilege_name, stale_column.attname
    );
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM pg_catalog.unnest(ARRAY[
      'SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'
    ]) AS privilege(name)
    WHERE pg_catalog.has_table_privilege('service_role','public.services',privilege.name)
  ) OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid='public.services'::regclass
      AND attribute.attnum>0 AND NOT attribute.attisdropped
      AND (pg_catalog.has_column_privilege('service_role','public.services',attribute.attname,'SELECT')
        OR pg_catalog.has_column_privilege('service_role','public.services',attribute.attname,'INSERT')
        OR pg_catalog.has_column_privilege('service_role','public.services',attribute.attname,'UPDATE')
        OR pg_catalog.has_column_privilege('service_role','public.services',attribute.attname,'REFERENCES'))
  ) THEN
    RAISE EXCEPTION 'service_role retains direct public.services authority';
  END IF;

  IF NOT pg_catalog.has_column_privilege('swiftpress_file_validation_owner','public.services','allowed_mime_types','SELECT')
    OR NOT pg_catalog.has_function_privilege('service_role','public.get_registered_customer_file_validation_context(uuid)','EXECUTE')
    OR NOT pg_catalog.has_function_privilege('service_role','public.complete_registered_customer_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamp with time zone)','EXECUTE')
    OR NOT pg_catalog.has_column_privilege('swiftpress_super_admin_configuration_owner','public.services','allowed_mime_types','SELECT')
    OR NOT pg_catalog.has_column_privilege('swiftpress_super_admin_configuration_owner','public.services','is_active','UPDATE')
    OR pg_catalog.has_table_privilege('anon','public.services','SELECT')
    OR pg_catalog.has_table_privilege('authenticated','public.services','SELECT')
  THEN
    RAISE EXCEPTION 'services ACL normalization changed a protected dependency';
  END IF;
END;
$acl$;

COMMIT;
