BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Service catalog, standard pricing, and shared inventory
-- item catalog.
--
-- Dependency-safe table order:
--   4.  services
--   5.  coverage_tiers
--   6.  photo_print_options
--   7.  finishing_options
--   8.  inventory_items
--   9.  document_print_rates
--   10. book_binding_rates
--   11. photo_print_rates
--   12. finishing_rates
--
-- This migration intentionally does not:
--   - insert seed data
--   - enable RLS
--   - create policies or public-safe views
--   - create pricing functions
--   - create cross-table validation triggers
-- ============================================================

-- ------------------------------------------------------------
-- TABLE 4: SERVICES
-- ------------------------------------------------------------

CREATE TABLE public.services (
  code text PRIMARY KEY,
  display_name text NOT NULL,

  is_active boolean NOT NULL DEFAULT true,

  allows_registered_orders boolean NOT NULL DEFAULT true,
  allows_walk_in_orders boolean NOT NULL DEFAULT true,
  requires_afa boolean NOT NULL DEFAULT false,

  maximum_files smallint NOT NULL DEFAULT 10,
  maximum_file_size_bytes bigint NOT NULL DEFAULT 104857600,

  allowed_extensions text[] NOT NULL DEFAULT '{}'::text[],
  allowed_mime_types text[] NOT NULL DEFAULT '{}'::text[],

  queue_lane public.queue_lane NOT NULL
    DEFAULT 'standard'::public.queue_lane,

  estimate_mode public.estimate_mode NOT NULL
    DEFAULT 'queue_based'::public.estimate_mode,

  is_provisional boolean NOT NULL DEFAULT false,
  provisional_note text,

  sort_order smallint NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT services_code_format_check
    CHECK (code ~ '^[a-z0-9_]+$'),

  CONSTRAINT services_code_allowed_check
    CHECK (
      code IN (
        'bw_print',
        'colored_print',
        'book_binding',
        'photo_print',
        'tarpaulin_printing'
      )
    ),

  CONSTRAINT services_display_name_not_blank_check
    CHECK (trim(display_name) <> ''),

  CONSTRAINT services_maximum_files_positive_check
    CHECK (maximum_files > 0),

  CONSTRAINT services_maximum_file_size_positive_check
    CHECK (maximum_file_size_bytes > 0),

  CONSTRAINT services_allowed_extensions_not_empty_check
    CHECK (cardinality(allowed_extensions) > 0),

  CONSTRAINT services_allowed_mime_types_not_empty_check
    CHECK (cardinality(allowed_mime_types) > 0)
);

-- ------------------------------------------------------------
-- TABLE 5: COVERAGE TIERS
-- ------------------------------------------------------------

CREATE TABLE public.coverage_tiers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  service_code text NOT NULL,
  tier_code text NOT NULL,
  display_name text NOT NULL,

  trigger_type public.coverage_trigger NOT NULL,

  minimum_coverage_pct numeric(5,2),
  maximum_coverage_pct numeric(5,2),

  sort_order smallint NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT coverage_tiers_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT coverage_tiers_service_code_uidx
    UNIQUE (service_code, tier_code),

  CONSTRAINT coverage_tiers_service_check
    CHECK (
      service_code IN ('bw_print', 'colored_print')
    ),

  CONSTRAINT coverage_tiers_minimum_pct_check
    CHECK (
      minimum_coverage_pct IS NULL
      OR minimum_coverage_pct BETWEEN 0 AND 100
    ),

  CONSTRAINT coverage_tiers_maximum_pct_check
    CHECK (
      maximum_coverage_pct IS NULL
      OR maximum_coverage_pct BETWEEN 0 AND 100
    ),

  CONSTRAINT coverage_tiers_trigger_values_check
    CHECK (
      (
        trigger_type = 'percentage_range'::public.coverage_trigger
        AND minimum_coverage_pct IS NOT NULL
        AND maximum_coverage_pct IS NOT NULL
        AND minimum_coverage_pct <= maximum_coverage_pct
      )
      OR
      (
        trigger_type <> 'percentage_range'::public.coverage_trigger
        AND minimum_coverage_pct IS NULL
        AND maximum_coverage_pct IS NULL
      )
    )
);

-- ------------------------------------------------------------
-- TABLE 6: PHOTO PRINT OPTIONS
-- ------------------------------------------------------------

CREATE TABLE public.photo_print_options (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  code text NOT NULL,
  category public.photo_option_category NOT NULL,
  display_name text NOT NULL,
  description text,

  included_quantity integer,
  default_material public.photo_material,

  configuration jsonb NOT NULL DEFAULT '{}'::jsonb,

  is_orderable boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  sort_order smallint NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT photo_print_options_code_uidx
    UNIQUE (code),

  CONSTRAINT photo_print_options_display_name_not_blank_check
    CHECK (trim(display_name) <> ''),

  CONSTRAINT photo_print_options_orderability_check
    CHECK (
      (
        category IN (
          'package'::public.photo_option_category,
          'loose_print'::public.photo_option_category
        )
        AND is_orderable = true
      )
      OR
      (
        category = 'studio_display_only'::public.photo_option_category
        AND is_orderable = false
      )
    ),

  CONSTRAINT photo_print_options_package_check
    CHECK (
      category <> 'package'::public.photo_option_category
      OR (
        included_quantity > 0
        AND default_material IS NOT NULL
      )
    ),

  CONSTRAINT photo_print_options_loose_print_check
    CHECK (
      category <> 'loose_print'::public.photo_option_category
      OR included_quantity IS NULL
    )
);

-- ------------------------------------------------------------
-- TABLE 7: FINISHING OPTIONS
-- ------------------------------------------------------------

CREATE TABLE public.finishing_options (
  code text PRIMARY KEY,
  display_name text NOT NULL,

  charging_basis public.finishing_charging_basis NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  sort_order smallint NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT finishing_options_code_check
    CHECK (
      code IN ('staple', 'folder', 'lamination')
    ),

  CONSTRAINT finishing_options_charging_basis_check
    CHECK (
      (
        code = 'staple'
        AND charging_basis =
          'per_copy'::public.finishing_charging_basis
      )
      OR
      (
        code = 'folder'
        AND charging_basis =
          'manual_quantity'::public.finishing_charging_basis
      )
      OR
      (
        code = 'lamination'
        AND charging_basis =
          'per_selected_piece'::public.finishing_charging_basis
      )
    )
);

-- ------------------------------------------------------------
-- TABLE 8 IN PHYSICAL CREATION ORDER: INVENTORY ITEMS
-- ------------------------------------------------------------

CREATE TABLE public.inventory_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  code text NOT NULL,
  display_name text NOT NULL,
  category text NOT NULL,

  base_unit public.inventory_unit NOT NULL,
  reporting_unit public.inventory_unit,

  units_per_reporting_unit numeric(14,4)
    NOT NULL DEFAULT 1.0000,

  default_minimum_threshold numeric(14,4)
    NOT NULL DEFAULT 1.0000,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT inventory_items_code_key
    UNIQUE (code),

  CONSTRAINT inventory_items_units_per_reporting_unit_check
    CHECK (units_per_reporting_unit > 0),

  CONSTRAINT inventory_items_minimum_threshold_check
    CHECK (default_minimum_threshold >= 0)
);

-- ------------------------------------------------------------
-- TABLE 9: DOCUMENT PRINT RATES
-- ------------------------------------------------------------

CREATE TABLE public.document_print_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  service_code text NOT NULL,
  paper_size public.paper_size,
  coverage_tier_id uuid NOT NULL,

  amount numeric(12,2) NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT document_print_rates_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT document_print_rates_coverage_tier_fkey
    FOREIGN KEY (coverage_tier_id)
    REFERENCES public.coverage_tiers(id)
    ON DELETE RESTRICT,

  CONSTRAINT document_print_rates_amount_positive_check
    CHECK (amount > 0),

  CONSTRAINT document_print_rates_service_paper_check
    CHECK (
      (
        service_code = 'bw_print'
        AND paper_size IS NULL
      )
      OR
      (
        service_code = 'colored_print'
        AND paper_size IS NOT NULL
      )
    )
);

-- ------------------------------------------------------------
-- TABLE 10: BOOK BINDING RATES
-- ------------------------------------------------------------

CREATE TABLE public.book_binding_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  paper_size public.paper_size NOT NULL,

  base_page_limit integer NOT NULL DEFAULT 200,
  base_amount numeric(12,2) NOT NULL,

  additional_block_pages integer NOT NULL DEFAULT 50,
  additional_block_amount numeric(12,2)
    NOT NULL DEFAULT 50.00,

  partial_block_policy public.book_binding_block_policy
    NOT NULL DEFAULT 'started_block'::public.book_binding_block_policy,

  title_line_threshold smallint NOT NULL DEFAULT 2,
  name_count_threshold smallint NOT NULL DEFAULT 5,

  cover_surcharge_amount numeric(12,2)
    NOT NULL DEFAULT 20.00,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT true,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT book_binding_rates_base_page_limit_check
    CHECK (base_page_limit > 0),

  CONSTRAINT book_binding_rates_base_amount_check
    CHECK (base_amount > 0),

  CONSTRAINT book_binding_rates_additional_pages_check
    CHECK (additional_block_pages > 0),

  CONSTRAINT book_binding_rates_additional_amount_check
    CHECK (additional_block_amount >= 0),

  CONSTRAINT book_binding_rates_title_threshold_check
    CHECK (title_line_threshold > 0),

  CONSTRAINT book_binding_rates_name_threshold_check
    CHECK (name_count_threshold > 0),

  CONSTRAINT book_binding_rates_cover_surcharge_check
    CHECK (cover_surcharge_amount >= 0)
);

-- ------------------------------------------------------------
-- TABLE 11: PHOTO PRINT RATES
-- ------------------------------------------------------------

CREATE TABLE public.photo_print_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  photo_option_id uuid NOT NULL,
  material public.photo_material,

  amount numeric(12,2) NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT photo_print_rates_option_fkey
    FOREIGN KEY (photo_option_id)
    REFERENCES public.photo_print_options(id)
    ON DELETE RESTRICT,

  CONSTRAINT photo_print_rates_amount_check
    CHECK (amount >= 0)
);

-- ------------------------------------------------------------
-- TABLE 12: FINISHING RATES
-- ------------------------------------------------------------

CREATE TABLE public.finishing_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  finishing_code text NOT NULL,
  amount numeric(12,2) NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT finishing_rates_option_fkey
    FOREIGN KEY (finishing_code)
    REFERENCES public.finishing_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT finishing_rates_amount_check
    CHECK (amount >= 0)
);

-- ------------------------------------------------------------
-- REQUIRED CATALOG AND LOOKUP INDEXES
-- ------------------------------------------------------------

CREATE UNIQUE INDEX services_display_name_lower_uidx
  ON public.services (lower(display_name));

CREATE INDEX services_active_orderable_idx
  ON public.services (
    is_active,
    allows_registered_orders,
    allows_walk_in_orders
  );

CREATE INDEX coverage_tiers_service_active_idx
  ON public.coverage_tiers (
    service_code,
    is_active,
    sort_order
  );

CREATE INDEX photo_print_options_category_active_idx
  ON public.photo_print_options (
    category,
    is_active,
    sort_order
  );

CREATE UNIQUE INDEX inventory_items_display_name_lower_uidx
  ON public.inventory_items (lower(display_name));

CREATE INDEX inventory_items_category_active_idx
  ON public.inventory_items (category, is_active);

CREATE UNIQUE INDEX bw_document_rate_active_uidx
  ON public.document_print_rates (
    service_code,
    coverage_tier_id
  )
  WHERE is_active = true
    AND paper_size IS NULL;

CREATE UNIQUE INDEX sized_document_rate_active_uidx
  ON public.document_print_rates (
    service_code,
    paper_size,
    coverage_tier_id
  )
  WHERE is_active = true
    AND paper_size IS NOT NULL;

CREATE INDEX document_print_rates_lookup_idx
  ON public.document_print_rates (
    service_code,
    paper_size,
    coverage_tier_id,
    is_active
  );

CREATE UNIQUE INDEX one_active_binding_rate_per_size_idx
  ON public.book_binding_rates (paper_size)
  WHERE is_active = true;

CREATE UNIQUE INDEX photo_rate_no_material_active_uidx
  ON public.photo_print_rates (photo_option_id)
  WHERE material IS NULL
    AND is_active = true;

CREATE UNIQUE INDEX photo_rate_material_active_uidx
  ON public.photo_print_rates (
    photo_option_id,
    material
  )
  WHERE material IS NOT NULL
    AND is_active = true;

CREATE UNIQUE INDEX one_active_finishing_rate_idx
  ON public.finishing_rates (finishing_code)
  WHERE is_active = true;

-- ------------------------------------------------------------
-- UPDATED_AT TRIGGERS
-- Uses public.set_updated_at() from Migration 4.
-- ------------------------------------------------------------

CREATE TRIGGER set_services_updated_at
BEFORE UPDATE ON public.services
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_coverage_tiers_updated_at
BEFORE UPDATE ON public.coverage_tiers
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_photo_print_options_updated_at
BEFORE UPDATE ON public.photo_print_options
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_finishing_options_updated_at
BEFORE UPDATE ON public.finishing_options
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_inventory_items_updated_at
BEFORE UPDATE ON public.inventory_items
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_document_print_rates_updated_at
BEFORE UPDATE ON public.document_print_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_book_binding_rates_updated_at
BEFORE UPDATE ON public.book_binding_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_photo_print_rates_updated_at
BEFORE UPDATE ON public.photo_print_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_finishing_rates_updated_at
BEFORE UPDATE ON public.finishing_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;