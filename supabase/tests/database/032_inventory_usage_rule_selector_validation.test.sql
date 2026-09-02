BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- FUNCTION, TRIGGER, ACL, AND LEAST-PRIVILEGE CONTRACT
-- ============================================================

SELECT ok(
  to_regprocedure(
    'public.validate_inventory_usage_rule()'
  ) IS NOT NULL,
  'validate_inventory_usage_rule exists'
);

SELECT is(
  (
    SELECT function_record.prorettype::regtype::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  'trigger'::text,
  'validate_inventory_usage_rule returns trigger'
);

SELECT is(
  (
    SELECT language_record.lanname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_language AS language_record
      ON language_record.oid =
        function_record.prolang
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  'plpgsql'::text,
  'validate_inventory_usage_rule uses plpgsql'
);

SELECT is(
  (
    SELECT owner_record.rolname::text
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_roles AS owner_record
      ON owner_record.oid =
        function_record.proowner
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  'swiftpress_function_owner'::text,
  'validate_inventory_usage_rule has the protected owner'
);

SELECT is(
  (
    SELECT function_record.prosecdef
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  true,
  'validate_inventory_usage_rule is SECURITY DEFINER'
);

SELECT is(
  (
    SELECT function_record.provolatile::text
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  'v'::text,
  'validate_inventory_usage_rule is VOLATILE'
);

SELECT is(
  (
    SELECT function_record.pronargs
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  0::smallint,
  'validate_inventory_usage_rule has zero arguments'
);

SELECT is(
  (
    SELECT function_record.proconfig
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
  ),
  ARRAY['search_path=pg_catalog']::text[],
  'validate_inventory_usage_rule has the exact safe search_path'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_usage_rules'::regclass
      AND trigger_record.tgname =
        'validate_inventory_usage_rule'
      AND trigger_record.tgfoid =
        'public.validate_inventory_usage_rule()'::regprocedure
      AND trigger_record.tgtype = 23
      AND trigger_record.tgenabled = 'O'
      AND trigger_record.tgisinternal = false
  ),
  'inventory_usage_rules has the approved enabled row-level BEFORE INSERT OR UPDATE trigger'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_trigger AS trigger_record
    WHERE trigger_record.tgrelid =
        'public.inventory_usage_rules'::regclass
      AND trigger_record.tgname =
        'validate_inventory_usage_rule'
      AND trigger_record.tgisinternal = false
  ),
  1::bigint,
  'the approved validation trigger exists exactly once'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault(
          'f',
          function_record.proowner
        )
      )
    ) AS acl_record
    WHERE function_record.oid =
      to_regprocedure(
        'public.validate_inventory_usage_rule()'
      )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type =
        'EXECUTE'
  ),
  'PUBLIC cannot execute validate_inventory_usage_rule'
);

SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.validate_inventory_usage_rule()',
    'EXECUTE'
  ),
  'anon cannot execute validate_inventory_usage_rule directly'
);

SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.validate_inventory_usage_rule()',
    'EXECUTE'
  ),
  'authenticated cannot execute validate_inventory_usage_rule directly'
);

SELECT ok(
  NOT has_function_privilege(
    'service_role',
    'public.validate_inventory_usage_rule()',
    'EXECUTE'
  ),
  'service_role cannot execute validate_inventory_usage_rule directly'
);

SELECT ok(
  has_function_privilege(
    'swiftpress_function_owner',
    'public.validate_inventory_usage_rule()',
    'EXECUTE'
  ),
  'swiftpress_function_owner retains owner execution privilege'
);

SELECT ok(
  NOT has_schema_privilege(
    'swiftpress_function_owner',
    'public',
    'CREATE'
  ),
  'swiftpress_function_owner does not retain CREATE on schema public'
);

SELECT is(
  (
    SELECT count(*)
    FROM pg_catalog.pg_auth_members
      AS membership_record
    JOIN pg_catalog.pg_roles AS granted_role
      ON granted_role.oid =
        membership_record.roleid
    JOIN pg_catalog.pg_roles AS member_role
      ON member_role.oid =
        membership_record.member
    WHERE granted_role.rolname =
        'swiftpress_function_owner'
      AND (
        member_role.rolname <> 'postgres'
        OR membership_record.inherit_option
        OR membership_record.set_option
      )
  ),
  0::bigint,
  'swiftpress_function_owner has no unsafe persistent role members'
);

CREATE TEMP TABLE
expected_inventory_validation_select_privileges (
  table_name text NOT NULL,
  column_name text NOT NULL,
  privilege_type text NOT NULL,
  PRIMARY KEY (
    table_name,
    column_name,
    privilege_type
  )
) ON COMMIT DROP;

INSERT INTO
expected_inventory_validation_select_privileges (
  table_name,
  column_name,
  privilege_type
)
VALUES
  ('services', 'code', 'SELECT'),
  ('services', 'is_active', 'SELECT'),

  ('inventory_items', 'id', 'SELECT'),
  ('inventory_items', 'code', 'SELECT'),
  ('inventory_items', 'display_name', 'SELECT'),
  ('inventory_items', 'category', 'SELECT'),
  ('inventory_items', 'base_unit', 'SELECT'),
  ('inventory_items', 'reporting_unit', 'SELECT'),
  ('inventory_items', 'units_per_reporting_unit', 'SELECT'),
  (
    'inventory_items',
    'default_minimum_threshold',
    'SELECT'
  ),
  ('inventory_items', 'is_active', 'SELECT'),

  ('coverage_tiers', 'id', 'SELECT'),
  ('coverage_tiers', 'service_code', 'SELECT'),
  ('coverage_tiers', 'trigger_type', 'SELECT'),
  (
    'coverage_tiers',
    'minimum_coverage_pct',
    'SELECT'
  ),
  (
    'coverage_tiers',
    'maximum_coverage_pct',
    'SELECT'
  ),
  ('coverage_tiers', 'is_active', 'SELECT'),

  ('photo_print_options', 'id', 'SELECT'),
  (
    'photo_print_options',
    'category',
    'SELECT'
  ),
  (
    'photo_print_options',
    'is_orderable',
    'SELECT'
  ),
  (
    'photo_print_options',
    'is_active',
    'SELECT'
  ),

  ('finishing_options', 'code', 'SELECT'),
  (
    'finishing_options',
    'is_active',
    'SELECT'
  ),

  ('tarpaulin_materials', 'id', 'SELECT'),
  (
    'tarpaulin_materials',
    'inventory_item_id',
    'SELECT'
  ),
  (
    'tarpaulin_materials',
    'is_active',
    'SELECT'
  ),

  (
    'tarpaulin_addon_options',
    'code',
    'SELECT'
  ),
  (
    'tarpaulin_addon_options',
    'is_active',
    'SELECT'
  );

SELECT set_eq(
  $$
    SELECT
      privilege_record.table_name::text,
      privilege_record.column_name::text,
      privilege_record.privilege_type::text
    FROM information_schema.column_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema =
        'public'
      AND privilege_record.table_name IN (
        'services',
        'inventory_items',
        'coverage_tiers',
        'photo_print_options',
        'finishing_options',
        'tarpaulin_materials',
        'tarpaulin_addon_options'
      )
  $$,
  $$
    SELECT
      expected.table_name,
      expected.column_name,
      expected.privilege_type
    FROM
      expected_inventory_validation_select_privileges
      AS expected
  $$,
  'protected-owner column privileges on selector-validation dependencies match the approved cumulative set'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.table_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema =
        'public'
      AND privilege_record.table_name IN (
        'services',
        'inventory_items',
        'coverage_tiers',
        'photo_print_options',
        'finishing_options',
        'tarpaulin_materials',
        'tarpaulin_addon_options',
        'inventory_usage_rules'
      )
      AND privilege_record.privilege_type IN (
        'INSERT',
        'UPDATE',
        'DELETE',
        'TRUNCATE',
        'TRIGGER',
        'REFERENCES'
      )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM information_schema.column_privileges
      AS privilege_record
    WHERE privilege_record.grantee =
        'swiftpress_function_owner'
      AND privilege_record.table_schema =
        'public'
      AND privilege_record.table_name IN (
        'services',
        'inventory_items',
        'coverage_tiers',
        'photo_print_options',
        'finishing_options',
        'tarpaulin_materials',
        'tarpaulin_addon_options',
        'inventory_usage_rules'
      )
      AND privilege_record.privilege_type IN (
        'INSERT',
        'UPDATE',
        'DELETE',
        'REFERENCES'
      )
  ),
  'selector validation grants no table or column mutation privileges'
);

-- ============================================================
-- CONFLICT-SAFE AUTHORITATIVE FIXTURES
-- ============================================================

INSERT INTO public.services (
  code,
  display_name,
  is_active,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode,
  is_provisional
)
VALUES
  (
    'bw_print',
    'B&W Print',
    true,
    true,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf', 'docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based',
    true
  ),
  (
    'colored_print',
    'Colored Print',
    true,
    true,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf', 'docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based',
    true
  ),
  (
    'book_binding',
    'Book Binding',
    true,
    true,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf', 'docx'],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ],
    'standard',
    'queue_based',
    true
  ),
  (
    'photo_print',
    'Photo Print',
    false,
    true,
    true,
    false,
    10,
    104857600,
    ARRAY['jpg', 'jpeg', 'png'],
    ARRAY[
      'image/jpeg',
      'image/png'
    ],
    'standard',
    'queue_based',
    true
  ),
  (
    'tarpaulin_printing',
    'Tarpaulin Printing',
    true,
    true,
    false,
    false,
    1,
    104857600,
    ARRAY[
      'pdf',
      'docx',
      'png',
      'jpg',
      'jpeg'
    ],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'image/png',
      'image/jpeg'
    ],
    'tarpaulin',
    'production_window',
    true
  )
ON CONFLICT (code) DO UPDATE
SET
  display_name =
    EXCLUDED.display_name,
  is_active =
    EXCLUDED.is_active,
  allows_registered_orders =
    EXCLUDED.allows_registered_orders,
  allows_walk_in_orders =
    EXCLUDED.allows_walk_in_orders,
  requires_afa =
    EXCLUDED.requires_afa,
  maximum_files =
    EXCLUDED.maximum_files,
  maximum_file_size_bytes =
    EXCLUDED.maximum_file_size_bytes,
  allowed_extensions =
    EXCLUDED.allowed_extensions,
  allowed_mime_types =
    EXCLUDED.allowed_mime_types,
  queue_lane =
    EXCLUDED.queue_lane,
  estimate_mode =
    EXCLUDED.estimate_mode,
  is_provisional =
    EXCLUDED.is_provisional;

INSERT INTO public.inventory_items (
  id,
  code,
  display_name,
  category,
  base_unit,
  reporting_unit,
  units_per_reporting_unit,
  default_minimum_threshold,
  is_active,
  is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000320101',
    'inventory_validation_item_032_active',
    'Inventory Validation Item 032 Active',
    'validation_fixture',
    'piece',
    NULL,
    1.0000,
    1.0000,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320102',
    'inventory_validation_item_032_inactive',
    'Inventory Validation Item 032 Inactive',
    'validation_fixture',
    'piece',
    NULL,
    1.0000,
    1.0000,
    false,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320103',
    'inventory_validation_item_032_other',
    'Inventory Validation Item 032 Other',
    'validation_fixture',
    'piece',
    NULL,
    1.0000,
    1.0000,
    true,
    false
  )
ON CONFLICT (id) DO UPDATE
SET
  is_active = EXCLUDED.is_active;

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type,
  is_active,
  is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000320201',
    'colored_print',
    'inventory_validation_colored_032',
    'Inventory Validation Colored 032',
    'minimum_text',
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320202',
    'bw_print',
    'inventory_validation_bw_032',
    'Inventory Validation B&W 032',
    'minimum_text',
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320203',
    'colored_print',
    'inventory_validation_inactive_032',
    'Inventory Validation Inactive 032',
    'minimum_text',
    false,
    false
  )
ON CONFLICT (id) DO UPDATE
SET
  service_code =
    EXCLUDED.service_code,
  is_active =
    EXCLUDED.is_active;

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  included_quantity,
  default_material,
  configuration,
  is_orderable,
  is_active,
  is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000320301',
    'inventory_validation_photo_active_032',
    'loose_print',
    'Inventory Validation Photo Active 032',
    NULL,
    NULL,
    '{}'::jsonb,
    true,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320302',
    'inventory_validation_photo_inactive_032',
    'loose_print',
    'Inventory Validation Photo Inactive 032',
    NULL,
    NULL,
    '{}'::jsonb,
    true,
    false,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320303',
    'inventory_validation_studio_032',
    'studio_display_only',
    'Inventory Validation Studio 032',
    NULL,
    NULL,
    '{}'::jsonb,
    false,
    true,
    false
  )
ON CONFLICT (id) DO UPDATE
SET
  category =
    EXCLUDED.category,
  is_orderable =
    EXCLUDED.is_orderable,
  is_active =
    EXCLUDED.is_active;

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis,
  is_active
)
VALUES
  (
    'staple',
    'Staple',
    'per_copy',
    true
  ),
  (
    'folder',
    'Folder',
    'manual_quantity',
    true
  ),
  (
    'lamination',
    'Lamination',
    'per_selected_piece',
    false
  )
ON CONFLICT (code) DO UPDATE
SET
  display_name =
    EXCLUDED.display_name,
  charging_basis =
    EXCLUDED.charging_basis,
  is_active =
    EXCLUDED.is_active;

INSERT INTO public.tarpaulin_materials (
  id,
  code,
  display_name,
  weight_oz,
  inventory_item_id,
  is_default,
  is_active,
  is_provisional
)
VALUES
  (
    '00000000-0000-0000-0000-000000320401',
    'inventory_validation_material_active_032',
    'Inventory Validation Material Active 032',
    10.00,
    '00000000-0000-0000-0000-000000320101',
    false,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320402',
    'inventory_validation_material_other_032',
    'Inventory Validation Material Other 032',
    13.00,
    '00000000-0000-0000-0000-000000320103',
    false,
    true,
    false
  ),
  (
    '00000000-0000-0000-0000-000000320403',
    'inventory_validation_material_inactive_032',
    'Inventory Validation Material Inactive 032',
    15.00,
    '00000000-0000-0000-0000-000000320101',
    false,
    false,
    false
  )
ON CONFLICT (id) DO UPDATE
SET
  inventory_item_id =
    EXCLUDED.inventory_item_id,
  is_active =
    EXCLUDED.is_active;

INSERT INTO public.tarpaulin_addon_options (
  code,
  display_name,
  charging_basis,
  is_default,
  is_active,
  is_provisional
)
VALUES
  (
    'four_corner_eyelets',
    'Four-Corner Eyelets',
    'included_in_base',
    true,
    true,
    false
  ),
  (
    'perimeter_eyelets',
    'Perimeter Eyelets',
    'per_eyelet',
    false,
    true,
    false
  ),
  (
    'hemming_all_sides',
    'Hemming on All Sides',
    'per_linear_foot',
    false,
    false,
    false
  ),
  (
    'layout_design',
    'Layout and Design',
    'per_submission',
    false,
    true,
    false
  )
ON CONFLICT (code) DO UPDATE
SET
  display_name =
    EXCLUDED.display_name,
  charging_basis =
    EXCLUDED.charging_basis,
  is_default =
    EXCLUDED.is_default,
  is_active =
    EXCLUDED.is_active,
  is_provisional =
    EXCLUDED.is_provisional;

-- ============================================================
-- EXISTENCE AND ACTIVE-PARENT VALIDATION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'unknown_service_032',
      '00000000-0000-0000-0000-000000320101',
      'per_order'
    )
  $$,
  '23503',
  NULL::text,
  'unknown services fail closed'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000329901',
      'per_order'
    )
  $$,
  '23503',
  NULL::text,
  'unknown inventory items fail closed'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      'per_order'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active service'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      photo_option_id,
      finishing_code,
      consumption_basis,
      is_active
    )
    VALUES (
      '00000000-0000-0000-0000-000000320506',
      'photo_print',
      '00000000-0000-0000-0000-000000320102',
      '00000000-0000-0000-0000-000000320302',
      'lamination',
      'per_package',
      false
    )
  $$,
  'inactive rules may preserve inactive but otherwise compatible parents'
);

UPDATE public.services
SET is_active = true
WHERE code = 'photo_print';

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000320102',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active inventory item'
);

-- ============================================================
-- APPROVED VALID INSERTS
-- ============================================================

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320501',
      'bw_print',
      '00000000-0000-0000-0000-000000320101',
      'per_order'
    )
  $$,
  'selectorless rules remain legal because no complete required-selector truth table is approved'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      paper_size,
      coverage_tier_id,
      finishing_code,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320502',
      'colored_print',
      '00000000-0000-0000-0000-000000320101',
      'a4',
      '00000000-0000-0000-0000-000000320201',
      'staple',
      'per_printed_page'
    )
  $$,
  'Colored Print accepts document and Standard-finishing selectors'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      paper_size,
      finishing_code,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320503',
      'book_binding',
      '00000000-0000-0000-0000-000000320101',
      'long',
      'staple',
      'per_copy'
    )
  $$,
  'Book Binding accepts paper-size and Standard-finishing selectors'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      photo_option_id,
      photo_material,
      finishing_code,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320504',
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320301',
      'glossy',
      'staple',
      'per_selected_item'
    )
  $$,
  'Photo Print accepts Photo Print and Standard-finishing selectors'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      tarpaulin_material_id,
      tarpaulin_addon_code,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320505',
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320401',
      'perimeter_eyelets',
      'per_square_foot'
    )
  $$,
  'Tarpaulin accepts matching material and add-on selectors'
);

SELECT lives_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      id,
      service_code,
      inventory_item_id,
      consumption_basis
    )
    VALUES (
      '00000000-0000-0000-0000-000000320507',
      'colored_print',
      '00000000-0000-0000-0000-000000320101',
      'per_order'
    )
  $$,
  'an update-path fixture is created'
);

SELECT lives_ok(
  $$
    UPDATE public.inventory_usage_rules
    SET paper_size = 'short'
    WHERE id =
      '00000000-0000-0000-0000-000000320507'
  $$,
  'valid selector updates remain legal'
);

-- ============================================================
-- SERVICE-FAMILY COMPATIBILITY
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      photo_material,
      consumption_basis
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000320101',
      'glossy',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'document print rules reject Photo Print selectors'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      coverage_tier_id,
      consumption_basis
    )
    VALUES (
      'book_binding',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320202',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'Book Binding rejects page-coverage selectors'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      paper_size,
      consumption_basis
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      'a4',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'Photo Print rejects document selectors'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      finishing_code,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      'staple',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin rejects Standard-finishing selectors'
);

-- ============================================================
-- SELECTOR OWNERSHIP AND ACTIVE CONFIGURATION
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      coverage_tier_id,
      consumption_basis
    )
    VALUES (
      'colored_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320202',
      'per_package'
    )
  $$,
  '23514',
  NULL::text,
  'coverage tiers must belong to the selected service'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      coverage_tier_id,
      consumption_basis
    )
    VALUES (
      'colored_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320203',
      'per_package'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active coverage tier'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      photo_option_id,
      consumption_basis
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320302',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active orderable Photo Print option'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      photo_option_id,
      consumption_basis,
      is_active
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320303',
      'per_printed_piece',
      false
    )
  $$,
  '23514',
  NULL::text,
  'Photo Studio display-only options never participate in inventory rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      finishing_code,
      consumption_basis
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      'lamination',
      'per_printed_piece'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active finishing option'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      finishing_code,
      consumption_basis,
      is_active
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000320101',
      'folder',
      'per_selected_item',
      false
    )
  $$,
  '23514',
  NULL::text,
  'Folder is never tracked through inventory usage rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_material_id,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320402',
      'per_linear_foot'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin materials linked to inventory must match the rule inventory item'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_material_id,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000320403',
      'per_linear_foot'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active Tarpaulin material'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_addon_code,
      consumption_basis
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      'hemming_all_sides',
      'per_linear_foot'
    )
  $$,
  '23514',
  NULL::text,
  'active rules require an active Tarpaulin add-on'
);

-- ============================================================
-- UNKNOWN SELECTOR FAIL-CLOSED BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      coverage_tier_id,
      consumption_basis,
      is_active
    )
    VALUES (
      'colored_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000329902',
      'per_eyelet',
      false
    )
  $$,
  '23503',
  NULL::text,
  'unknown coverage tiers fail closed even for inactive rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      photo_option_id,
      consumption_basis,
      is_active
    )
    VALUES (
      'photo_print',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000329903',
      'per_eyelet',
      false
    )
  $$,
  '23503',
  NULL::text,
  'unknown Photo Print options fail closed even for inactive rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      finishing_code,
      consumption_basis,
      is_active
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000320101',
      'unknown_finishing_032',
      'per_eyelet',
      false
    )
  $$,
  '23503',
  NULL::text,
  'unknown finishing options fail closed even for inactive rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_material_id,
      consumption_basis,
      is_active
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      '00000000-0000-0000-0000-000000329904',
      'per_eyelet',
      false
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin materials fail closed even for inactive rules'
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_usage_rules (
      service_code,
      inventory_item_id,
      tarpaulin_addon_code,
      consumption_basis,
      is_active
    )
    VALUES (
      'tarpaulin_printing',
      '00000000-0000-0000-0000-000000320101',
      'unknown_addon_032',
      'per_eyelet',
      false
    )
  $$,
  '23503',
  NULL::text,
  'unknown Tarpaulin add-ons fail closed even for inactive rules'
);

-- ============================================================
-- UPDATE-PATH REVALIDATION
-- ============================================================

SELECT throws_ok(
  $$
    UPDATE public.inventory_usage_rules
    SET photo_material = 'matte'
    WHERE id =
      '00000000-0000-0000-0000-000000320507'
  $$,
  '23514',
  NULL::text,
  'updates cannot add selectors irrelevant to the existing service family'
);

SELECT throws_ok(
  $$
    UPDATE public.inventory_usage_rules
    SET
      inventory_item_id =
        '00000000-0000-0000-0000-000000320102',
      is_active = true
    WHERE id =
      '00000000-0000-0000-0000-000000320507'
  $$,
  '23514',
  NULL::text,
  'updates revalidate active inventory-item compatibility'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.inventory_usage_rules
    WHERE id IN (
      '00000000-0000-0000-0000-000000320501',
      '00000000-0000-0000-0000-000000320502',
      '00000000-0000-0000-0000-000000320503',
      '00000000-0000-0000-0000-000000320504',
      '00000000-0000-0000-0000-000000320505',
      '00000000-0000-0000-0000-000000320506',
      '00000000-0000-0000-0000-000000320507'
    )
  ),
  7::bigint,
  'all approved valid rules remain stored after rejected statements'
);

SELECT * FROM finish();

ROLLBACK;
