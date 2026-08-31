BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT plan(17);

SELECT has_function(
  'public',
  'swiftpress_colored_release_inventory_metrics',
  ARRAY['uuid'],
  'release-only Colored inventory metrics helper exists'
);

SELECT is(
  (
    SELECT pg_get_userbyid(proowner)
    FROM pg_proc
    WHERE oid =
      'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ),
  'swiftpress_file_analysis_owner',
  'metrics helper uses the isolated file-analysis owner'
);

SELECT ok(
  (
    SELECT prosecdef
      AND provolatile = 's'
      AND proconfig = ARRAY['search_path=pg_catalog']::text[]
    FROM pg_proc
    WHERE oid =
      'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ),
  'metrics helper is STABLE SECURITY DEFINER with the exact safe search path'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_registered_order_owner',
    'public.swiftpress_colored_release_inventory_metrics(uuid)',
    'EXECUTE'
  ),
  'only the release owner receives the helper dependency privilege'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.swiftpress_colored_release_inventory_metrics(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.swiftpress_colored_release_inventory_metrics(uuid)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.swiftpress_colored_release_inventory_metrics(uuid)',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_proc AS function_record
    CROSS JOIN LATERAL aclexplode(
      COALESCE(
        function_record.proacl,
        acldefault('f', function_record.proowner)
      )
    ) AS acl
    WHERE function_record.oid =
      'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ),
  'browser, gateway, and PUBLIC roles cannot execute the internal helper'
);

SELECT ok(
  pg_get_functiondef(
    'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ) LIKE '%sum(page_record.black_coverage_pct)%MONOCHROME%SCANNED%'
  AND pg_get_functiondef(
    'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ) LIKE '%sum(page_record.colored_coverage_pct)%SCANNED%ACTUAL_COLOR%'
  AND pg_get_functiondef(
    'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ) NOT LIKE '%colored_pricing_coverage_pct%',
  'helper preserves physical black and Colored coverage formulas'
);

SELECT ok(
  pg_get_functiondef(
    'public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
  ) LIKE '%page_count = files.source_count%invalid_count = 0%',
  'helper preserves complete and valid production-page checks'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%swiftpress_colored_release_inventory_metrics%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) NOT LIKE '%sum(p.black_coverage_pct)%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) NOT LIKE '%sum(p.colored_coverage_pct)%',
  'release resolves all physical metrics once through the isolated helper'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%COALESCE(v_black_coverage_sum, 0) / 5.0 * v_order.quantity%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%COALESCE(v_colored_coverage_sum, 0) / 5.0 * v_order.quantity%',
  'release preserves exact toner conversion and quantity scaling'
);

SELECT is(
  (
    SELECT pg_get_userbyid(proowner)
    FROM pg_proc
    WHERE oid =
      'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ),
  'swiftpress_registered_order_owner',
  'release keeps the isolated registered-order owner'
);

SELECT ok(
  (
    SELECT prosecdef
      AND provolatile = 'v'
      AND proconfig = ARRAY['search_path=pg_catalog']::text[]
    FROM pg_proc
    WHERE oid =
      'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ),
  'release remains VOLATILE SECURITY DEFINER with the safe search path'
);

SELECT ok(
  has_function_privilege(
    'authenticated',
    'public.release_colored_print_order(uuid,text,public.verification_method)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'anon',
    'public.release_colored_print_order(uuid,text,public.verification_method)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'service_role',
    'public.release_colored_print_order(uuid,text,public.verification_method)',
    'EXECUTE'
  ),
  'release remains authenticated-only at the API boundary'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%is_branch_admin_for(v_order.branch_id)%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%status = ''successful''%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%extensions.crypt(p_token, v_token.token_hash)%',
  'branch, payment, and claim guards remain present'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%FOR UPDATE%Insufficient SwiftPress inventory%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%automatic_deduction%release:%inventory:%',
  'inventory locking, sufficiency, and idempotent ledger safeguards remain'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%release_records%order_released%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%status = ''invalidated''%order_completed%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%ready_for_claiming%completed%Order securely released%',
  'audit, claim invalidation, and completion history remain transactional'
);

SELECT ok(
  pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%already_released%true%'
  AND pg_get_functiondef(
    'public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
  ) LIKE '%already_released%false%',
  'release idempotency contract remains present'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
  ),
  40::bigint,
  'timeout correction preserves exactly 40 application tables'
);

SELECT * FROM finish();

ROLLBACK;
