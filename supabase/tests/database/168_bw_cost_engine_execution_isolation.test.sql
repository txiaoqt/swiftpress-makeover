BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(49);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin
      AND NOT rolinherit
      AND NOT rolsuper
      AND NOT rolcreatedb
      AND NOT rolcreaterole
      AND NOT rolreplication
      AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_bw_cost_owner'),
  'dedicated B&W cost owner has every required restricted role attribute'
);

SELECT extensions.ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_bw_cost_owner', 'public', 'CREATE'
  ),
  'dedicated B&W cost owner cannot CREATE in public'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid = 'swiftpress_bw_cost_owner'::regrole
      OR membership_record.member = 'swiftpress_bw_cost_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
        OR membership_record.member <> 'postgres'::regrole
        OR NOT membership_record.admin_option
        OR membership_record.grantor <> 'supabase_admin'::regrole
      )
  ),
  'dedicated owner has no unsafe membership beyond Supabase creator ADMIN metadata'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_bw_cost_owner'),
  3::bigint,
  'exactly the three shared B&W commercial engines use the dedicated owner'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
      function_record.prosecdef
      AND function_record.proconfig @> ARRAY['search_path=pg_catalog']
    )
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'all isolated engines remain SECURITY DEFINER with a safe search_path'
);

SELECT extensions.ok(
  (SELECT proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'calculate and Proceed retain the frozen 60-second timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute isolated B&W engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    WHERE pg_catalog.has_function_privilege('anon', engine.signature, 'EXECUTE')
  ),
  'anon cannot execute isolated B&W engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    WHERE pg_catalog.has_function_privilege(
      'authenticated', engine.signature, 'EXECUTE'
    )
  ),
  'authenticated cannot execute isolated B&W engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    WHERE pg_catalog.has_function_privilege(
      'service_role', engine.signature, 'EXECUTE'
    )
  ),
  'service_role cannot execute isolated B&W engines directly'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
      'swiftpress_function_owner', engine.signature, 'EXECUTE'
    ))
   FROM (VALUES
     ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'Guest wrapper owner can execute all three isolated engines'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
      'swiftpress_registered_order_owner', engine.signature, 'EXECUTE'
    ))
   FROM (VALUES
     ('public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'Registered wrapper owner can execute all three isolated engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    )
      AND acl_record.privilege_type = 'EXECUTE'
      AND acl_record.grantee NOT IN (
        'swiftpress_bw_cost_owner'::regrole,
        'swiftpress_function_owner'::regrole,
        'swiftpress_registered_order_owner'::regrole
      )
  ),
  'engine ACL contains only the dedicated owner and both wrapper owners'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = relation_record.relnamespace
    WHERE namespace_record.nspname = 'public'
      AND relation_record.relkind IN ('r','p','S')
      AND relation_record.relowner = 'swiftpress_bw_cost_owner'::regrole
  ),
  'dedicated B&W cost owner owns no table or sequence'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = relation_record.relnamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        relation_record.relacl,
        pg_catalog.acldefault(
          CASE WHEN relation_record.relkind = 'S' THEN 's'::"char" ELSE 'r'::"char" END,
          relation_record.relowner
        )
      )
    ) AS acl_record
    WHERE namespace_record.nspname = 'public'
      AND acl_record.grantee = 'swiftpress_bw_cost_owner'::regrole
      AND relation_record.relname NOT IN (
        'order_submissions',
        'order_files',
        'file_analyses',
        'file_page_analyses',
        'submission_finishing_items',
        'submission_cost_items',
        'submission_cost_items_id_seq',
        'coverage_tiers',
        'document_print_rates',
        'finishing_rates',
        'branches',
        'services'
      )
  ),
  'dedicated owner has no direct relation privilege outside the engine dependency set'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = relation_record.relnamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(relation_record.relacl) AS acl_record
    WHERE namespace_record.nspname = 'public'
      AND relation_record.relname IN (
        'payments', 'orders', 'queue_entries', 'claim_tokens',
        'inventory_items', 'branch_inventory', 'inventory_usage_rules',
        'inventory_transactions', 'release_records'
      )
      AND acl_record.grantee = 'swiftpress_bw_cost_owner'::regrole
  ),
  'dedicated owner has no direct payment, order, queue, claim, inventory, or release authority'
);

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role('anon', 'swiftpress_bw_cost_owner', 'MEMBER')
  AND NOT pg_catalog.pg_has_role(
    'authenticated', 'swiftpress_bw_cost_owner', 'MEMBER'
  )
  AND NOT pg_catalog.pg_has_role(
    'service_role', 'swiftpress_bw_cost_owner', 'MEMBER'
  ),
  'API roles have no membership in the dedicated engine owner'
);

SELECT extensions.is(
  (
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'table', class_record.relname::text,
          'command', policy_record.polcmd::text
        )
        ORDER BY class_record.relname::text COLLATE "C",
                 policy_record.polcmd::text COLLATE "C"
      ),
      '[]'::jsonb
    )
    FROM pg_catalog.pg_policy AS policy_record
    JOIN pg_catalog.pg_class AS class_record
      ON class_record.oid = policy_record.polrelid
    WHERE 'swiftpress_bw_cost_owner'::regrole
      = ANY (policy_record.polroles)
  ),
  '[
    {"table":"file_analyses","command":"r"},
    {"table":"file_page_analyses","command":"r"},
    {"table":"order_files","command":"r"},
    {"table":"order_submissions","command":"r"},
    {"table":"order_submissions","command":"w"},
    {"table":"submission_cost_items","command":"a"},
    {"table":"submission_cost_items","command":"d"},
    {"table":"submission_cost_items","command":"r"},
    {"table":"submission_finishing_items","command":"r"}
  ]'::jsonb,
  'dedicated owner has exactly the intended nine table/command policies'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE 'swiftpress_bw_cost_owner'::regrole
      = ANY (policy_record.polroles)
      AND lower(
        COALESCE(
          pg_catalog.pg_get_expr(
            policy_record.polqual, policy_record.polrelid
          ),
          ''
        ) || ' ' ||
        COALESCE(
          pg_catalog.pg_get_expr(
            policy_record.polwithcheck, policy_record.polrelid
          ),
          ''
        )
      ) ~ 'current_profile_id|current_user_role|can_access_branch|guest_session|auth\.'
  ),
  'dedicated policies contain no API actor helper or Guest-token traversal'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
      lower(
        COALESCE(
          pg_catalog.pg_get_expr(
            policy_record.polqual, policy_record.polrelid
          ),
          ''
        ) || ' ' ||
        COALESCE(
          pg_catalog.pg_get_expr(
            policy_record.polwithcheck, policy_record.polrelid
          ),
          ''
        )
      ) LIKE '%bw_print%'
    )
   FROM pg_catalog.pg_policy AS policy_record
   WHERE 'swiftpress_bw_cost_owner'::regrole
     = ANY (policy_record.polroles)),
  'every dedicated policy is explicitly B&W-scoped'
);

SELECT extensions.ok(
  NOT pg_catalog.has_table_privilege(
    'anon', 'public.file_analyses', 'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'authenticated', 'public.file_page_analyses', 'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'service_role', 'public.submission_cost_items', 'INSERT'
  ),
  'browser and API gateway roles gain no direct raw-analysis or cost-write authority'
);

SELECT extensions.ok(
  (SELECT pg_catalog.pg_get_functiondef(function_record.oid)
      LIKE '%bw-printable-visual-v8%'
    AND function_record.prosrc LIKE '%8.57%'
    AND function_record.prosrc LIKE '%13.29%'
    AND function_record.prosrc LIKE '%19.95%'
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'isolated calculate engine retains frozen v8 and visual thresholds'
);

SELECT extensions.ok(
  (SELECT function_record.prosrc LIKE '%get_bw_print_cost_preview_engine%'
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT function_record.prosrc LIKE '%calculate_bw_print_cost_engine%'
      AND function_record.prosrc LIKE '%get_bw_print_cost_preview_engine%'
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'isolated calculate and Proceed retain their frozen engine call graph'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM (VALUES
     ('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure),
     ('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure),
     ('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure)
   ) AS wrapper(signature)
   JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = wrapper.signature
   WHERE pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_registered_order_owner'),
  3::bigint,
  'Registered B&W wrapper ownership remains unchanged'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM (VALUES
     ('public.get_guest_bw_print_cost_preview(uuid,text,uuid)'::regprocedure),
     ('public.calculate_guest_bw_print_cost(uuid,text,uuid)'::regprocedure),
     ('public.proceed_guest_bw_print_submission(uuid,text,uuid)'::regprocedure)
   ) AS wrapper(signature)
   JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = wrapper.signature
   WHERE pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_function_owner'),
  3::bigint,
  'Guest B&W wrapper ownership remains unchanged'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-4000-8000-000000168001',
   'B&W Isolation Branch 168', 'QA 168', true),
  ('00000000-0000-4000-8000-000000168002',
   'B&W Isolation Other Branch 168', 'QA Other 168', true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000168001' OR id='00000000-0000-4000-8000-000000168002';

SELECT pg_catalog.set_config(
  'request.jwt.claims', '{"role":"service_role"}', true
);
SET LOCAL ROLE service_role;

DO $create_guest_context$
DECLARE
  owner_session_id uuid;
  owner_access_token text;
  same_branch_session_id uuid;
  same_branch_access_token text;
  other_branch_session_id uuid;
  other_branch_access_token text;
  owner_submission_id uuid;
BEGIN
  SELECT created.session_id, created.access_token
  INTO owner_session_id, owner_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000168001'
  ) AS created;

  SELECT created.session_id, created.access_token
  INTO same_branch_session_id, same_branch_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000168001'
  ) AS created;

  SELECT created.session_id, created.access_token
  INTO other_branch_session_id, other_branch_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000168002'
  ) AS created;

  owner_submission_id := public.create_guest_submission(
    owner_session_id, owner_access_token, 'bw_print'
  );

  PERFORM pg_catalog.set_config(
    'swiftpress.test168_owner_session_id', owner_session_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_owner_access_token', owner_access_token, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_same_branch_session_id',
    same_branch_session_id::text,
    true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_same_branch_access_token',
    same_branch_access_token,
    true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_other_branch_session_id',
    other_branch_session_id::text,
    true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_other_branch_access_token',
    other_branch_access_token,
    true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_owner_submission_id', owner_submission_id::text, true
  );
END;
$create_guest_context$;

RESET ROLE;

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES (
  '00000000-0000-4000-8000-000000168201',
  pg_catalog.current_setting('swiftpress.test168_owner_submission_id')::uuid,
  1,
  'walk_in_temporary', 'Guest-17-pages-168.pdf', 'application/pdf',
  'pdf', 17000, repeat('a', 64), repeat('a', 64), 'order-files',
  pg_catalog.format(
    'walk-in/%s/%s/1',
    pg_catalog.current_setting('swiftpress.test168_owner_session_id'),
    pg_catalog.current_setting('swiftpress.test168_owner_submission_id')
  ),
  17,
  'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000168301',
  '00000000-0000-4000-8000-000000168201',
  'bw_print', 'completed', 'swiftpress-integration-test-168', 17,
  '{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,
  pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000168301',
  page_number,
  tier_record.id,
  tier_record.tier_code,
  tier_record.display_name,
  false,
  10.00,
  0,
  '{
    "algorithm_version":"bw-printable-visual-v8",
    "is_blank":false,
    "commercial_coverage_pct":10,
    "visual_content_state":"NOT_DETECTED",
    "visual_content_union_pct":0,
    "visual_surcharge_tier":null,
    "visual_only":false,
    "logo_coverage_pct":0,
    "logo_state":"NOT_DETECTED"
  }'::jsonb
FROM pg_catalog.generate_series(1, 17) AS page_number
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code = 'bw_print'
 AND tier_record.tier_code = 'bw_minimum'
 AND tier_record.is_active;

SET LOCAL ROLE service_role;

DO $capture_guest_bw_configuration$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.set_guest_bw_print_configuration(
      pg_catalog.current_setting(
        'swiftpress.test168_owner_session_id'
      )::uuid,
      pg_catalog.current_setting('swiftpress.test168_owner_access_token'),
      pg_catalog.current_setting(
        'swiftpress.test168_owner_submission_id'
      )::uuid,
      'a4', 1, 'none', NULL, '[]'::jsonb
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_configuration_message', captured_message, true
    );
  END;
END;
$capture_guest_bw_configuration$;

DO $capture_guest_bw_cost$
DECLARE
  captured_preview jsonb;
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    captured_preview := public.calculate_guest_bw_print_cost(
      pg_catalog.current_setting(
        'swiftpress.test168_owner_session_id'
      )::uuid,
      pg_catalog.current_setting('swiftpress.test168_owner_access_token'),
      pg_catalog.current_setting(
        'swiftpress.test168_owner_submission_id'
      )::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_preview', captured_preview::text, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_preview', 'null', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_cost_message', captured_message, true
    );
  END;
END;
$capture_guest_bw_cost$;

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test168_configuration_succeeded'
  )::boolean,
  CASE
    WHEN pg_catalog.current_setting(
      'swiftpress.test168_configuration_succeeded'
    )::boolean THEN
      'service-role Guest boundary saves the realistic B&W configuration'
    ELSE pg_catalog.format(
      'service-role Guest boundary saves the realistic B&W configuration [SQLSTATE=%s MESSAGE=%s]',
      pg_catalog.current_setting(
        'swiftpress.test168_configuration_sqlstate'
      ),
      pg_catalog.current_setting(
        'swiftpress.test168_configuration_message'
      )
    )
  END
);

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test168_guest_cost_succeeded'
  )::boolean,
  CASE
    WHEN pg_catalog.current_setting(
      'swiftpress.test168_guest_cost_succeeded'
    )::boolean THEN
      'service-role Guest boundary calculates 17 B&W pages inside the frozen timeout'
    ELSE pg_catalog.format(
      'service-role Guest boundary calculates 17 B&W pages inside the frozen timeout [SQLSTATE=%s MESSAGE=%s]',
      pg_catalog.current_setting('swiftpress.test168_guest_cost_sqlstate'),
      pg_catalog.current_setting('swiftpress.test168_guest_cost_message')
    )
  END
);

SELECT extensions.is(
  (pg_catalog.current_setting(
    'swiftpress.test168_guest_cost_preview'
  )::jsonb->>'total_pages')::integer,
  17,
  'Guest preview represents all 17 analyzed pages'
);

SELECT extensions.is(
  (pg_catalog.current_setting(
    'swiftpress.test168_guest_cost_preview'
  )::jsonb->>'subtotal_amount')::numeric,
  25.50::numeric,
  '17 minimum-tier pages produce the exact frozen B&W subtotal'
);

SELECT extensions.is(
  (pg_catalog.current_setting(
    'swiftpress.test168_guest_cost_preview'
  )::jsonb->>'finishing_amount')::numeric,
  0.00::numeric,
  'Guest no-finishing selection remains zero'
);

SELECT extensions.is(
  (pg_catalog.current_setting(
    'swiftpress.test168_guest_cost_preview'
  )::jsonb->>'total_amount')::numeric,
  25.50::numeric,
  'Guest authoritative total reconciles exactly'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM public.submission_cost_items
   WHERE submission_id = pg_catalog.current_setting(
     'swiftpress.test168_owner_submission_id'
   )::uuid
     AND service_code = 'bw_print'
     AND metadata->>'component' = 'base'),
  17::bigint,
  'Guest costing creates one frozen base cost row per page'
);

SELECT extensions.ok(
  (SELECT preview->'calculation_snapshot'->>'version' = '4'
      AND preview->'calculation_snapshot'->>'algorithm_version'
        = 'bw-printable-visual-v8'
      AND pg_catalog.jsonb_array_length(
        preview->'calculation_snapshot'->'page_analyses'
      ) = 17
   FROM (SELECT pg_catalog.current_setting(
     'swiftpress.test168_guest_cost_preview'
   )::jsonb AS preview) AS captured),
  'Guest snapshot retains version 4, frozen v8, and all page evidence'
);

SELECT extensions.ok(
  (SELECT preview ?& ARRAY[
      'submission_id', 'status', 'is_locked', 'branch', 'service',
      'paper_size', 'quantity', 'total_pages',
      'uses_provisional_configuration', 'files', 'finishing_items',
      'cost_items', 'subtotal_amount', 'finishing_amount',
      'total_amount', 'calculation_snapshot'
    ]
    AND preview->'service'->>'code' = 'bw_print'
    AND pg_catalog.jsonb_typeof(preview->'files') = 'array'
    AND pg_catalog.jsonb_typeof(preview->'cost_items') = 'array'
   FROM (SELECT pg_catalog.current_setting(
     'swiftpress.test168_guest_cost_preview'
   )::jsonb AS preview) AS captured),
  'Guest return JSON remains parseBwCostPreview-compatible'
);

SET LOCAL ROLE service_role;

DO $capture_cross_guest_denials$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_guest_bw_print_cost(
      pg_catalog.current_setting(
        'swiftpress.test168_same_branch_session_id'
      )::uuid,
      pg_catalog.current_setting(
        'swiftpress.test168_same_branch_access_token'
      ),
      pg_catalog.current_setting(
        'swiftpress.test168_owner_submission_id'
      )::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_guest_message', captured_message, true
    );
  END;

  BEGIN
    PERFORM public.calculate_guest_bw_print_cost(
      pg_catalog.current_setting(
        'swiftpress.test168_other_branch_session_id'
      )::uuid,
      pg_catalog.current_setting(
        'swiftpress.test168_other_branch_access_token'
      ),
      pg_catalog.current_setting(
        'swiftpress.test168_owner_submission_id'
      )::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_branch_mismatch_message', captured_message, true
    );
  END;
END;
$capture_cross_guest_denials$;

RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_cross_guest_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_cross_guest_sqlstate'
  ) = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test168_cross_guest_message'
  ) = 'SwiftPress B&W submission is not eligible for costing',
  pg_catalog.format(
    'Guest cannot cost another Guest session submission [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_cross_guest_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_cross_guest_message')
  )
);

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_branch_mismatch_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_branch_mismatch_sqlstate'
  ) = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test168_branch_mismatch_message'
  ) = 'SwiftPress B&W submission is not eligible for costing',
  pg_catalog.format(
    'Guest branch mismatch fails closed [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_branch_mismatch_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_branch_mismatch_message')
  )
);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  ('00000000-0000-4000-8000-000000168011',
   'authenticated', 'authenticated', 'bw-168-a@example.invalid', '',
   pg_catalog.clock_timestamp(), '{}', '{}',
   pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()),
  ('00000000-0000-4000-8000-000000168012',
   'authenticated', 'authenticated', 'bw-168-b@example.invalid', '',
   pg_catalog.clock_timestamp(), '{}', '{}',
   pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp());

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-4000-8000-000000168011',
   'B&W Customer 168 A', 'customer', NULL, true),
  ('00000000-0000-4000-8000-000000168012',
   'B&W Customer 168 B', 'customer', NULL, true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, subtotal_amount, finishing_amount,
  addon_amount, total_amount, branch_locked_at
)
VALUES (
  '00000000-0000-4000-8000-000000168101',
  '00000000-0000-4000-8000-000000168001',
  '00000000-0000-4000-8000-000000168011',
  'bw_print', 'registered', 'draft', 'a4', 1,
  0, 0, 0, 0, pg_catalog.clock_timestamp()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES (
  '00000000-0000-4000-8000-000000168202',
  '00000000-0000-4000-8000-000000168101',
  1, 'registered', 'Registered-3-pages-168.pdf', 'application/pdf',
  'pdf', 3000, repeat('b', 64), repeat('b', 64), 'order-files',
  'test/168/registered/private.pdf', 3, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000168302',
  '00000000-0000-4000-8000-000000168202',
  'bw_print', 'completed', 'registered-test-168', 3,
  '{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,
  pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000168302',
  page_number,
  tier_record.id,
  tier_record.tier_code,
  tier_record.display_name,
  false,
  10.00,
  0,
  '{
    "algorithm_version":"bw-printable-visual-v8",
    "is_blank":false,
    "commercial_coverage_pct":10,
    "visual_content_state":"NOT_DETECTED",
    "visual_content_union_pct":0,
    "visual_surcharge_tier":null,
    "visual_only":false,
    "logo_coverage_pct":0,
    "logo_state":"NOT_DETECTED"
  }'::jsonb
FROM pg_catalog.generate_series(1, 3) AS page_number
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code = 'bw_print'
 AND tier_record.tier_code = 'bw_minimum'
 AND tier_record.is_active;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000168011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_registered_bw_cost$
DECLARE
  captured_preview jsonb;
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_bw_print_cost(
      '00000000-0000-4000-8000-000000168101'
    );
    captured_preview := public.get_registered_customer_bw_print_cost_preview(
      '00000000-0000-4000-8000-000000168101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_preview', captured_preview::text, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_preview', 'null', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_cost_message', captured_message, true
    );
  END;
END;
$capture_registered_bw_cost$;

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test168_registered_cost_succeeded'
  )::boolean,
  CASE
    WHEN pg_catalog.current_setting(
      'swiftpress.test168_registered_cost_succeeded'
    )::boolean THEN
      'Registered B&W authoritative calculation remains successful'
    ELSE pg_catalog.format(
      'Registered B&W authoritative calculation remains successful [SQLSTATE=%s MESSAGE=%s]',
      pg_catalog.current_setting('swiftpress.test168_registered_cost_sqlstate'),
      pg_catalog.current_setting('swiftpress.test168_registered_cost_message')
    )
  END
);

SELECT extensions.is(
  (pg_catalog.current_setting(
    'swiftpress.test168_registered_preview'
  )::jsonb->>'total_amount')::numeric,
  4.50::numeric,
  'Registered B&W retains the same frozen minimum-tier arithmetic'
);

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test168_registered_preview'
  )::jsonb->'calculation_snapshot'->>'algorithm_version'
    = 'bw-printable-visual-v8'
  AND pg_catalog.jsonb_array_length(
    pg_catalog.current_setting(
      'swiftpress.test168_registered_preview'
    )::jsonb->'cost_items'
  ) = 3,
  'Registered B&W snapshot and cost rows remain frozen and complete'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000168012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_cross_customer_denial$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_bw_print_cost(
      '00000000-0000-4000-8000-000000168101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_cross_customer_message', captured_message, true
    );
  END;
END;
$capture_cross_customer_denial$;

RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_cross_customer_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_cross_customer_sqlstate'
  ) = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test168_cross_customer_message'
  ) = 'SwiftPress B&W submission is not eligible for costing',
  pg_catalog.format(
    'Registered customer cannot cost another customer submission [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_cross_customer_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_cross_customer_message')
  )
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000168011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_registered_guest_denial$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_bw_print_cost(
      pg_catalog.current_setting(
        'swiftpress.test168_owner_submission_id'
      )::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_registered_guest_message', captured_message, true
    );
  END;
END;
$capture_registered_guest_denial$;

RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_registered_guest_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_registered_guest_sqlstate'
  ) = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test168_registered_guest_message'
  ) = 'SwiftPress B&W submission is not eligible for costing',
  pg_catalog.format(
    'Registered wrapper cannot cost a Guest submission [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_registered_guest_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_registered_guest_message')
  )
);

SELECT pg_catalog.set_config(
  'request.jwt.claims', '{"role":"service_role"}', true
);
SET LOCAL ROLE service_role;

DO $capture_guest_registered_denial$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_guest_bw_print_cost(
      pg_catalog.current_setting(
        'swiftpress.test168_owner_session_id'
      )::uuid,
      pg_catalog.current_setting('swiftpress.test168_owner_access_token'),
      '00000000-0000-4000-8000-000000168101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_guest_registered_message', captured_message, true
    );
  END;
END;
$capture_guest_registered_denial$;

RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_guest_registered_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_guest_registered_sqlstate'
  ) = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test168_guest_registered_message'
  ) = 'SwiftPress B&W submission is not eligible for costing',
  pg_catalog.format(
    'Guest wrapper cannot cost a Registered submission [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_guest_registered_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_guest_registered_message')
  )
);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  quantity, subtotal_amount, finishing_amount, addon_amount, total_amount,
  branch_locked_at
)
SELECT
  service_fixture.id,
  '00000000-0000-4000-8000-000000168001',
  '00000000-0000-4000-8000-000000168011',
  service_fixture.service_code,
  'registered', 'draft', 1, 0, 0, 0, 0,
  pg_catalog.clock_timestamp()
FROM (VALUES
  ('00000000-0000-4000-8000-000000168111'::uuid, 'colored_print'),
  ('00000000-0000-4000-8000-000000168112'::uuid, 'book_binding'),
  ('00000000-0000-4000-8000-000000168113'::uuid, 'photo_print'),
  ('00000000-0000-4000-8000-000000168114'::uuid, 'tarpaulin_printing')
) AS service_fixture(id, service_code);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES (
  '00000000-0000-4000-8000-000000168211',
  '00000000-0000-4000-8000-000000168111',
  1, 'registered', 'Colored-168.pdf', 'application/pdf', 'pdf', 1000,
  repeat('c', 64), repeat('c', 64), 'order-files',
  'test/168/colored/private.pdf', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000168311',
  '00000000-0000-4000-8000-000000168211',
  'colored_print', 'completed', 'colored-test-168', 1,
  '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,
  pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
);

INSERT INTO public.submission_cost_items (
  submission_id, item_type, service_code, description,
  quantity, unit_amount, is_provisional_snapshot, metadata
)
VALUES (
  '00000000-0000-4000-8000-000000168111',
  'document_page', 'colored_print', 'Non-B&W sentinel 168',
  1, 1.00, false, '{}'::jsonb
);

GRANT swiftpress_bw_cost_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_bw_cost_owner;

DO $capture_non_bw_isolation$
DECLARE
  submission_count bigint;
  analysis_count bigint;
  cost_count bigint;
  insert_sqlstate text;
  insert_message text;
BEGIN
  SELECT count(*)
  INTO submission_count
  FROM public.order_submissions
  WHERE service_code IN (
    'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'
  );

  SELECT count(*)
  INTO analysis_count
  FROM public.file_analyses
  WHERE service_code <> 'bw_print';

  SELECT count(*)
  INTO cost_count
  FROM public.submission_cost_items
  WHERE service_code <> 'bw_print';

  PERFORM pg_catalog.set_config(
    'swiftpress.test168_non_bw_submission_count', submission_count::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_non_bw_analysis_count', analysis_count::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test168_non_bw_cost_count', cost_count::text, true
  );

  BEGIN
    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, description,
      quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      '00000000-0000-4000-8000-000000168111',
      'document_page', 'colored_print', 'Forbidden non-B&W insert 168',
      1, 1.00, false, '{}'::jsonb
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      insert_sqlstate = RETURNED_SQLSTATE,
      insert_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_sqlstate', insert_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test168_non_bw_insert_message', insert_message, true
    );
  END;
END;
$capture_non_bw_isolation$;

RESET ROLE;
REVOKE swiftpress_bw_cost_owner FROM postgres;

SELECT extensions.is(
  pg_catalog.current_setting(
    'swiftpress.test168_non_bw_submission_count'
  )::bigint,
  0::bigint,
  'dedicated owner cannot read any non-B&W submission service'
);

SELECT extensions.is(
  pg_catalog.current_setting(
    'swiftpress.test168_non_bw_analysis_count'
  )::bigint,
  0::bigint,
  'dedicated owner cannot read non-B&W analysis rows'
);

SELECT extensions.is(
  pg_catalog.current_setting(
    'swiftpress.test168_non_bw_cost_count'
  )::bigint,
  0::bigint,
  'dedicated owner cannot read non-B&W commercial cost rows'
);

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test168_non_bw_insert_succeeded'
  )::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test168_non_bw_insert_sqlstate'
  ) = '42501',
  pg_catalog.format(
    'dedicated owner cannot create non-B&W commercial cost rows [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test168_non_bw_insert_sqlstate'),
    pg_catalog.current_setting('swiftpress.test168_non_bw_insert_message')
  )
);

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_bw_cost_owner', 'SET'
  ),
  'test leaves no SET-enabled membership to the dedicated owner'
);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT * FROM extensions.finish();
ROLLBACK;
