BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- TABLE AND FUNCTION EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.services') IS NOT NULL,
  'services table exists'
);

SELECT ok(
  to_regclass('public.coverage_tiers') IS NOT NULL,
  'coverage_tiers table exists'
);

SELECT ok(
  to_regclass('public.photo_print_options') IS NOT NULL,
  'photo_print_options table exists'
);

SELECT ok(
  to_regclass('public.finishing_options') IS NOT NULL,
  'finishing_options table exists'
);

SELECT ok(
  to_regclass('public.inventory_items') IS NOT NULL,
  'inventory_items table exists'
);

SELECT ok(
  to_regclass('public.document_print_rates') IS NOT NULL,
  'document_print_rates table exists'
);

SELECT ok(
  to_regclass('public.book_binding_rates') IS NOT NULL,
  'book_binding_rates table exists'
);

SELECT ok(
  to_regclass('public.photo_print_rates') IS NOT NULL,
  'photo_print_rates table exists'
);

SELECT ok(
  to_regclass('public.finishing_rates') IS NOT NULL,
  'finishing_rates table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'existing set_updated_at function is available'
);

-- ============================================================
-- APPROVED COLUMN COUNTS
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'services'
), 17::bigint, 'services has 17 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'coverage_tiers'
), 12::bigint, 'coverage_tiers has 12 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'photo_print_options'
), 14::bigint, 'photo_print_options has 14 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'finishing_options'
), 7::bigint, 'finishing_options has 7 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'inventory_items'
), 12::bigint, 'inventory_items has 12 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'document_print_rates'
), 9::bigint, 'document_print_rates has 9 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'book_binding_rates'
), 14::bigint, 'book_binding_rates has 14 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'photo_print_rates'
), 8::bigint, 'photo_print_rates has 8 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'finishing_rates'
), 7::bigint, 'finishing_rates has 7 columns');

-- ============================================================
-- FROZEN ENUM FOUNDATION
-- ============================================================

SELECT ok(
  to_regtype('public.etc_duration_basis') IS NULL,
  'withdrawn ETC duration type does not exist'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_type AS type_record
    JOIN pg_enum AS enum_record
      ON enum_record.enumtypid = type_record.oid
    JOIN pg_namespace AS type_namespace
      ON type_namespace.oid = type_record.typnamespace
    WHERE type_namespace.nspname = 'public'
      AND type_record.typname = 'etc_baseline_type'
      AND enum_record.enumlabel = 'service_per_piece'
  ),
  'service_per_piece was not added to ETC baseline type'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_type AS type_record
    JOIN pg_enum AS enum_record
      ON enum_record.enumtypid = type_record.oid
    JOIN pg_namespace AS type_namespace
      ON type_namespace.oid = type_record.typnamespace
    WHERE type_namespace.nspname = 'public'
      AND type_record.typname = 'analysis_status'
      AND enum_record.enumlabel = 'not_required'
  ),
  'not_required was not added to analysis status'
);

-- ============================================================
-- REQUIRED INDEXES
-- ============================================================

SELECT ok(
  to_regclass(
    'public.services_display_name_lower_uidx'
  ) IS NOT NULL,
  'services display-name index exists'
);

SELECT ok(
  to_regclass(
    'public.services_active_orderable_idx'
  ) IS NOT NULL,
  'services active-orderable index exists'
);

SELECT ok(
  to_regclass(
    'public.coverage_tiers_service_code_uidx'
  ) IS NOT NULL,
  'coverage tier unique index exists'
);

SELECT ok(
  to_regclass(
    'public.coverage_tiers_service_active_idx'
  ) IS NOT NULL,
  'coverage tier lookup index exists'
);

SELECT ok(
  to_regclass(
    'public.photo_print_options_code_uidx'
  ) IS NOT NULL,
  'photo option code index exists'
);

SELECT ok(
  to_regclass(
    'public.photo_print_options_category_active_idx'
  ) IS NOT NULL,
  'photo option category index exists'
);

SELECT ok(
  to_regclass(
    'public.inventory_items_display_name_lower_uidx'
  ) IS NOT NULL,
  'inventory display-name index exists'
);

SELECT ok(
  to_regclass(
    'public.inventory_items_category_active_idx'
  ) IS NOT NULL,
  'inventory category index exists'
);

SELECT ok(
  to_regclass(
    'public.bw_document_rate_active_uidx'
  ) IS NOT NULL,
  'B&W active-rate index exists'
);

SELECT ok(
  to_regclass(
    'public.sized_document_rate_active_uidx'
  ) IS NOT NULL,
  'sized document active-rate index exists'
);

SELECT ok(
  to_regclass(
    'public.document_print_rates_lookup_idx'
  ) IS NOT NULL,
  'document-rate lookup index exists'
);

SELECT ok(
  to_regclass(
    'public.one_active_binding_rate_per_size_idx'
  ) IS NOT NULL,
  'binding active-rate index exists'
);

SELECT ok(
  to_regclass(
    'public.photo_rate_no_material_active_uidx'
  ) IS NOT NULL,
  'photo no-material active-rate index exists'
);

SELECT ok(
  to_regclass(
    'public.photo_rate_material_active_uidx'
  ) IS NOT NULL,
  'photo material active-rate index exists'
);

SELECT ok(
  to_regclass(
    'public.one_active_finishing_rate_idx'
  ) IS NOT NULL,
  'finishing active-rate index exists'
);

-- ============================================================
-- UPDATED_AT TRIGGERS
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM pg_trigger
  WHERE tgname IN (
    'set_services_updated_at',
    'set_coverage_tiers_updated_at',
    'set_photo_print_options_updated_at',
    'set_finishing_options_updated_at',
    'set_inventory_items_updated_at',
    'set_document_print_rates_updated_at',
    'set_book_binding_rates_updated_at',
    'set_photo_print_rates_updated_at',
    'set_finishing_rates_updated_at'
  )
  AND NOT tgisinternal
), 9::bigint, 'all nine updated_at triggers exist');

-- ============================================================
-- SEED-COMPATIBLE FIXED SERVICE CATALOG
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
  allowed_extensions,
  allowed_mime_types,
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
    ARRAY['pdf', 'docx']::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ]::text[],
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
    ARRAY['pdf', 'docx']::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ]::text[],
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
    ARRAY['pdf', 'docx']::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ]::text[],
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
    ARRAY['jpg', 'jpeg', 'png']::text[],
    ARRAY['image/jpeg', 'image/png']::text[],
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
    ARRAY[
      'pdf',
      'docx',
      'png',
      'jpg',
      'jpeg'
    ]::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'image/png',
      'image/jpeg'
    ]::text[],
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
    AND actual.allowed_extensions @>
      expected.allowed_extensions
    AND actual.allowed_extensions <@
      expected.allowed_extensions
    AND actual.allowed_mime_types @>
      expected.allowed_mime_types
    AND actual.allowed_mime_types <@
      expected.allowed_mime_types
    AND actual.queue_lane::text =
      expected.queue_lane
    AND actual.estimate_mode::text =
      expected.estimate_mode
), 5::bigint, 'fixed services match the approved contract');

-- ============================================================
-- NEGATIVE SERVICE TESTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.services (
      code,
      display_name,
      allowed_extensions,
      allowed_mime_types
    )
    VALUES (
      'scanned_document',
      'Scanned Document',
      ARRAY['pdf'],
      ARRAY['application/pdf']
    )
  $$,
  '23514',
  NULL::text,
  'Scanned Document service is rejected'
);

SELECT throws_ok(
  $$
    INSERT INTO public.services (
      code,
      display_name,
      allowed_extensions,
      allowed_mime_types
    )
    VALUES (
      'photo_studio',
      'Photo Studio',
      ARRAY['jpg'],
      ARRAY['image/jpeg']
    )
  $$,
  '23514',
  NULL::text,
  'Photo Studio cannot be inserted as a service'
);

SELECT throws_ok(
  $$
    UPDATE public.services
    SET display_name = '   '
    WHERE code = 'bw_print'
  $$,
  '23514',
  NULL::text,
  'blank service display names are rejected'
);

SELECT throws_ok(
  $$
    UPDATE public.services
    SET allowed_extensions = ARRAY[]::text[]
    WHERE code = 'bw_print'
  $$,
  '23514',
  NULL::text,
  'empty extension lists are rejected'
);

-- ============================================================
-- SEED-COMPATIBLE COVERAGE TIERS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.coverage_tiers (
      service_code,
      tier_code,
      display_name,
      trigger_type
    )
    VALUES (
      'photo_print',
      'test_invalid_photo_tier_002',
      'Invalid Photo Tier',
      'minimum_text'
    )
  $$,
  '23514',
  NULL::text,
  'coverage tiers are limited to document-print services'
);

SELECT throws_ok(
  $$
    INSERT INTO public.coverage_tiers (
      service_code,
      tier_code,
      display_name,
      trigger_type,
      minimum_coverage_pct
    )
    VALUES (
      'colored_print',
      'test_invalid_range_002',
      'Invalid Range',
      'percentage_range',
      0
    )
  $$,
  '23514',
  NULL::text,
  'percentage ranges require both boundaries'
);

-- This legacy fixture validates seed-compatible tiers. Isolate its historical
-- Colored range from the persistent production ranges; ROLLBACK restores them.
UPDATE public.coverage_tiers
SET is_active = false
WHERE service_code = 'colored_print'
  AND trigger_type = 'percentage_range'
  AND is_active;

INSERT INTO public.coverage_tiers (
  service_code,
  tier_code,
  display_name,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct
)
VALUES
(
  'bw_print',
  'minimum_text',
  'Minimum Text',
  'minimum_text',
  NULL,
  NULL
),
(
  'colored_print',
  'minimum',
  'Minimum',
  'percentage_range',
  0,
  50
)
ON CONFLICT (service_code, tier_code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.coverage_tiers
  WHERE
    (
      service_code = 'bw_print'
      AND tier_code = 'minimum_text'
      AND trigger_type = 'minimum_text'
      AND minimum_coverage_pct IS NULL
      AND maximum_coverage_pct IS NULL
      AND is_active = true
    )
    OR
    (
      service_code = 'colored_print'
      AND tier_code = 'minimum'
      AND trigger_type = 'percentage_range'
      AND minimum_coverage_pct IS NOT NULL
      AND maximum_coverage_pct IS NOT NULL
      AND minimum_coverage_pct <= maximum_coverage_pct
      AND is_active = true
    )
), 2::bigint,
  'fixed coverage tiers match their approved contracts');

-- ============================================================
-- TEST-SPECIFIC PHOTO OPTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_options (
      code,
      category,
      display_name
    )
    VALUES (
      'test_invalid_package_002',
      'package',
      'Invalid Test Package 002'
    )
  $$,
  '23514',
  NULL::text,
  'packages require quantity and default material'
);

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_options (
      code,
      category,
      display_name,
      is_orderable
    )
    VALUES (
      'test_invalid_studio_002',
      'studio_display_only',
      'Invalid Test Studio 002',
      true
    )
  $$,
  '23514',
  NULL::text,
  'Photo Studio options cannot be orderable'
);

INSERT INTO public.photo_print_options (
  code,
  category,
  display_name,
  included_quantity,
  default_material,
  configuration
)
VALUES (
  'test_package_2x2_4pcs_002',
  'package',
  'Test 2x2 - 4 pieces 002',
  4,
  'glossy',
  '{"components":[{"size_code":"2x2","quantity":4}]}'::jsonb
);

INSERT INTO public.photo_print_options (
  code,
  category,
  display_name
)
VALUES (
  'test_loose_4r_002',
  'loose_print',
  'Test 4R 002'
);

INSERT INTO public.photo_print_options (
  code,
  category,
  display_name,
  is_orderable
)
VALUES (
  'test_studio_2x2_002',
  'studio_display_only',
  'Test Studio 2x2 002',
  false
);

-- ============================================================
-- SEED-COMPATIBLE FINISHING OPTIONS
-- ============================================================

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis
)
VALUES
  ('staple', 'Staple', 'per_copy'),
  ('folder', 'Folder', 'manual_quantity'),
  ('lamination', 'Lamination', 'per_selected_piece')
ON CONFLICT (code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.finishing_options
  WHERE
    (
      code = 'staple'
      AND display_name = 'Staple'
      AND charging_basis = 'per_copy'
      AND is_active = true
    )
    OR
    (
      code = 'folder'
      AND display_name = 'Folder'
      AND charging_basis = 'manual_quantity'
      AND is_active = true
    )
    OR
    (
      code = 'lamination'
      AND display_name = 'Lamination'
      AND charging_basis = 'per_selected_piece'
      AND is_active = true
    )
), 3::bigint, 'fixed finishing rows match the approved contract');

SELECT throws_ok(
  $$
    UPDATE public.finishing_options
    SET charging_basis = 'manual_quantity'
    WHERE code = 'staple'
  $$,
  '23514',
  NULL::text,
  'incorrect finishing charging basis is rejected'
);

-- ============================================================
-- TEST-SPECIFIC INVENTORY ITEM
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_items (
      code,
      display_name,
      category,
      base_unit,
      units_per_reporting_unit
    )
    VALUES (
      'test_invalid_inventory_item_002',
      'Invalid Test Inventory Item 002',
      'paper',
      'sheet',
      0
    )
  $$,
  '23514',
  NULL::text,
  'inventory conversion must be positive'
);

INSERT INTO public.inventory_items (
  code,
  display_name,
  category,
  base_unit,
  reporting_unit,
  units_per_reporting_unit
)
VALUES (
  'test_short_bond_paper_002',
  'Test Short Bond Paper 002',
  'paper',
  'sheet',
  'ream',
  500
);

SELECT throws_ok(
  $$
    INSERT INTO public.inventory_items (
      code,
      display_name,
      category,
      base_unit
    )
    VALUES (
      'test_short_bond_paper_duplicate_002',
      'test short bond paper 002',
      'paper',
      'sheet'
    )
  $$,
  '23505',
  NULL::text,
  'inventory display names are case-insensitively unique'
);

-- ============================================================
-- DOCUMENT PRINT RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.document_print_rates (
      service_code,
      coverage_tier_id,
      amount
    )
    VALUES (
      'bw_print',
      (
        SELECT id
        FROM public.coverage_tiers
        WHERE service_code = 'bw_print'
          AND tier_code = 'minimum_text'
      ),
      0
    )
  $$,
  '23514',
  NULL::text,
  'document rates must be positive'
);

SELECT throws_ok(
  $$
    INSERT INTO public.document_print_rates (
      service_code,
      paper_size,
      coverage_tier_id,
      amount
    )
    VALUES (
      'bw_print',
      'short',
      (
        SELECT id
        FROM public.coverage_tiers
        WHERE service_code = 'bw_print'
          AND tier_code = 'minimum_text'
      ),
      1.50
    )
  $$,
  '23514',
  NULL::text,
  'B&W rates cannot use paper size'
);

INSERT INTO public.document_print_rates (
  service_code,
  coverage_tier_id,
  amount
)
VALUES (
  'bw_print',
  (
    SELECT id
    FROM public.coverage_tiers
    WHERE service_code = 'bw_print'
      AND tier_code = 'minimum_text'
  ),
  1.50
);

INSERT INTO public.document_print_rates (
  service_code,
  paper_size,
  coverage_tier_id,
  amount
)
VALUES (
  'colored_print',
  'short',
  (
    SELECT id
    FROM public.coverage_tiers
    WHERE service_code = 'colored_print'
      AND tier_code = 'minimum'
  ),
  4.00
);

SELECT throws_ok(
  $$
    INSERT INTO public.document_print_rates (
      service_code,
      coverage_tier_id,
      amount
    )
    VALUES (
      'bw_print',
      (
        SELECT id
        FROM public.coverage_tiers
        WHERE service_code = 'bw_print'
          AND tier_code = 'minimum_text'
      ),
      2.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active B&W rates are rejected'
);

-- ============================================================
-- BOOK BINDING RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.book_binding_rates (
      paper_size,
      base_amount,
      base_page_limit,
      is_active
    )
    VALUES (
      'short',
      350.00,
      0,
      false
    )
  $$,
  '23514',
  NULL::text,
  'binding page limit must be positive'
);

INSERT INTO public.book_binding_rates (
  paper_size,
  base_amount
)
SELECT
  'short',
  350.00
WHERE NOT EXISTS (
  SELECT 1
  FROM public.book_binding_rates
  WHERE paper_size = 'short'
    AND is_active = true
);

SELECT is((
  SELECT count(*)
  FROM public.book_binding_rates
  WHERE paper_size = 'short'
    AND is_active = true
), 1::bigint, 'one active short binding rate is available');

SELECT throws_ok(
  $$
    INSERT INTO public.book_binding_rates (
      paper_size,
      base_amount
    )
    VALUES (
      'short',
      360.00
    )
  $$,
  '23505',
  NULL::text,
  'only one active binding rate exists per paper size'
);

-- ============================================================
-- PHOTO PRINT RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      photo_option_id,
      amount
    )
    VALUES (
      (
        SELECT id
        FROM public.photo_print_options
        WHERE code = 'test_package_2x2_4pcs_002'
      ),
      -1
    )
  $$,
  '23514',
  NULL::text,
  'photo rates cannot be negative'
);

INSERT INTO public.photo_print_rates (
  photo_option_id,
  amount
)
VALUES (
  (
    SELECT id
    FROM public.photo_print_options
    WHERE code = 'test_package_2x2_4pcs_002'
  ),
  50.00
);

INSERT INTO public.photo_print_rates (
  photo_option_id,
  material,
  amount
)
VALUES (
  (
    SELECT id
    FROM public.photo_print_options
    WHERE code = 'test_loose_4r_002'
  ),
  'glossy',
  10.00
);

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      photo_option_id,
      material,
      amount
    )
    VALUES (
      (
        SELECT id
        FROM public.photo_print_options
        WHERE code = 'test_loose_4r_002'
      ),
      'glossy',
      12.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active material photo rates are rejected'
);

-- ============================================================
-- FINISHING RATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.finishing_rates (
      finishing_code,
      amount,
      is_active
    )
    VALUES (
      'staple',
      -1,
      false
    )
  $$,
  '23514',
  NULL::text,
  'finishing rates cannot be negative'
);

INSERT INTO public.finishing_rates (
  finishing_code,
  amount
)
SELECT
  'staple',
  0.00
WHERE NOT EXISTS (
  SELECT 1
  FROM public.finishing_rates
  WHERE finishing_code = 'staple'
    AND is_active = true
);

SELECT is((
  SELECT count(*)
  FROM public.finishing_rates
  WHERE finishing_code = 'staple'
    AND is_active = true
), 1::bigint, 'one active staple rate is available');

SELECT throws_ok(
  $$
    INSERT INTO public.finishing_rates (
      finishing_code,
      amount
    )
    VALUES (
      'staple',
      1.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active finishing rates are rejected'
);

-- ============================================================
-- FOREIGN KEY AND TIMESTAMP BEHAVIOR
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.services
    WHERE code = 'bw_print'
  $$,
  '23503',
  NULL::text,
  'referenced services cannot be deleted'
);

UPDATE public.services
SET
  display_name = 'B&W Print Updated by Test 002',
  updated_at = '2000-01-01 00:00:00+00'
WHERE code = 'bw_print';

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.services
    WHERE code = 'bw_print'
  ),
  'updated_at trigger overrides a supplied timestamp'
);

SELECT * FROM finish();

ROLLBACK;
