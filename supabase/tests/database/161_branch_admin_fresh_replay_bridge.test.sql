BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(14);

SELECT has_function(
  'public',
  'throttle_branch_admin_claim_verification',
  ARRAY[]::text[],
  'claim throttle exists after fresh replay'
);
SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')),
  'postgres',
  'claim throttle retains its frozen postgres owner'
);
SELECT is(
  (SELECT function_record.prosecdef
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')),
  false,
  'claim throttle remains SECURITY INVOKER'
);
SELECT is(
  (SELECT function_record.provolatile
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')),
  'v'::"char",
  'claim throttle remains VOLATILE'
);
SELECT is(
  (SELECT function_record.proconfig
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')),
  ARRAY['search_path=pg_catalog']::text[],
  'claim throttle retains the exact safe search path'
);
SELECT ok(
  pg_catalog.has_function_privilege(
    'authenticated',
    'public.throttle_branch_admin_claim_verification()',
    'EXECUTE'
  ),
  'authenticated retains claim throttle execution'
);
SELECT ok(
  pg_catalog.has_function_privilege(
    'swiftpress_registered_order_owner',
    'public.throttle_branch_admin_claim_verification()',
    'EXECUTE'
  ),
  'protected Registered-order owner retains claim throttle execution'
);
SELECT ok(
  NOT pg_catalog.has_function_privilege(
    'anon',
    'public.throttle_branch_admin_claim_verification()',
    'EXECUTE'
  ),
  'anon has no claim throttle execution'
);
SELECT ok(
  NOT pg_catalog.has_function_privilege(
    'service_role',
    'public.throttle_branch_admin_claim_verification()',
    'EXECUTE'
  ),
  'service_role has no claim throttle execution'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid =
      pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC has no claim throttle execution fallback'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid =
      pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')
      AND acl_record.grantee = 'swiftpress_registered_order_owner'::regrole
      AND acl_record.privilege_type = 'EXECUTE'
      AND acl_record.is_grantable
  ),
  'protected Registered-order owner retains no claim throttle grant option'
);
SELECT ok(
  (
    SELECT pg_catalog.count(*) = 1
      AND pg_catalog.bool_and(
        acl_record.grantee = 'swiftpress_registered_order_owner'::regrole
        AND acl_record.grantor = 'postgres'::regrole
        AND acl_record.privilege_type = 'EXECUTE'
        AND NOT acl_record.is_grantable
      )
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid =
      pg_catalog.to_regprocedure('public.throttle_branch_admin_claim_verification()')
      AND acl_record.grantee = 'swiftpress_registered_order_owner'::regrole
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'protected Registered-order owner has exactly one direct non-grantable postgres EXECUTE grant'
);
SELECT ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_registered_order_owner',
    'public',
    'CREATE'
  ),
  'protected Registered-order owner retains no temporary schema CREATE privilege'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE membership_record.member = 'postgres'::regrole
      AND membership_record.roleid = 'swiftpress_registered_order_owner'::regrole
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
        OR (
          membership_record.admin_option
          AND membership_record.grantor <> 'supabase_admin'::regrole
        )
      )
  ),
  'postgres protected-owner membership is non-inheritable and non-settable with creator ADMIN granted only by supabase_admin'
);

SELECT * FROM finish();
ROLLBACK;
