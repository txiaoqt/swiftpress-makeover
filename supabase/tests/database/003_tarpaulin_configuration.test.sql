BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.tarpaulin_settings') IS NOT NULL,
  'tarpaulin_settings table exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_sizes') IS NOT NULL,
  'tarpaulin_sizes table exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_materials') IS NOT NULL,
  'tarpaulin_materials table exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_rates') IS NOT NULL,
  'tarpaulin_rates table exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_addon_options') IS NOT NULL,
  'tarpaulin_addon_options table exists'
);

SELECT ok(
  to_regclass('public.tarpaulin_addon_rates') IS NOT NULL,
  'tarpaulin_addon_rates table exists'
);

SELECT ok(
  to_regclass('public.etc_baselines') IS NOT NULL,
  'etc_baselines table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COLUMN CONTRACTS
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_settings'
), 14::bigint, 'tarpaulin_settings has 14 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_sizes'
), 11::bigint, 'tarpaulin_sizes has 11 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_materials'
), 11::bigint, 'tarpaulin_materials has 11 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_rates'
), 9::bigint, 'tarpaulin_rates has 9 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_addon_options'
), 10::bigint, 'tarpaulin_addon_options has 10 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'tarpaulin_addon_rates'
), 9::bigint, 'tarpaulin_addon_rates has 9 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'etc_baselines'
), 15::bigint, 'etc_baselines has 15 columns');

-- ============================================================
-- FROZEN ENUM AND FINAL ETC REPRESENTATION
-- ============================================================

SELECT ok(
  to_regtype('public.etc_duration_basis') IS NULL,
  'withdrawn ETC duration type does not exist'
);

SELECT is((
  SELECT count(*)
  FROM pg_enum AS enum_value
  JOIN pg_type AS enum_type
    ON enum_type.oid = enum_value.enumtypid
  JOIN pg_namespace AS enum_namespace
    ON enum_namespace.oid = enum_type.typnamespace
  WHERE enum_namespace.nspname = 'public'
    AND enum_type.typname = 'etc_baseline_type'
    AND enum_value.enumlabel = 'service_per_piece'
), 0::bigint, 'service_per_piece enum value does not exist');

SELECT is((
  SELECT count(*)
  FROM pg_enum AS enum_value
  JOIN pg_type AS enum_type
    ON enum_type.oid = enum_value.enumtypid
  JOIN pg_namespace AS enum_namespace
    ON enum_namespace.oid = enum_type.typnamespace
  WHERE enum_namespace.nspname = 'public'
    AND enum_type.typname = 'analysis_status'
    AND enum_value.enumlabel = 'not_required'
), 0::bigint, 'not_required analysis status does not exist');

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'etc_baselines'
      AND column_name = 'baseline_code'
      AND data_type = 'text'
      AND is_nullable = 'NO'
  ),
  'baseline_code is required text'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'etc_baselines'
      AND column_name = 'calculation_basis'
      AND data_type = 'text'
      AND is_nullable = 'NO'
  ),
  'calculation_basis is required text'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'etc_baselines'
      AND column_name = 'duration_basis'
  ),
  'superseded ETC basis column does not exist'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'tarpaulin_sizes'
      AND column_name = 'area_sq_ft'
      AND is_generated = 'ALWAYS'
  ),
  'area_sq_ft is generated'
);

-- ============================================================
-- REQUIRED CONSTRAINTS, INDEXES, AND TRIGGERS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.tarpaulin_settings'::regclass
      AND conname =
        'tarpaulin_settings_minimum_side_order_check'
  ),
  'minimum-side normalization constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.tarpaulin_addon_options'::regclass
      AND conname =
        'tarpaulin_addon_options_contract_check'
  ),
  'add-on charging contract exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.tarpaulin_addon_options'::regclass
      AND conname =
        'tarpaulin_addon_options_default_contract_check'
  ),
  'add-on default contract exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.etc_baselines'::regclass
      AND conname =
        'etc_baselines_selector_presence_check'
  ),
  'ETC selector-presence constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.etc_baselines'::regclass
      AND conname = 'etc_baselines_selector_check'
  ),
  'ETC selector contract exists'
);

SELECT ok(
  to_regclass(
    'public.one_active_default_tarpaulin_material_idx'
  ) IS NOT NULL,
  'active default material index exists'
);

SELECT ok(
  to_regclass(
    'public.active_tarpaulin_size_material_rate_idx'
  ) IS NOT NULL,
  'active size-material rate index exists'
);

SELECT ok(
  to_regclass(
    'public.one_active_tarpaulin_addon_rate_idx'
  ) IS NOT NULL,
  'active add-on rate index exists'
);

SELECT ok(
  to_regclass(
    'public.etc_baselines_active_selector_uidx'
  ) IS NOT NULL,
  'active ETC selector index exists'
);

SELECT is((
  SELECT count(*)
  FROM pg_trigger
  WHERE tgname IN (
    'set_tarpaulin_settings_updated_at',
    'set_tarpaulin_sizes_updated_at',
    'set_tarpaulin_materials_updated_at',
    'set_tarpaulin_rates_updated_at',
    'set_tarpaulin_addon_options_updated_at',
    'set_tarpaulin_addon_rates_updated_at',
    'set_etc_baselines_updated_at'
  )
  AND NOT tgisinternal
), 7::bigint, 'all seven updated_at triggers exist');

-- ============================================================
-- SEED-COMPATIBLE FIXED SERVICE SETUP
-- ============================================================

INSERT INTO public.services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
)
VALUES
(
  'bw_print',
  'B&W Print',
  true,
  true,
  true,
  10,
  ARRAY['pdf', 'docx'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ],
  'standard',
  'queue_based'
),
(
  'colored_print',
  'Colored Print',
  true,
  true,
  true,
  10,
  ARRAY['pdf', 'docx'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ],
  'standard',
  'queue_based'
),
(
  'book_binding',
  'Book Binding',
  true,
  true,
  true,
  10,
  ARRAY['pdf', 'docx'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ],
  'standard',
  'queue_based'
),
(
  'photo_print',
  'Photo Print',
  true,
  true,
  false,
  10,
  ARRAY['jpg', 'jpeg', 'png'],
  ARRAY['image/jpeg', 'image/png'],
  'standard',
  'queue_based'
),
(
  'tarpaulin_printing',
  'Tarpaulin Printing',
  true,
  false,
  false,
  1,
  ARRAY['pdf', 'docx', 'png', 'jpg', 'jpeg'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'image/png',
    'image/jpeg'
  ],
  'tarpaulin',
  'production_window'
)
ON CONFLICT (code) DO NOTHING;

WITH expected_services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  queue_lane,
  estimate_mode
) AS (
  VALUES
    (
      'bw_print',
      'B&W Print',
      true,
      true,
      true,
      10,
      'standard',
      'queue_based'
    ),
    (
      'colored_print',
      'Colored Print',
      true,
      true,
      true,
      10,
      'standard',
      'queue_based'
    ),
    (
      'book_binding',
      'Book Binding',
      true,
      true,
      true,
      10,
      'standard',
      'queue_based'
    ),
    (
      'photo_print',
      'Photo Print',
      true,
      true,
      false,
      10,
      'standard',
      'queue_based'
    ),
    (
      'tarpaulin_printing',
      'Tarpaulin Printing',
      true,
      false,
      false,
      1,
      'tarpaulin',
      'production_window'
    )
)
SELECT is((
  SELECT count(*)
  FROM expected_services AS expected
  JOIN public.services AS actual
    ON actual.code = expected.code
  WHERE actual.display_name = expected.display_name
    AND actual.is_active = true
    AND actual.allows_registered_orders =
      expected.allows_registered_orders
    AND actual.allows_walk_in_orders =
      expected.allows_walk_in_orders
    AND actual.requires_afa = expected.requires_afa
    AND actual.maximum_files = expected.maximum_files
    AND actual.queue_lane::text =
      expected.queue_lane
    AND actual.estimate_mode::text =
      expected.estimate_mode
), 5::bigint, 'fixed services match the approved contract');

-- ============================================================
-- SEED-COMPATIBLE FIXED FINISHING OPTION
-- ============================================================

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis
)
VALUES (
  'lamination',
  'Lamination',
  'per_selected_piece'
)
ON CONFLICT (code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.finishing_options
  WHERE code = 'lamination'
    AND display_name = 'Lamination'
    AND charging_basis = 'per_selected_piece'
    AND is_active = true
), 1::bigint, 'lamination matches the approved contract');

-- ============================================================
-- TEST-SPECIFIC SUPPORTING RECORDS
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES (
  '00000000-0000-0000-0000-000000030001',
  'Tarpaulin Regression Branch 003',
  'Regression Test Address 003'
)
ON CONFLICT (id) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.branches
  WHERE id =
    '00000000-0000-0000-0000-000000030001'
    AND name = 'Tarpaulin Regression Branch 003'
    AND address = 'Regression Test Address 003'
), 1::bigint, 'test branch matches its contract');

INSERT INTO public.inventory_items (
  code,
  display_name,
  category,
  base_unit
)
VALUES (
  'test_tarpaulin_media_003',
  'Test Tarpaulin Media 003',
  'tarpaulin_media',
  'square_foot'
)
ON CONFLICT (code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.inventory_items
  WHERE code = 'test_tarpaulin_media_003'
    AND display_name = 'Test Tarpaulin Media 003'
    AND category = 'tarpaulin_media'
    AND base_unit = 'square_foot'
), 1::bigint, 'test inventory item matches its contract');

-- ============================================================
-- TARPAULIN SETTINGS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_settings (id)
    VALUES (2)
  $$,
  '23514',
  NULL::text,
  'non-singleton settings IDs are rejected'
);

INSERT INTO public.tarpaulin_settings (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.tarpaulin_settings
  WHERE id = 1
    AND measurement_unit = 'ft'
    AND minimum_short_side_ft > 0
    AND minimum_long_side_ft > 0
    AND minimum_short_side_ft <= minimum_long_side_ft
    AND maximum_short_side_ft >= minimum_short_side_ft
    AND maximum_long_side_ft >= minimum_long_side_ft
    AND maximum_short_side_ft <= maximum_long_side_ft
    AND minimum_billable_area_sq_ft > 0
    AND dimension_increment_ft > 0
    AND maximum_quantity > 0
    AND recommended_resolution_dpi > 0
), 1::bigint, 'settings row matches its structural contract');

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_settings
    SET maximum_quantity = 0
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'maximum quantity must be positive'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_settings
    SET
      minimum_short_side_ft = 3.00,
      minimum_long_side_ft = 2.00
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'minimum dimensions must remain normalized'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_settings
    SET
      minimum_short_side_ft = 7.00,
      maximum_short_side_ft = 6.00
    WHERE id = 1
  $$,
  '23514',
  NULL::text,
  'maximum short side cannot be below minimum short side'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_settings (id)
    VALUES (1)
  $$,
  '23505',
  NULL::text,
  'settings permit at most one row'
);

-- ============================================================
-- SEED-COMPATIBLE FIXED TARPAULIN SIZE
-- ============================================================

INSERT INTO public.tarpaulin_sizes (
  code,
  short_side_ft,
  long_side_ft,
  display_label
)
VALUES (
  '1x1_ft',
  1.00,
  1.00,
  '1 × 1 ft'
)
ON CONFLICT (code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.tarpaulin_sizes
  WHERE code = '1x1_ft'
    AND short_side_ft = 1.00
    AND long_side_ft = 1.00
    AND area_sq_ft = 1.00
    AND is_active = true
), 1::bigint, 'fixed 1x1 size matches its contract');

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_reversed_size_003',
      4.00,
      3.00,
      'Invalid Reversed Size'
    )
  $$,
  '23514',
  NULL::text,
  'reversed dimensions are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_sizes (
      code,
      short_side_ft,
      long_side_ft,
      display_label
    )
    VALUES (
      'test_duplicate_dimensions_003',
      1.00,
      1.00,
      'Duplicate Test Dimensions'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate normalized dimensions are rejected'
);

-- ============================================================
-- TARPAULIN MATERIALS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_materials (
      code,
      display_name,
      weight_oz
    )
    VALUES (
      'test_zero_weight_003',
      'Invalid Zero-Weight Material',
      0
    )
  $$,
  '23514',
  NULL::text,
  'material weight must be positive'
);

INSERT INTO public.tarpaulin_materials (
  code,
  display_name,
  weight_oz,
  inventory_item_id,
  is_default
)
VALUES (
  'test_10oz_material_003',
  'Test 10 oz Material 003',
  10.00,
  (
    SELECT id
    FROM public.inventory_items
    WHERE code = 'test_tarpaulin_media_003'
  ),
  false
);

INSERT INTO public.tarpaulin_materials (
  code,
  display_name,
  weight_oz,
  is_default
)
SELECT
  'test_default_material_003',
  'Test Default Material 003',
  11.00,
  true
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_materials
  WHERE is_default = true
    AND is_active = true
);

SELECT is((
  SELECT count(*)
  FROM public.tarpaulin_materials
  WHERE is_default = true
    AND is_active = true
), 1::bigint,
  'test setup has one active default material');

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_materials (
      code,
      display_name,
      weight_oz,
      is_default
    )
    VALUES (
      'test_second_default_003',
      'Second Active Default Material',
      13.00,
      true
    )
  $$,
  '23505',
  NULL::text,
  'at most one active material may be default'
);

-- ============================================================
-- FIXED TARPAULIN RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount,
      is_active
    )
    VALUES (
      (
        SELECT id
        FROM public.tarpaulin_sizes
        WHERE code = '1x1_ft'
      ),
      (
        SELECT id
        FROM public.tarpaulin_materials
        WHERE code = 'test_10oz_material_003'
      ),
      0,
      false
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin rates must be positive'
);

INSERT INTO public.tarpaulin_rates (
  tarpaulin_size_id,
  tarpaulin_material_id,
  amount
)
VALUES (
  (
    SELECT id
    FROM public.tarpaulin_sizes
    WHERE code = '1x1_ft'
  ),
  (
    SELECT id
    FROM public.tarpaulin_materials
    WHERE code = 'test_10oz_material_003'
  ),
  150.00
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_rates (
      tarpaulin_size_id,
      tarpaulin_material_id,
      amount
    )
    VALUES (
      (
        SELECT id
        FROM public.tarpaulin_sizes
        WHERE code = '1x1_ft'
      ),
      (
        SELECT id
        FROM public.tarpaulin_materials
        WHERE code = 'test_10oz_material_003'
      ),
      175.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active fixed rates are rejected'
);

-- ============================================================
-- FIXED TARPAULIN ADD-ON CONTRACT
-- ============================================================

INSERT INTO public.tarpaulin_addon_options (
  code,
  display_name,
  charging_basis,
  is_default
)
VALUES
(
  'four_corner_eyelets',
  'Four-Corner Eyelets',
  'included_in_base',
  true
),
(
  'perimeter_eyelets',
  'Perimeter Eyelets',
  'per_eyelet',
  false
),
(
  'hemming_all_sides',
  'Hemming on All Sides',
  'per_linear_foot',
  false
),
(
  'layout_design',
  'Layout and Design',
  'per_submission',
  false
)
ON CONFLICT (code) DO NOTHING;

WITH expected_addons (
  code,
  display_name,
  charging_basis,
  is_default
) AS (
  VALUES
  (
    'four_corner_eyelets',
    'Four-Corner Eyelets',
    'included_in_base',
    true
  ),
  (
    'perimeter_eyelets',
    'Perimeter Eyelets',
    'per_eyelet',
    false
  ),
  (
    'hemming_all_sides',
    'Hemming on All Sides',
    'per_linear_foot',
    false
  ),
  (
    'layout_design',
    'Layout and Design',
    'per_submission',
    false
  )
)
SELECT is((
  SELECT count(*)
  FROM expected_addons AS expected
  JOIN public.tarpaulin_addon_options AS actual
    ON actual.code = expected.code
  WHERE actual.display_name = expected.display_name
    AND actual.charging_basis::text =
      expected.charging_basis
    AND actual.is_default = expected.is_default
    AND actual.is_active = true
), 4::bigint,
  'fixed add-ons match charging and default contracts');

SELECT is((
  SELECT count(*)
  FROM public.tarpaulin_addon_options
  WHERE code = 'four_corner_eyelets'
    AND charging_basis = 'included_in_base'
    AND is_default = true
), 1::bigint,
  'four-corner eyelets are included and default');

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_addon_options
    SET is_default = false
    WHERE code = 'four_corner_eyelets'
  $$,
  '23514',
  NULL::text,
  'four-corner eyelets cannot lose default status'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_addon_options
    SET is_default = true
    WHERE code = 'perimeter_eyelets'
  $$,
  '23514',
  NULL::text,
  'non-four-corner add-ons cannot become default'
);

SELECT throws_ok(
  $$
    UPDATE public.tarpaulin_addon_options
    SET charging_basis = 'per_submission'
    WHERE code = 'hemming_all_sides'
  $$,
  '23514',
  NULL::text,
  'incorrect add-on charging bases are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_addon_options (
      code,
      display_name,
      charging_basis,
      is_default
    )
    VALUES (
      'test_unknown_addon_003',
      'Unknown Add-on',
      'per_submission',
      false
    )
  $$,
  '23514',
  NULL::text,
  'unknown add-on codes are rejected'
);

-- ============================================================
-- TARPAULIN ADD-ON RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_addon_rates (
      addon_code,
      amount,
      is_active
    )
    VALUES (
      'perimeter_eyelets',
      -1.00,
      false
    )
  $$,
  '23514',
  NULL::text,
  'negative add-on amounts are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_addon_rates (
      addon_code,
      minimum_extra_seconds,
      maximum_extra_seconds,
      is_active
    )
    VALUES (
      'layout_design',
      172800,
      86400,
      false
    )
  $$,
  '23514',
  NULL::text,
  'reversed add-on durations are rejected'
);

INSERT INTO public.tarpaulin_addon_rates (
  addon_code,
  amount,
  minimum_extra_seconds,
  maximum_extra_seconds
)
SELECT
  'perimeter_eyelets',
  5.00,
  0,
  0
WHERE NOT EXISTS (
  SELECT 1
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'perimeter_eyelets'
    AND is_active = true
);

SELECT is((
  SELECT count(*)
  FROM public.tarpaulin_addon_rates
  WHERE addon_code = 'perimeter_eyelets'
    AND is_active = true
), 1::bigint,
  'one active perimeter-eyelet rate is available');

SELECT throws_ok(
  $$
    INSERT INTO public.tarpaulin_addon_rates (
      addon_code,
      amount
    )
    VALUES (
      'perimeter_eyelets',
      6.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active add-on rates are rejected'
);

-- ============================================================
-- NULLABLE ETC SELECTOR BYPASS TESTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      calculation_basis
    )
    VALUES (
      'test_missing_document_service_003',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'per_page'
    )
  $$,
  '23514',
  NULL::text,
  'document ETC requires a nonnull service selector'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      calculation_basis
    )
    VALUES (
      'test_missing_setup_service_003',
      '00000000-0000-0000-0000-000000030001',
      'service_setup',
      'per_order'
    )
  $$,
  '23514',
  NULL::text,
  'service setup requires a nonnull service selector'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      calculation_basis
    )
    VALUES (
      'test_missing_finishing_selector_003',
      '00000000-0000-0000-0000-000000030001',
      'finishing',
      'per_selected_piece'
    )
  $$,
  '23514',
  NULL::text,
  'finishing ETC requires a nonnull finishing selector'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      queue_lane,
      calculation_mode,
      calculation_basis
    )
    VALUES (
      'test_missing_production_service_003',
      '00000000-0000-0000-0000-000000030001',
      'production_window',
      'tarpaulin',
      'production_window',
      'production_window'
    )
  $$,
  '23514',
  NULL::text,
  'production windows require a nonnull service selector'
);

-- ============================================================
-- STRENGTHENED ETC SERVICE CONTRACT
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis
    )
    VALUES (
      'test_invalid_bw_per_piece_003',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'bw_print',
      'per_piece'
    )
  $$,
  '23514',
  NULL::text,
  'B&W Print cannot use per-piece ETC'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis
    )
    VALUES (
      'test_invalid_photo_per_page_003',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'photo_print',
      'per_page'
    )
  $$,
  '23514',
  NULL::text,
  'Photo Print cannot use per-page ETC'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis
    )
    VALUES (
      'test_invalid_tarpaulin_setup_003',
      '00000000-0000-0000-0000-000000030001',
      'service_setup',
      'tarpaulin_printing',
      'per_order'
    )
  $$,
  '23514',
  NULL::text,
  'Tarpaulin cannot use Standard queue-based setup'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      queue_lane,
      calculation_mode,
      calculation_basis
    )
    VALUES (
      'test_invalid_non_tarpaulin_window_003',
      '00000000-0000-0000-0000-000000030001',
      'production_window',
      'bw_print',
      'tarpaulin',
      'production_window',
      'production_window'
    )
  $$,
  '23514',
  NULL::text,
  'non-Tarpaulin services cannot use production windows'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis
    )
    VALUES (
      'test_invalid_basis_003',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'bw_print',
      'hourly'
    )
  $$,
  '23514',
  NULL::text,
  'unapproved calculation bases are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis
    )
    VALUES (
      '   ',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'bw_print',
      'per_page'
    )
  $$,
  '23514',
  NULL::text,
  'blank baseline codes are rejected'
);

-- ============================================================
-- VALID ETC SELECTORS
-- ============================================================

INSERT INTO public.etc_baselines (
  baseline_code,
  branch_id,
  baseline_type,
  service_code,
  calculation_basis,
  minimum_duration_seconds,
  maximum_duration_seconds
)
VALUES
(
  'test_shared_description_003',
  '00000000-0000-0000-0000-000000030001',
  'service_per_page',
  'bw_print',
  'per_page',
  30,
  60
),
(
  'test_shared_description_003',
  '00000000-0000-0000-0000-000000030001',
  'service_per_page',
  'photo_print',
  'per_piece',
  30,
  60
),
(
  'test_bw_setup_003',
  '00000000-0000-0000-0000-000000030001',
  'service_setup',
  'bw_print',
  'per_order',
  30,
  60
);

INSERT INTO public.etc_baselines (
  baseline_code,
  branch_id,
  baseline_type,
  finishing_code,
  calculation_basis,
  minimum_duration_seconds,
  maximum_duration_seconds
)
VALUES (
  'test_lamination_piece_003',
  '00000000-0000-0000-0000-000000030001',
  'finishing',
  'lamination',
  'per_selected_piece',
  30,
  60
);

INSERT INTO public.etc_baselines (
  baseline_code,
  branch_id,
  baseline_type,
  service_code,
  queue_lane,
  calculation_mode,
  calculation_basis,
  minimum_duration_seconds,
  maximum_duration_seconds
)
VALUES (
  'test_tarpaulin_window_003',
  '00000000-0000-0000-0000-000000030001',
  'production_window',
  'tarpaulin_printing',
  'tarpaulin',
  'production_window',
  'production_window',
  172800,
  432000
);

SELECT is((
  SELECT count(*)
  FROM public.etc_baselines
  WHERE baseline_code = 'test_shared_description_003'
), 2::bigint,
  'baseline_code may repeat when selectors differ');

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis,
      minimum_duration_seconds,
      maximum_duration_seconds
    )
    VALUES (
      'test_duplicate_selector_003',
      '00000000-0000-0000-0000-000000030001',
      'service_per_page',
      'bw_print',
      'per_page',
      40,
      70
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active ETC selectors are rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.etc_baselines (
      baseline_code,
      branch_id,
      baseline_type,
      service_code,
      calculation_basis,
      minimum_duration_seconds,
      maximum_duration_seconds
    )
    VALUES (
      'test_invalid_duration_003',
      '00000000-0000-0000-0000-000000030001',
      'service_setup',
      'photo_print',
      'per_order',
      120,
      60
    )
  $$,
  '23514',
  NULL::text,
  'reversed ETC durations are rejected'
);

-- ============================================================
-- REFERENTIAL INTEGRITY AND TIMESTAMP BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.tarpaulin_sizes
    WHERE code = '1x1_ft'
  $$,
  '23503',
  NULL::text,
  'referenced Tarpaulin sizes cannot be deleted'
);

UPDATE public.tarpaulin_settings
SET
  recommended_resolution_dpi =
    recommended_resolution_dpi + 1,
  updated_at = '2000-01-01 00:00:00+00'
WHERE id = 1;

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.tarpaulin_settings
    WHERE id = 1
  ),
  'settings updated_at is database-controlled'
);

SELECT * FROM finish();

ROLLBACK;