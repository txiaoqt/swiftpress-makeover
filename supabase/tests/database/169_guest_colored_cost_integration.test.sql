BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(52);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'Colored execution isolation creates no application table'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
      AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
      AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_colored_cost_owner'),
  'dedicated Colored owner has every required restricted role attribute'
);

SELECT extensions.ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_colored_cost_owner', 'public', 'CREATE'
  ),
  'dedicated Colored owner cannot CREATE in public'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid = 'swiftpress_colored_cost_owner'::regrole
      OR membership_record.member = 'swiftpress_colored_cost_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
        OR membership_record.member <> 'postgres'::regrole
        OR NOT membership_record.admin_option
        OR membership_record.grantor <> 'supabase_admin'::regrole
      )
  ),
  'dedicated Colored owner has no unsafe persistent membership'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.swiftpress_colored_submission_production_counts(uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_colored_cost_owner'),
  4::bigint,
  'three Colored engines and their count resolver use the dedicated owner'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
      function_record.prosecdef
      AND function_record.proconfig @> ARRAY['search_path=pg_catalog']
    )
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.swiftpress_colored_submission_production_counts(uuid)'::regprocedure
   )),
  'isolated Colored functions remain SECURITY DEFINER with safe search_path'
);

SELECT extensions.ok(
  (SELECT proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT proconfig @> ARRAY['statement_timeout=60s']
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'calculate and Proceed retain the frozen 60-second timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    CROSS JOIN (VALUES ('anon'),('authenticated'),('service_role')) AS api(role_name)
    WHERE pg_catalog.has_function_privilege(
      api.role_name, engine.signature, 'EXECUTE'
    )
  ),
  'API roles cannot execute isolated Colored engines directly'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
      'swiftpress_function_owner', engine.signature, 'EXECUTE'
    ))
   FROM (VALUES
     ('public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'protected Guest wrapper owner can execute all three engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_colored_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    WHERE pg_catalog.has_function_privilege(
      'swiftpress_registered_order_owner', engine.signature, 'EXECUTE'
    )
  ),
  'shared registered owner has no direct Guest-engine execution'
);

SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'swiftpress_registered_order_owner',
    'public.swiftpress_colored_submission_production_counts(uuid)'::regprocedure,
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'service_role',
    'public.swiftpress_colored_submission_production_counts(uuid)'::regprocedure,
    'EXECUTE'
  ),
  'registered internal callers retain count access without API exposure'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS namespace_record
      ON namespace_record.oid = relation_record.relnamespace
    WHERE namespace_record.nspname = 'public'
      AND relation_record.relkind IN ('r','p','S')
      AND relation_record.relowner = 'swiftpress_colored_cost_owner'::regrole
  ),
  'dedicated Colored owner owns no table or sequence'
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
          CASE WHEN relation_record.relkind = 'S' THEN 's'::"char"
               ELSE 'r'::"char" END,
          relation_record.relowner
        )
      )
    ) AS acl_record
    WHERE namespace_record.nspname = 'public'
      AND acl_record.grantee = 'swiftpress_colored_cost_owner'::regrole
      AND relation_record.relname NOT IN (
        'order_submissions', 'order_files', 'file_analyses',
        'file_page_analyses', 'submission_finishing_items',
        'submission_cost_items', 'submission_cost_items_id_seq',
        'coverage_tiers', 'document_print_rates', 'finishing_rates',
        'branches', 'services'
      )
  ),
  'dedicated owner has no relation privilege outside engine dependencies'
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
      AND acl_record.grantee = 'swiftpress_colored_cost_owner'::regrole
  ),
  'dedicated owner has no payment, order, queue, claim, inventory, or release authority'
);

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role('anon', 'swiftpress_colored_cost_owner', 'MEMBER')
  AND NOT pg_catalog.pg_has_role(
    'authenticated', 'swiftpress_colored_cost_owner', 'MEMBER'
  )
  AND NOT pg_catalog.pg_has_role(
    'service_role', 'swiftpress_colored_cost_owner', 'MEMBER'
  ),
  'API roles have no membership in the dedicated Colored owner'
);

SELECT extensions.is(
  (
    SELECT COALESCE(
      pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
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
    WHERE 'swiftpress_colored_cost_owner'::regrole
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
  'dedicated owner has exactly nine narrow table-command policies'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    WHERE 'swiftpress_colored_cost_owner'::regrole
      = ANY (policy_record.polroles)
      AND lower(
        COALESCE(pg_catalog.pg_get_expr(
          policy_record.polqual, policy_record.polrelid
        ), '') || ' ' ||
        COALESCE(pg_catalog.pg_get_expr(
          policy_record.polwithcheck, policy_record.polrelid
        ), '')
      ) ~ 'current_profile_id|current_user_role|can_access_branch|guest_session|auth\.'
  ),
  'dedicated policies contain no API actor or Guest-token traversal'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%colored-printable-color-v5%'
      AND prosrc LIKE '%17.29%'
      AND prosrc LIKE '%26.73%'
      AND prosrc LIKE '%40.97%'
      AND prosrc LIKE '%MONOCHROME%'
      AND prosrc LIKE '%colored_blank%'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_colored_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'isolated calculator retains frozen V5, tier, monochrome, and blank rules'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM (VALUES
     ('public.get_guest_colored_print_cost_preview(uuid,text,uuid)'::regprocedure),
     ('public.calculate_guest_colored_print_cost(uuid,text,uuid)'::regprocedure),
     ('public.proceed_guest_colored_print_submission(uuid,text,uuid)'::regprocedure)
   ) AS wrapper(signature)
   JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = wrapper.signature
   WHERE pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_function_owner'),
  3::bigint,
  'Guest Colored wrapper ownership remains unchanged'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM (VALUES
     ('public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure),
     ('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure),
     ('public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure)
   ) AS wrapper(signature)
   JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = wrapper.signature
   WHERE pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_registered_order_owner'),
  3::bigint,
  'Registered Colored wrapper ownership remains unchanged'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%colored-printable-color-v4%'
      AND prosrc LIKE '%colored-printable-color-v5%'
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),
  'frozen registered payment finalizer retains V4 and V5 compatibility'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%colored-printable-color-v5%'
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT prosrc LIKE '%colored-printable-color-v5%'
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure),
  'Guest Colored configuration remains current-V5 only'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-4000-8000-000000169001',
   'Colored Integration Branch 169', 'QA 169', true),
  ('00000000-0000-4000-8000-000000169002',
   'Colored Other Branch 169', 'QA Other 169', true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000169001' OR id='00000000-0000-4000-8000-000000169002';

-- Explicit isolated fixture stock for the current physical finishing selection.
UPDATE public.branch_inventory SET quantity_on_hand=10 WHERE branch_id='00000000-0000-4000-8000-000000169001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='folder_long');

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  ('00000000-0000-4000-8000-000000169011', 'authenticated',
   'authenticated', 'colored-owner-169@example.invalid', '',
   pg_catalog.clock_timestamp(), '{}', '{}', pg_catalog.clock_timestamp(),
   pg_catalog.clock_timestamp()),
  ('00000000-0000-4000-8000-000000169012', 'authenticated',
   'authenticated', 'colored-other-169@example.invalid', '',
   pg_catalog.clock_timestamp(), '{}', '{}', pg_catalog.clock_timestamp(),
   pg_catalog.clock_timestamp());

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-4000-8000-000000169011',
   'Colored Owner 169', 'customer', NULL, true),
  ('00000000-0000-4000-8000-000000169012',
   'Colored Other 169', 'customer', NULL, true);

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
  stock_session_id uuid;
  stock_access_token text;
  owner_submission_id uuid;
  stock_submission_id uuid;
BEGIN
  SELECT created.session_id, created.access_token
  INTO owner_session_id, owner_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000169001'
  ) AS created;

  SELECT created.session_id, created.access_token
  INTO same_branch_session_id, same_branch_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000169001'
  ) AS created;

  SELECT created.session_id, created.access_token
  INTO other_branch_session_id, other_branch_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000169002'
  ) AS created;

  SELECT created.session_id, created.access_token
  INTO stock_session_id, stock_access_token
  FROM public.create_guest_session(
    '00000000-0000-4000-8000-000000169001'
  ) AS created;

  owner_submission_id := public.create_guest_submission(
    owner_session_id, owner_access_token, 'colored_print'
  );
  stock_submission_id := public.create_guest_submission(
    stock_session_id, stock_access_token, 'colored_print'
  );

  PERFORM pg_catalog.set_config(
    'swiftpress.test169_owner_session_id', owner_session_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_owner_access_token', owner_access_token, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_same_session_id', same_branch_session_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_same_access_token', same_branch_access_token, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_other_session_id', other_branch_session_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_other_access_token', other_branch_access_token, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_stock_session_id', stock_session_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_stock_access_token', stock_access_token, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_owner_submission_id', owner_submission_id::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_stock_submission_id', stock_submission_id::text, true
  );
END;
$create_guest_context$;

RESET ROLE;

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES
  ('00000000-0000-4000-8000-000000169201',
   pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid,
   1, 'walk_in_temporary', 'Guest-Colored-6-pages-169.pdf',
   'application/pdf', 'pdf', 6000, repeat('a', 64), repeat('a', 64),
   'order-files', 'walk-in/169/owner/1', 6, 'valid'),
  ('00000000-0000-4000-8000-000000169202',
   pg_catalog.current_setting('swiftpress.test169_stock_submission_id')::uuid,
   1, 'walk_in_temporary', 'Guest-Colored-Stock-169.pdf',
   'application/pdf', 'pdf', 1000, repeat('b', 64), repeat('b', 64),
   'order-files', 'walk-in/169/stock/1', 1, 'valid');

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES
  ('00000000-0000-4000-8000-000000169301',
   '00000000-0000-4000-8000-000000169201', 'colored_print',
   'completed', 'swiftpress-integration-test-169', 6,
   '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,
   pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()),
  ('00000000-0000-4000-8000-000000169302',
   '00000000-0000-4000-8000-000000169202', 'colored_print',
   'completed', 'swiftpress-integration-test-169', 1,
   '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,
   pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp());

WITH page_fixture AS (
  SELECT * FROM (VALUES
    (1, 'colored_minimum', 'Minimum Color', 2.00::numeric, 2.00::numeric,
     10.00::numeric, 'ACTUAL_COLOR', 'colored', false, 'DETECTED'),
    (2, 'colored_quarter', 'Quarter Color', 4.00::numeric, 10.00::numeric,
     20.00::numeric, 'ACTUAL_COLOR', 'colored', false, 'DETECTED'),
    (3, 'colored_medium', 'Medium Color', 6.00::numeric, 20.00::numeric,
     30.00::numeric, 'ACTUAL_COLOR', 'colored', false, 'DETECTED'),
    (4, 'colored_whole', 'Whole Color', 8.00::numeric, 45.00::numeric,
     50.00::numeric, 'ACTUAL_COLOR', 'colored', false, 'DETECTED'),
    (5, 'bw_minimum', 'Minimum B&W', 10.00::numeric, 0.00::numeric,
     0.00::numeric, 'MONOCHROME', 'bw', false, 'NOT_DETECTED'),
    (6, 'colored_blank', 'Blank', 0.00::numeric, 0.00::numeric,
     0.00::numeric, 'BLANK', 'blank', true, 'NOT_DETECTED')
  ) AS fixture(
    page_number, tier_code, tier_name, black_pct, colored_pct, pricing_pct,
    classification, pricing_family, is_blank, color_state
  )
)
INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct,
  analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000169301',
  fixture.page_number,
  tier_record.id,
  fixture.tier_code,
  fixture.tier_name,
  false,
  fixture.black_pct,
  fixture.colored_pct,
  fixture.pricing_pct,
  pg_catalog.jsonb_build_object(
    'algorithm_version', 'colored-printable-color-v5',
    'page_classification', fixture.classification,
    'pricing_family', fixture.pricing_family,
    'is_blank', fixture.is_blank,
    'commercial_coverage_pct',
      CASE WHEN fixture.classification = 'MONOCHROME' THEN 10
           WHEN fixture.classification = 'BLANK' THEN 0
           ELSE fixture.pricing_pct END,
    'colored_pricing_coverage_pct', fixture.pricing_pct,
    'color_detection_state', fixture.color_state,
    'visual_content_state', 'NOT_DETECTED',
    'visual_content_union_pct', 0,
    'visual_surcharge_tier', NULL,
    'visual_only', false,
    'logo_coverage_pct', 0,
    'logo_state', 'NOT_DETECTED'
  )
FROM page_fixture AS fixture
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code = CASE
       WHEN fixture.classification = 'MONOCHROME' THEN 'bw_print'
       ELSE 'colored_print'
     END
 AND tier_record.tier_code = fixture.tier_code
 AND tier_record.is_active;

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct,
  analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000169302', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, false,
  2, 2, 10,
  '{
    "algorithm_version":"colored-printable-color-v5",
    "page_classification":"ACTUAL_COLOR",
    "pricing_family":"colored",
    "is_blank":false,
    "commercial_coverage_pct":10,
    "colored_pricing_coverage_pct":10,
    "color_detection_state":"DETECTED",
    "visual_content_state":"NOT_DETECTED",
    "visual_content_union_pct":0,
    "visual_surcharge_tier":null,
    "visual_only":false,
    "logo_coverage_pct":0,
    "logo_state":"NOT_DETECTED"
  }'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'colored_print'
  AND tier_record.tier_code = 'colored_minimum'
  AND tier_record.is_active;

SET LOCAL ROLE service_role;

DO $capture_guest_configuration_and_cost$
DECLARE
  captured_configuration jsonb;
  captured_preview jsonb;
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    captured_configuration := public.set_guest_colored_print_configuration(
      pg_catalog.current_setting('swiftpress.test169_owner_session_id')::uuid,
      pg_catalog.current_setting('swiftpress.test169_owner_access_token'),
      pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid,
      'a4', NULL, 2, 'folder_long', 2, '[]'::jsonb
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration', captured_configuration::text, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration', 'null', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_configuration_message', captured_message, true
    );
  END;

  BEGIN
    captured_preview := public.calculate_guest_colored_print_cost(
      pg_catalog.current_setting('swiftpress.test169_owner_session_id')::uuid,
      pg_catalog.current_setting('swiftpress.test169_owner_access_token'),
      pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_preview', captured_preview::text, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_preview', 'null', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cost_message', captured_message, true
    );
  END;
END;
$capture_guest_configuration_and_cost$;

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test169_configuration_succeeded'
  )::boolean,
  pg_catalog.format(
    'service-role Guest boundary saves default-paper configuration [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test169_configuration_sqlstate'),
    pg_catalog.current_setting('swiftpress.test169_configuration_message')
  )
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test169_cost_succeeded')::boolean,
  pg_catalog.format(
    'service-role Guest Colored cost boundary succeeds [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test169_cost_sqlstate'),
    pg_catalog.current_setting('swiftpress.test169_cost_message')
  )
);

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test169_preview')::jsonb
    ->>'total_pages')::integer,
  6,
  'Guest preview represents all six analyzed pages'
);

SELECT extensions.is(
  pg_catalog.jsonb_build_object(
    'printable', (pg_catalog.current_setting(
      'swiftpress.test169_preview')::jsonb->>'printable_pages')::integer,
    'blank', (pg_catalog.current_setting(
      'swiftpress.test169_preview')::jsonb->>'blank_pages')::integer,
    'mono', (pg_catalog.current_setting(
      'swiftpress.test169_preview')::jsonb
        ->'calculation_snapshot'->>'monochrome_pages_per_copy')::integer,
    'color', (pg_catalog.current_setting(
      'swiftpress.test169_preview')::jsonb
        ->'calculation_snapshot'->>'actual_color_pages_per_copy')::integer
  ),
  '{"blank":1,"color":4,"mono":1,"printable":5}'::jsonb,
  'V5 counts distinguish color, monochrome, and true blank pages'
);

SELECT extensions.is(
  (SELECT pg_catalog.jsonb_object_agg(
      metadata->>'colored_tier_code', unit_amount
      ORDER BY metadata->>'colored_tier_code' COLLATE "C"
    )
   FROM public.submission_cost_items
   WHERE submission_id = pg_catalog.current_setting(
     'swiftpress.test169_owner_submission_id'
   )::uuid
     AND metadata->>'colored_tier_code' IN (
       'colored_minimum', 'colored_quarter', 'colored_medium', 'colored_whole'
     )),
  '{
    "colored_medium":10.00,
    "colored_minimum":5.00,
    "colored_quarter":8.00,
    "colored_whole":15.00
  }'::jsonb,
  'all four current Colored coverage tiers retain frozen rates'
);

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test169_preview')::jsonb
    ->>'subtotal_amount')::numeric,
  79.00::numeric,
  'four color tiers plus one B&W-priced page derive exact subtotal for two copies'
);

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test169_preview')::jsonb
    ->>'finishing_amount')::numeric,
  14.00::numeric,
  'two Long Folders at the approved rate derive exact finishing amount'
);

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test169_preview')::jsonb
    ->>'total_amount')::numeric,
  93.00::numeric,
  'Guest Colored authoritative total reconciles exactly'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM public.submission_cost_items
   WHERE submission_id = pg_catalog.current_setting(
     'swiftpress.test169_owner_submission_id'
   )::uuid),
  7::bigint,
  'six page rows and one finishing row are persisted'
);

SELECT extensions.ok(
  (SELECT count(*) = 1
   FROM public.submission_cost_items
   WHERE submission_id = pg_catalog.current_setting(
     'swiftpress.test169_owner_submission_id'
   )::uuid
     AND metadata->>'classification' = 'MONOCHROME'
     AND metadata->>'pricing_family' = 'bw'
     AND unit_amount = 1.50)
  AND
  (SELECT count(*) = 1
   FROM public.submission_cost_items
   WHERE submission_id = pg_catalog.current_setting(
     'swiftpress.test169_owner_submission_id'
   )::uuid
     AND metadata->>'classification' = 'BLANK'
     AND metadata->>'production_skipped' = 'true'
     AND unit_amount = 0),
  'monochrome uses B&W pricing and true blank remains zero and skipped'
);

SELECT extensions.ok(
  (SELECT preview->>'paper_stock' IS NULL
      AND preview->>'paper_stock_display_name' = 'Standard Bond'
   FROM (SELECT pg_catalog.current_setting(
     'swiftpress.test169_preview')::jsonb AS preview) AS captured),
  'NULL optional paper stock resolves to supported Standard Bond'
);

SELECT extensions.ok(
  (SELECT preview ?& ARRAY[
      'submission_id', 'status', 'is_locked', 'branch', 'service',
      'paper_size', 'paper_stock', 'paper_stock_display_name', 'quantity',
      'total_pages', 'printable_pages', 'blank_pages',
      'uses_provisional_configuration', 'files', 'finishing_items',
      'cost_items', 'subtotal_amount', 'finishing_amount', 'total_amount',
      'calculation_snapshot'
    ]
    AND preview->'service'->>'code' = 'colored_print'
    AND pg_catalog.jsonb_typeof(preview->'files') = 'array'
    AND pg_catalog.jsonb_typeof(preview->'cost_items') = 'array'
   FROM (SELECT pg_catalog.current_setting(
     'swiftpress.test169_preview')::jsonb AS preview) AS captured),
  'Guest response remains parseColoredCostPreview-compatible'
);

SELECT extensions.ok(
  (SELECT snapshot->>'version' = '5'
      AND snapshot->>'algorithm_version' = 'colored-printable-color-v5'
      AND pg_catalog.jsonb_array_length(snapshot->'page_analyses') = 6
   FROM (SELECT pg_catalog.current_setting(
     'swiftpress.test169_preview')::jsonb->'calculation_snapshot'
       AS snapshot) AS captured),
  'Guest snapshot retains current V5 identity and every page'
);

SET LOCAL ROLE service_role;
DO $capture_optional_stock$
DECLARE
  captured jsonb;
BEGIN
  captured := public.set_guest_colored_print_configuration(
    pg_catalog.current_setting('swiftpress.test169_stock_session_id')::uuid,
    pg_catalog.current_setting('swiftpress.test169_stock_access_token'),
    pg_catalog.current_setting('swiftpress.test169_stock_submission_id')::uuid,
    'a4', 'c2s_glossy_120', 1, 'none', NULL, '[]'::jsonb
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_stock_configuration', captured::text, true
  );
END;
$capture_optional_stock$;
RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting(
    'swiftpress.test169_stock_configuration'
  )::jsonb->>'paper_stock' = 'c2s_glossy_120',
  'explicit optional Colored paper stock remains supported'
);

SET LOCAL ROLE service_role;
DO $capture_guest_denials$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_guest_colored_print_cost(
      pg_catalog.current_setting('swiftpress.test169_same_session_id')::uuid,
      pg_catalog.current_setting('swiftpress.test169_same_access_token'),
      pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cross_guest_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cross_guest_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cross_guest_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_cross_guest_message', captured_message, true
    );
  END;

  BEGIN
    PERFORM public.calculate_guest_colored_print_cost(
      pg_catalog.current_setting('swiftpress.test169_other_session_id')::uuid,
      pg_catalog.current_setting('swiftpress.test169_other_access_token'),
      pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_branch_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_branch_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_branch_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_branch_message', captured_message, true
    );
  END;
END;
$capture_guest_denials$;
RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test169_cross_guest_succeeded')::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test169_cross_guest_sqlstate') = 'P0002'
  AND pg_catalog.current_setting(
    'swiftpress.test169_cross_guest_message') =
      'SwiftPress Colored submission stock and size are not eligible for costing',
  pg_catalog.format(
    'Guest cannot cost another Guest submission [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test169_cross_guest_sqlstate'),
    pg_catalog.current_setting('swiftpress.test169_cross_guest_message')
  )
);

SELECT extensions.ok(
  NOT pg_catalog.current_setting('swiftpress.test169_branch_succeeded')::boolean
  AND pg_catalog.current_setting('swiftpress.test169_branch_sqlstate') = 'P0002'
  AND pg_catalog.current_setting('swiftpress.test169_branch_message') =
      'SwiftPress Colored submission stock and size are not eligible for costing',
  pg_catalog.format(
    'branch mismatch fails closed [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test169_branch_sqlstate'),
    pg_catalog.current_setting('swiftpress.test169_branch_message')
  )
);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, subtotal_amount, finishing_amount, addon_amount,
  total_amount, branch_locked_at
)
VALUES (
  '00000000-0000-4000-8000-000000169101',
  '00000000-0000-4000-8000-000000169001',
  '00000000-0000-4000-8000-000000169011',
  'colored_print', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0,
  pg_catalog.clock_timestamp()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES (
  '00000000-0000-4000-8000-000000169211',
  '00000000-0000-4000-8000-000000169101', 1, 'registered',
  'Registered-Colored-V5-169.pdf', 'application/pdf', 'pdf', 1000,
  repeat('c', 64), repeat('c', 64), 'order-files',
  'registered/169/colored/1', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000169311',
  '00000000-0000-4000-8000-000000169211', 'colored_print',
  'completed', 'swiftpress-integration-test-169', 1,
  '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,
  pg_catalog.clock_timestamp(), pg_catalog.clock_timestamp()
);

INSERT INTO public.file_page_analyses (
  file_analysis_id, page_number, coverage_tier_id,
  tier_code_snapshot, tier_name_snapshot, has_graphic,
  black_coverage_pct, colored_coverage_pct, colored_pricing_coverage_pct,
  analysis_payload
)
SELECT
  '00000000-0000-4000-8000-000000169311', 1, tier_record.id,
  tier_record.tier_code, tier_record.display_name, false, 2, 2, 10,
  '{
    "algorithm_version":"colored-printable-color-v5",
    "page_classification":"ACTUAL_COLOR",
    "pricing_family":"colored",
    "is_blank":false,
    "commercial_coverage_pct":10,
    "colored_pricing_coverage_pct":10,
    "color_detection_state":"DETECTED",
    "visual_content_state":"NOT_DETECTED",
    "visual_content_union_pct":0,
    "visual_surcharge_tier":null,
    "visual_only":false,
    "logo_coverage_pct":0,
    "logo_state":"NOT_DETECTED"
  }'::jsonb
FROM public.coverage_tiers AS tier_record
WHERE tier_record.service_code = 'colored_print'
  AND tier_record.tier_code = 'colored_minimum'
  AND tier_record.is_active;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000169011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_registered_cost$
DECLARE
  captured jsonb;
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    captured := public.calculate_registered_customer_colored_print_cost(
      '00000000-0000-4000-8000-000000169101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_preview', captured::text, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_succeeded', 'true', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_sqlstate', '', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_message', '', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_preview', 'null', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_message', captured_message, true
    );
  END;
END;
$capture_registered_cost$;

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test169_registered_succeeded')::boolean
  AND (pg_catalog.current_setting(
    'swiftpress.test169_registered_preview')::jsonb
      ->>'total_amount')::numeric = 5.00,
  pg_catalog.format(
    'Registered current V5 Colored costing remains valid [SQLSTATE=%s MESSAGE=%s]',
    pg_catalog.current_setting('swiftpress.test169_registered_sqlstate'),
    pg_catalog.current_setting('swiftpress.test169_registered_message')
  )
);

SET LOCAL ROLE authenticated;
DO $capture_registered_guest_denial$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_registered_customer_colored_print_cost(
      pg_catalog.current_setting('swiftpress.test169_owner_submission_id')::uuid
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_guest_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_guest_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_guest_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_registered_guest_message', captured_message, true
    );
  END;
END;
$capture_registered_guest_denial$;
RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test169_registered_guest_succeeded')::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test169_registered_guest_sqlstate') = 'P0002',
  'Registered wrapper cannot cost a Guest submission'
);

SET LOCAL ROLE service_role;
DO $capture_guest_registered_denial$
DECLARE
  captured_sqlstate text;
  captured_message text;
BEGIN
  BEGIN
    PERFORM public.calculate_guest_colored_print_cost(
      pg_catalog.current_setting('swiftpress.test169_owner_session_id')::uuid,
      pg_catalog.current_setting('swiftpress.test169_owner_access_token'),
      '00000000-0000-4000-8000-000000169101'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_guest_registered_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE,
      captured_message = MESSAGE_TEXT;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_guest_registered_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_guest_registered_sqlstate', captured_sqlstate, true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_guest_registered_message', captured_message, true
    );
  END;
END;
$capture_guest_registered_denial$;
RESET ROLE;

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test169_guest_registered_succeeded')::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test169_guest_registered_sqlstate') = 'P0002',
  'Guest wrapper cannot cost a Registered submission'
);

CREATE TEMP TABLE snapshot_counts_169 (
  kind text PRIMARY KEY,
  source_pages integer,
  printable_pages integer,
  blank_pages integer,
  monochrome_pages integer,
  scanned_pages integer,
  actual_color_pages integer
);

GRANT INSERT, SELECT ON snapshot_counts_169
TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;

INSERT INTO snapshot_counts_169
SELECT 'v4', counts.*
FROM public.swiftpress_colored_snapshot_production_counts(
  '{
    "version":4,
    "service_code":"colored_print",
    "algorithm_version":"colored-printable-color-v4",
    "source_pages_per_copy":3,
    "printable_pages_per_copy":2,
    "blank_pages_skipped_per_copy":1,
    "monochrome_pages_per_copy":0,
    "scanned_pages_per_copy":1,
    "actual_color_pages_per_copy":1,
    "subtotal_amount":10,
    "finishing_amount":0,
    "total_amount":10,
    "files":[{
      "file_id":"00000000-0000-4000-8000-000000169221",
      "canonical_artifact_contract":1,
      "canonical_mime_type":"application/pdf",
      "canonical_sha256_hex":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "canonical_object_identity_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      "canonical_page_count":3
    }],
    "page_analyses":[
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v4","page_classification":"BLANK"}},
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v4","page_classification":"SCANNED"}},
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v4","page_classification":"ACTUAL_COLOR"}}
    ],
    "finishing_items":[]
  }'::jsonb
) AS counts;

INSERT INTO snapshot_counts_169
SELECT 'v5', counts.*
FROM public.swiftpress_colored_snapshot_production_counts(
  '{
    "version":5,
    "service_code":"colored_print",
    "algorithm_version":"colored-printable-color-v5",
    "source_pages_per_copy":3,
    "printable_pages_per_copy":2,
    "blank_pages_skipped_per_copy":1,
    "monochrome_pages_per_copy":1,
    "actual_color_pages_per_copy":1,
    "subtotal_amount":10,
    "finishing_amount":0,
    "total_amount":10,
    "files":[{
      "file_id":"00000000-0000-4000-8000-000000169222",
      "canonical_artifact_contract":1,
      "canonical_mime_type":"application/pdf",
      "canonical_sha256_hex":"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
      "canonical_object_identity_sha256":"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd",
      "canonical_page_count":3
    }],
    "page_analyses":[
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v5","page_classification":"BLANK"}},
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v5","page_classification":"MONOCHROME"}},
      {"analysis_payload":{"algorithm_version":"colored-printable-color-v5","page_classification":"ACTUAL_COLOR"}}
    ],
    "finishing_items":[]
  }'::jsonb
) AS counts;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

SELECT extensions.is(
  (SELECT pg_catalog.to_jsonb(snapshot_counts_169) - 'kind'
   FROM snapshot_counts_169 WHERE kind = 'v4'),
  '{
    "source_pages":3,"printable_pages":2,"blank_pages":1,
    "monochrome_pages":0,"scanned_pages":1,"actual_color_pages":1
  }'::jsonb,
  'frozen V4 snapshot compatibility retains scanned-page semantics'
);

SELECT extensions.is(
  (SELECT pg_catalog.to_jsonb(snapshot_counts_169) - 'kind'
   FROM snapshot_counts_169 WHERE kind = 'v5'),
  '{
    "source_pages":3,"printable_pages":2,"blank_pages":1,
    "monochrome_pages":1,"scanned_pages":0,"actual_color_pages":1
  }'::jsonb,
  'V5 remains the active snapshot generation with zero legacy scanned pages'
);

SELECT extensions.ok(
  (SELECT prosrc LIKE '%colored-printable-color-v5%'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.get_guest_colored_print_analysis_results(uuid,text,uuid)'::regprocedure),
  'Guest analysis reader remains pinned to current V5 evidence'
);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  quantity, subtotal_amount, finishing_amount, addon_amount, total_amount,
  branch_locked_at
)
SELECT
  fixture.id, '00000000-0000-4000-8000-000000169001',
  '00000000-0000-4000-8000-000000169011', fixture.service_code,
  'registered', 'draft', 1, 0, 0, 0, 0, pg_catalog.clock_timestamp()
FROM (VALUES
  ('00000000-0000-4000-8000-000000169111'::uuid, 'bw_print'),
  ('00000000-0000-4000-8000-000000169112'::uuid, 'book_binding'),
  ('00000000-0000-4000-8000-000000169113'::uuid, 'photo_print'),
  ('00000000-0000-4000-8000-000000169114'::uuid, 'tarpaulin_printing')
) AS fixture(id, service_code);

GRANT swiftpress_colored_cost_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_colored_cost_owner;

DO $capture_non_colored_isolation$
DECLARE
  bw_count bigint;
  book_count bigint;
  photo_count bigint;
  tarpaulin_count bigint;
  captured_sqlstate text;
BEGIN
  SELECT count(*) INTO bw_count FROM public.order_submissions
  WHERE service_code = 'bw_print';
  SELECT count(*) INTO book_count FROM public.order_submissions
  WHERE service_code = 'book_binding';
  SELECT count(*) INTO photo_count FROM public.order_submissions
  WHERE service_code = 'photo_print';
  SELECT count(*) INTO tarpaulin_count FROM public.order_submissions
  WHERE service_code = 'tarpaulin_printing';

  PERFORM pg_catalog.set_config(
    'swiftpress.test169_bw_visible', bw_count::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_book_visible', book_count::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_photo_visible', photo_count::text, true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test169_tarpaulin_visible', tarpaulin_count::text, true
  );

  BEGIN
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, description,
      quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      '00000000-0000-4000-8000-000000169111', 'document_page',
      'bw_print', 'Forbidden non-Colored insert 169', 1, 1, false, '{}'
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_non_colored_insert_succeeded', 'true', true
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS captured_sqlstate = RETURNED_SQLSTATE;
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_non_colored_insert_succeeded', 'false', true
    );
    PERFORM pg_catalog.set_config(
      'swiftpress.test169_non_colored_insert_sqlstate', captured_sqlstate, true
    );
  END;
END;
$capture_non_colored_isolation$;

RESET ROLE;
REVOKE swiftpress_colored_cost_owner FROM postgres;

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test169_bw_visible')::bigint,
  0::bigint,
  'B&W rows remain invisible to the Colored owner'
);

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test169_book_visible')::bigint,
  0::bigint,
  'Book Binding rows remain invisible to the Colored owner'
);

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test169_photo_visible')::bigint,
  0::bigint,
  'Photo rows remain invisible to the Colored owner'
);

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test169_tarpaulin_visible')::bigint,
  0::bigint,
  'Tarpaulin rows remain invisible to the Colored owner'
);

SELECT extensions.ok(
  NOT pg_catalog.current_setting(
    'swiftpress.test169_non_colored_insert_succeeded')::boolean
  AND pg_catalog.current_setting(
    'swiftpress.test169_non_colored_insert_sqlstate') = '42501',
  'Colored owner cannot create a B&W cost row'
);

SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(proowner)
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
  'swiftpress_bw_cost_owner',
  'B&W dedicated execution owner remains unchanged'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,
     'public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,
     'public.calculate_registered_customer_tarpaulin_cost(uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner)
       = 'swiftpress_registered_order_owner'),
  3::bigint,
  'Book, Photo, and Tarpaulin commercial ownership remains unchanged'
);

SELECT extensions.ok(
  (SELECT count(*) = 40
   FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE')
  AND EXISTS (
    SELECT 1 FROM supabase_migrations.schema_migrations
    WHERE version = '20260920210000'
      AND name = 'isolate_colored_cost_engine_execution'
  ),
  'application table count remains 40 and migration ledger is current'
);

SELECT * FROM extensions.finish();
ROLLBACK;
