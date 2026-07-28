BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ------------------------------------------------------------
-- TABLE AND FUNCTION EXISTENCE
-- ------------------------------------------------------------

SELECT ok(to_regclass('public.services') IS NOT NULL,
  'services table exists');

SELECT ok(to_regclass('public.coverage_tiers') IS NOT NULL,
  'coverage_tiers table exists');

SELECT ok(to_regclass('public.photo_print_options') IS NOT NULL,
  'photo_print_options table exists');

SELECT ok(to_regclass('public.finishing_options') IS NOT NULL,
  'finishing_options table exists');

SELECT ok(to_regclass('public.inventory_items') IS NOT NULL,
  'inventory_items table exists');

SELECT ok(to_regclass('public.document_print_rates') IS NOT NULL,
  'document_print_rates table exists');

SELECT ok(to_regclass('public.book_binding_rates') IS NOT NULL,
  'book_binding_rates table exists');

SELECT ok(to_regclass('public.photo_print_rates') IS NOT NULL,
  'photo_print_rates table exists');

SELECT ok(to_regclass('public.finishing_rates') IS NOT NULL,
  'finishing_rates table exists');

SELECT ok(to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'existing set_updated_at function is available');

-- ------------------------------------------------------------
-- APPROVED COLUMN COUNTS
-- ------------------------------------------------------------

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

-- ------------------------------------------------------------
-- FROZEN ENUM FOUNDATION REMAINS UNCHANGED
-- ------------------------------------------------------------

SELECT ok(
  to_regtype('public.etc_duration_basis') IS NULL,
  'withdrawn etc_duration_basis type does not exist'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_type AS t
    JOIN pg_enum AS e ON e.enumtypid = t.oid
    WHERE t.typname = 'etc_baseline_type'
      AND e.enumlabel = 'service_per_piece'
  ),
  'service_per_piece was not added to etc_baseline_type'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_type AS t
    JOIN pg_enum AS e ON e.enumtypid = t.oid
    WHERE t.typname = 'analysis_status'
      AND e.enumlabel = 'not_required'
  ),
  'not_required was not added to analysis_status'
);

-- ------------------------------------------------------------
-- RLS AND SEED STATUS
-- ------------------------------------------------------------

SELECT is((
  SELECT count(*)
  FROM pg_class
  WHERE oid IN (
    'public.services'::regclass,
    'public.coverage_tiers'::regclass,
    'public.photo_print_options'::regclass,
    'public.finishing_options'::regclass,
    'public.inventory_items'::regclass,
    'public.document_print_rates'::regclass,
    'public.book_binding_rates'::regclass,
    'public.photo_print_rates'::regclass,
    'public.finishing_rates'::regclass
  )
  AND relrowsecurity
), 0::bigint, 'RLS remains deferred');

SELECT is(
    (SELECT count(*) FROM public.services)
  + (SELECT count(*) FROM public.coverage_tiers)
  + (SELECT count(*) FROM public.photo_print_options)
  + (SELECT count(*) FROM public.finishing_options)
  + (SELECT count(*) FROM public.inventory_items)
  + (SELECT count(*) FROM public.document_print_rates)
  + (SELECT count(*) FROM public.book_binding_rates)
  + (SELECT count(*) FROM public.photo_print_rates)
  + (SELECT count(*) FROM public.finishing_rates),
  0::bigint,
  'migration inserts no seed data'
);

-- ------------------------------------------------------------
-- REQUIRED INDEXES
-- ------------------------------------------------------------

SELECT ok(to_regclass(
  'public.services_display_name_lower_uidx') IS NOT NULL,
  'services display-name index exists');

SELECT ok(to_regclass(
  'public.services_active_orderable_idx') IS NOT NULL,
  'services active-orderable index exists');

SELECT ok(to_regclass(
  'public.coverage_tiers_service_code_uidx') IS NOT NULL,
  'coverage tier unique index exists');

SELECT ok(to_regclass(
  'public.coverage_tiers_service_active_idx') IS NOT NULL,
  'coverage tier lookup index exists');

SELECT ok(to_regclass(
  'public.photo_print_options_code_uidx') IS NOT NULL,
  'photo option code index exists');

SELECT ok(to_regclass(
  'public.photo_print_options_category_active_idx') IS NOT NULL,
  'photo option category index exists');

SELECT ok(to_regclass(
  'public.inventory_items_display_name_lower_uidx') IS NOT NULL,
  'inventory display-name index exists');

SELECT ok(to_regclass(
  'public.inventory_items_category_active_idx') IS NOT NULL,
  'inventory category index exists');

SELECT ok(to_regclass(
  'public.bw_document_rate_active_uidx') IS NOT NULL,
  'B&W active-rate index exists');

SELECT ok(to_regclass(
  'public.sized_document_rate_active_uidx') IS NOT NULL,
  'sized document active-rate index exists');

SELECT ok(to_regclass(
  'public.document_print_rates_lookup_idx') IS NOT NULL,
  'document-rate lookup index exists');

SELECT ok(to_regclass(
  'public.one_active_binding_rate_per_size_idx') IS NOT NULL,
  'binding active-rate index exists');

SELECT ok(to_regclass(
  'public.photo_rate_no_material_active_uidx') IS NOT NULL,
  'photo no-material active-rate index exists');

SELECT ok(to_regclass(
  'public.photo_rate_material_active_uidx') IS NOT NULL,
  'photo material active-rate index exists');

SELECT ok(to_regclass(
  'public.one_active_finishing_rate_idx') IS NOT NULL,
  'finishing active-rate index exists');

-- ------------------------------------------------------------
-- UPDATED_AT TRIGGERS
-- ------------------------------------------------------------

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

-- ------------------------------------------------------------
-- NEGATIVE CATALOG TESTS
-- ------------------------------------------------------------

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
      'bw_print',
      '   ',
      ARRAY['pdf'],
      ARRAY['application/pdf']
    )
  $$,
  '23514',
  NULL::text,
  'blank service display names are rejected'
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
      'bw_print',
      'B&W Print',
      ARRAY[]::text[],
      ARRAY['application/pdf']
    )
  $$,
  '23514',
  NULL::text,
  'empty extension lists are rejected'
);

-- ------------------------------------------------------------
-- TEMPORARY SERVICE CATALOG
-- ------------------------------------------------------------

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

-- ------------------------------------------------------------
-- COVERAGE TIER TESTS
-- ------------------------------------------------------------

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
      'invalid',
      'Invalid',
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
      'invalid_range',
      'Invalid Range',
      'percentage_range',
      0
    )
  $$,
  '23514',
  NULL::text,
  'percentage ranges require both boundaries'
);

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type
)
VALUES (
  '00000000-0000-0000-0000-000000001001',
  'bw_print',
  'minimum_text',
  'Minimum Text',
  'minimum_text'
);

INSERT INTO public.coverage_tiers (
  id,
  service_code,
  tier_code,
  display_name,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct
)
VALUES (
  '00000000-0000-0000-0000-000000001002',
  'colored_print',
  'minimum',
  'Minimum',
  'percentage_range',
  0,
  50
);

-- ------------------------------------------------------------
-- PHOTO OPTION TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_options (
      code,
      category,
      display_name
    )
    VALUES (
      'invalid_package',
      'package',
      'Invalid Package'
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
      'invalid_studio',
      'studio_display_only',
      'Invalid Studio',
      true
    )
  $$,
  '23514',
  NULL::text,
  'Photo Studio options cannot be orderable'
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  included_quantity,
  default_material,
  configuration
)
VALUES (
  '00000000-0000-0000-0000-000000002001',
  'package_2x2_4pcs',
  'package',
  '2x2 - 4 pieces',
  4,
  'glossy',
  '{"components":[{"size_code":"2x2","quantity":4}]}'::jsonb
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name
)
VALUES (
  '00000000-0000-0000-0000-000000002002',
  'loose_4r',
  'loose_print',
  '4R'
);

INSERT INTO public.photo_print_options (
  id,
  code,
  category,
  display_name,
  is_orderable
)
VALUES (
  '00000000-0000-0000-0000-000000002003',
  'studio_2x2',
  'studio_display_only',
  'Studio 2x2',
  false
);

-- ------------------------------------------------------------
-- FINISHING OPTION TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.finishing_options (
      code,
      display_name,
      charging_basis
    )
    VALUES (
      'staple',
      'Staple',
      'manual_quantity'
    )
  $$,
  '23514',
  NULL::text,
  'incorrect finishing charging basis is rejected'
);

INSERT INTO public.finishing_options (
  code,
  display_name,
  charging_basis
)
VALUES
  ('staple', 'Staple', 'per_copy'),
  ('folder', 'Folder', 'manual_quantity'),
  ('lamination', 'Lamination', 'per_selected_piece');

-- ------------------------------------------------------------
-- INVENTORY ITEM TESTS
-- ------------------------------------------------------------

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
      'invalid_item',
      'Invalid Item',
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
  'short_bond_paper',
  'Short Bond Paper',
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
      'short_bond_paper_duplicate_name',
      'short bond paper',
      'paper',
      'sheet'
    )
  $$,
  '23505',
  NULL::text,
  'inventory display names are case-insensitively unique'
);

-- ------------------------------------------------------------
-- DOCUMENT RATE TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.document_print_rates (
      service_code,
      coverage_tier_id,
      amount
    )
    VALUES (
      'bw_print',
      '00000000-0000-0000-0000-000000001001',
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
      '00000000-0000-0000-0000-000000001001',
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
  '00000000-0000-0000-0000-000000001001',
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
  '00000000-0000-0000-0000-000000001002',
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
      '00000000-0000-0000-0000-000000001001',
      2.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active B&W rates are rejected'
);

-- ------------------------------------------------------------
-- BOOK BINDING RATE TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.book_binding_rates (
      paper_size,
      base_amount,
      base_page_limit
    )
    VALUES (
      'short',
      350.00,
      0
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
VALUES (
  'short',
  350.00
);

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

-- ------------------------------------------------------------
-- PHOTO RATE TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.photo_print_rates (
      photo_option_id,
      amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000002001',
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
  '00000000-0000-0000-0000-000000002001',
  50.00
);

INSERT INTO public.photo_print_rates (
  photo_option_id,
  material,
  amount
)
VALUES (
  '00000000-0000-0000-0000-000000002002',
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
      '00000000-0000-0000-0000-000000002002',
      'glossy',
      12.00
    )
  $$,
  '23505',
  NULL::text,
  'duplicate active material photo rates are rejected'
);

-- ------------------------------------------------------------
-- FINISHING RATE TESTS
-- ------------------------------------------------------------

SELECT throws_ok(
  $$
    INSERT INTO public.finishing_rates (
      finishing_code,
      amount
    )
    VALUES (
      'staple',
      -1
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
VALUES (
  'staple',
  0.00
);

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

-- ------------------------------------------------------------
-- FOREIGN KEY AND TIMESTAMP BEHAVIOR
-- ------------------------------------------------------------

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
  display_name = 'B&W Print Updated',
  updated_at = '2000-01-01 00:00:00+00'
WHERE code = 'bw_print';

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.services
    WHERE code = 'bw_print'
  ),
  'updated_at trigger overrides caller-supplied timestamp'
);

-- ------------------------------------------------------------
-- APPLICATION TABLE COUNT
-- ------------------------------------------------------------

WITH approved_tables(table_name) AS (
  SELECT unnest(
    ARRAY[
      'profiles',
      'branches',
      'shop_settings',
      'services',
      'coverage_tiers',
      'photo_print_options',
      'finishing_options',
      'document_print_rates',
      'book_binding_rates',
      'photo_print_rates',
      'finishing_rates',
      'tarpaulin_settings',
      'tarpaulin_sizes',
      'tarpaulin_materials',
      'tarpaulin_rates',
      'tarpaulin_addon_options',
      'tarpaulin_addon_rates',
      'etc_baselines',
      'guest_sessions',
      'order_submissions',
      'order_files',
      'submission_finishing_items',
      'submission_tarpaulin_details',
      'submission_tarpaulin_addons',
      'file_analyses',
      'file_page_analyses',
      'submission_cost_items',
      'orders',
      'order_status_history',
      'payments',
      'queue_entries',
      'order_estimates',
      'claim_tokens',
      'release_records',
      'notifications',
      'push_subscriptions',
      'inventory_items',
      'branch_inventory',
      'inventory_usage_rules',
      'inventory_transactions'
    ]
  )
)
SELECT is(
  (
    SELECT count(*)
    FROM approved_tables
    WHERE to_regclass(
      format('public.%I', table_name)
    ) IS NOT NULL
  ),
  12::bigint,
  '12 of 40 application tables exist'
);

SELECT * FROM finish();

ROLLBACK;