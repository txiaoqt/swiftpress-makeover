BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Tarpaulin configuration and ETC baseline tables.
--
-- Dependency-safe table order:
--   13. tarpaulin_settings
--   14. tarpaulin_sizes
--   15. tarpaulin_materials
--   16. tarpaulin_rates
--   17. tarpaulin_addon_options
--   18. tarpaulin_addon_rates
--   19. etc_baselines
--
-- This migration intentionally does not:
--   - create or alter enum types
--   - seed configuration data
--   - enable Row Level Security
--   - create security policies
--   - create public or reporting views
--   - create cross-table validation functions or triggers
--   - create pricing or ETC calculation functions
-- ============================================================

-- ------------------------------------------------------------
-- TABLE 13: TARPAULIN SETTINGS
--
-- The primary key and ID constraint permit at most one row.
-- An approved seed migration will establish that row later.
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_settings (
  id smallint PRIMARY KEY DEFAULT 1,

  measurement_unit text NOT NULL DEFAULT 'ft',

  minimum_short_side_ft numeric(8,2)
    NOT NULL DEFAULT 1.00,

  minimum_long_side_ft numeric(8,2)
    NOT NULL DEFAULT 1.00,

  maximum_short_side_ft numeric(8,2)
    NOT NULL DEFAULT 6.00,

  maximum_long_side_ft numeric(8,2)
    NOT NULL DEFAULT 25.00,

  minimum_billable_area_sq_ft numeric(10,2)
    NOT NULL DEFAULT 1.00,

  dimension_increment_ft numeric(6,2)
    NOT NULL DEFAULT 1.00,

  maximum_quantity integer NOT NULL DEFAULT 10,

  recommended_resolution_dpi integer
    NOT NULL DEFAULT 150,

  production_day_basis public.day_basis
    NOT NULL DEFAULT 'calendar_days'::public.day_basis,

  is_provisional boolean NOT NULL DEFAULT true,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_settings_singleton_check
    CHECK (id = 1),

  CONSTRAINT tarpaulin_settings_measurement_unit_check
    CHECK (measurement_unit = 'ft'),

  CONSTRAINT tarpaulin_settings_minimum_short_side_check
    CHECK (minimum_short_side_ft > 0),

  CONSTRAINT tarpaulin_settings_minimum_long_side_check
    CHECK (minimum_long_side_ft > 0),

  CONSTRAINT tarpaulin_settings_minimum_side_order_check
    CHECK (
      minimum_short_side_ft <= minimum_long_side_ft
    ),

  CONSTRAINT tarpaulin_settings_maximum_short_side_check
    CHECK (
      maximum_short_side_ft >= minimum_short_side_ft
    ),

  CONSTRAINT tarpaulin_settings_maximum_long_side_check
    CHECK (
      maximum_long_side_ft >= minimum_long_side_ft
    ),

  CONSTRAINT tarpaulin_settings_maximum_side_order_check
    CHECK (
      maximum_short_side_ft <= maximum_long_side_ft
    ),

  CONSTRAINT tarpaulin_settings_billable_area_check
    CHECK (minimum_billable_area_sq_ft > 0),

  CONSTRAINT tarpaulin_settings_dimension_increment_check
    CHECK (dimension_increment_ft > 0),

  CONSTRAINT tarpaulin_settings_maximum_quantity_check
    CHECK (maximum_quantity > 0),

  CONSTRAINT tarpaulin_settings_resolution_check
    CHECK (recommended_resolution_dpi > 0)
);

-- ------------------------------------------------------------
-- TABLE 14: TARPAULIN SIZES
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_sizes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  code text NOT NULL,

  short_side_ft numeric(8,2) NOT NULL,
  long_side_ft numeric(8,2) NOT NULL,

  area_sq_ft numeric(12,2)
    GENERATED ALWAYS AS (
      short_side_ft * long_side_ft
    ) STORED,

  display_label text NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  sort_order smallint NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_sizes_code_key
    UNIQUE (code),

  CONSTRAINT tarpaulin_sizes_dimensions_key
    UNIQUE (short_side_ft, long_side_ft),

  CONSTRAINT tarpaulin_sizes_short_side_check
    CHECK (short_side_ft > 0),

  CONSTRAINT tarpaulin_sizes_long_side_check
    CHECK (long_side_ft > 0),

  CONSTRAINT tarpaulin_sizes_normalized_sides_check
    CHECK (short_side_ft <= long_side_ft)
);

-- ------------------------------------------------------------
-- TABLE 15: TARPAULIN MATERIALS
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_materials (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  code text NOT NULL,
  display_name text NOT NULL,
  weight_oz numeric(6,2) NOT NULL,
  description text,

  inventory_item_id uuid,

  is_default boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_materials_code_key
    UNIQUE (code),

  CONSTRAINT tarpaulin_materials_inventory_item_fkey
    FOREIGN KEY (inventory_item_id)
    REFERENCES public.inventory_items(id)
    ON DELETE RESTRICT,

  CONSTRAINT tarpaulin_materials_weight_check
    CHECK (weight_oz > 0)
);

-- ------------------------------------------------------------
-- TABLE 16: TARPAULIN RATES
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  tarpaulin_size_id uuid NOT NULL,
  tarpaulin_material_id uuid NOT NULL,

  amount numeric(12,2) NOT NULL,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,
  provisional_note text,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_rates_size_fkey
    FOREIGN KEY (tarpaulin_size_id)
    REFERENCES public.tarpaulin_sizes(id)
    ON DELETE RESTRICT,

  CONSTRAINT tarpaulin_rates_material_fkey
    FOREIGN KEY (tarpaulin_material_id)
    REFERENCES public.tarpaulin_materials(id)
    ON DELETE RESTRICT,

  CONSTRAINT tarpaulin_rates_amount_check
    CHECK (amount > 0)
);

-- ------------------------------------------------------------
-- TABLE 17: TARPAULIN ADD-ON OPTIONS
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_addon_options (
  code text PRIMARY KEY,

  display_name text NOT NULL,
  description text,

  charging_basis public.tarpaulin_addon_charging_basis
    NOT NULL,

  is_default boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  sort_order smallint NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_addon_options_contract_check
    CHECK (
      (
        code = 'four_corner_eyelets'
        AND charging_basis =
          'included_in_base'
            ::public.tarpaulin_addon_charging_basis
      )
      OR
      (
        code = 'perimeter_eyelets'
        AND charging_basis =
          'per_eyelet'
            ::public.tarpaulin_addon_charging_basis
      )
      OR
      (
        code = 'hemming_all_sides'
        AND charging_basis =
          'per_linear_foot'
            ::public.tarpaulin_addon_charging_basis
      )
      OR
      (
        code = 'layout_design'
        AND charging_basis =
          'per_submission'
            ::public.tarpaulin_addon_charging_basis
      )
    ),

  CONSTRAINT tarpaulin_addon_options_default_contract_check
    CHECK (
      (
        code = 'four_corner_eyelets'
        AND is_default = true
      )
      OR
      (
        code IN (
          'perimeter_eyelets',
          'hemming_all_sides',
          'layout_design'
        )
        AND is_default = false
      )
    )
);

-- ------------------------------------------------------------
-- TABLE 18: TARPAULIN ADD-ON RATES
-- ------------------------------------------------------------

CREATE TABLE public.tarpaulin_addon_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  addon_code text NOT NULL,

  amount numeric(12,2) NOT NULL DEFAULT 0.00,

  minimum_extra_seconds integer NOT NULL DEFAULT 0,
  maximum_extra_seconds integer NOT NULL DEFAULT 0,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT tarpaulin_addon_rates_option_fkey
    FOREIGN KEY (addon_code)
    REFERENCES public.tarpaulin_addon_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT tarpaulin_addon_rates_amount_check
    CHECK (amount >= 0),

  CONSTRAINT tarpaulin_addon_rates_minimum_seconds_check
    CHECK (minimum_extra_seconds >= 0),

  CONSTRAINT tarpaulin_addon_rates_duration_order_check
    CHECK (
      maximum_extra_seconds >= minimum_extra_seconds
    )
);

-- ------------------------------------------------------------
-- TABLE 19: ETC BASELINES
--
-- baseline_code is a required nonblank descriptive identifier.
-- It is not the authoritative unique selector.
--
-- Active rows are selected through:
--   branch_id
--   baseline_type
--   service_code or finishing_code
--   queue_lane
--   calculation_mode
--   calculation_basis
-- ------------------------------------------------------------

CREATE TABLE public.etc_baselines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  baseline_code text NOT NULL,

  branch_id uuid,

  baseline_type public.etc_baseline_type NOT NULL,

  service_code text,
  finishing_code text,

  queue_lane public.queue_lane
    NOT NULL DEFAULT 'standard'::public.queue_lane,

  calculation_mode public.estimate_mode
    NOT NULL DEFAULT 'queue_based'::public.estimate_mode,

  calculation_basis text NOT NULL,

  minimum_duration_seconds integer NOT NULL DEFAULT 0,
  maximum_duration_seconds integer NOT NULL DEFAULT 0,

  is_active boolean NOT NULL DEFAULT true,
  is_provisional boolean NOT NULL DEFAULT true,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT etc_baselines_branch_fkey
    FOREIGN KEY (branch_id)
    REFERENCES public.branches(id)
    ON DELETE RESTRICT,

  CONSTRAINT etc_baselines_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT etc_baselines_finishing_fkey
    FOREIGN KEY (finishing_code)
    REFERENCES public.finishing_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT etc_baselines_code_not_blank_check
    CHECK (trim(baseline_code) <> ''),

  CONSTRAINT etc_baselines_calculation_basis_check
    CHECK (
      calculation_basis IN (
        'per_page',
        'per_piece',
        'per_order',
        'per_selected_piece',
        'production_window'
      )
    ),

  CONSTRAINT etc_baselines_minimum_duration_check
    CHECK (minimum_duration_seconds >= 0),

  CONSTRAINT etc_baselines_duration_order_check
    CHECK (
      maximum_duration_seconds >= minimum_duration_seconds
    ),

  CONSTRAINT etc_baselines_selector_presence_check
    CHECK (
      (
        baseline_type IN (
          'service_per_page'::public.etc_baseline_type,
          'service_setup'::public.etc_baseline_type,
          'production_window'::public.etc_baseline_type
        )
        AND service_code IS NOT NULL
        AND finishing_code IS NULL
      )
      OR
      (
        baseline_type =
          'finishing'::public.etc_baseline_type
        AND service_code IS NULL
        AND finishing_code IS NOT NULL
      )
    ),

  CONSTRAINT etc_baselines_selector_check
    CHECK (
      (
        baseline_type =
          'service_per_page'::public.etc_baseline_type
        AND calculation_basis = 'per_page'
        AND service_code IS NOT NULL
        AND service_code IN (
          'bw_print',
          'colored_print',
          'book_binding'
        )
        AND finishing_code IS NULL
        AND queue_lane = 'standard'::public.queue_lane
        AND calculation_mode =
          'queue_based'::public.estimate_mode
      )

      OR

      (
        baseline_type =
          'service_per_page'::public.etc_baseline_type
        AND calculation_basis = 'per_piece'
        AND service_code IS NOT NULL
        AND service_code = 'photo_print'
        AND finishing_code IS NULL
        AND queue_lane = 'standard'::public.queue_lane
        AND calculation_mode =
          'queue_based'::public.estimate_mode
      )

      OR

      (
        baseline_type =
          'service_setup'::public.etc_baseline_type
        AND calculation_basis = 'per_order'
        AND service_code IS NOT NULL
        AND service_code IN (
          'bw_print',
          'colored_print',
          'book_binding',
          'photo_print'
        )
        AND finishing_code IS NULL
        AND queue_lane = 'standard'::public.queue_lane
        AND calculation_mode =
          'queue_based'::public.estimate_mode
      )

      OR

      (
        baseline_type =
          'finishing'::public.etc_baseline_type
        AND service_code IS NULL
        AND finishing_code IS NOT NULL
        AND queue_lane = 'standard'::public.queue_lane
        AND calculation_mode =
          'queue_based'::public.estimate_mode
        AND calculation_basis IN (
          'per_order',
          'per_selected_piece'
        )
      )

      OR

      (
        baseline_type =
          'production_window'::public.etc_baseline_type
        AND service_code IS NOT NULL
        AND service_code = 'tarpaulin_printing'
        AND finishing_code IS NULL
        AND queue_lane = 'tarpaulin'::public.queue_lane
        AND calculation_mode =
          'production_window'::public.estimate_mode
        AND calculation_basis = 'production_window'
      )
    )
);

-- ------------------------------------------------------------
-- ACTIVE UNIQUENESS INDEXES
-- ------------------------------------------------------------

CREATE UNIQUE INDEX one_active_default_tarpaulin_material_idx
  ON public.tarpaulin_materials (is_default)
  WHERE is_default = true
    AND is_active = true;

CREATE UNIQUE INDEX active_tarpaulin_size_material_rate_idx
  ON public.tarpaulin_rates (
    tarpaulin_size_id,
    tarpaulin_material_id
  )
  WHERE is_active = true;

CREATE UNIQUE INDEX one_active_tarpaulin_addon_rate_idx
  ON public.tarpaulin_addon_rates (addon_code)
  WHERE is_active = true;

CREATE UNIQUE INDEX etc_baselines_active_selector_uidx
  ON public.etc_baselines (
    COALESCE(
      branch_id,
      '00000000-0000-0000-0000-000000000000'::uuid
    ),
    baseline_type,
    COALESCE(service_code, ''),
    COALESCE(finishing_code, ''),
    queue_lane,
    calculation_mode,
    calculation_basis
  )
  WHERE is_active = true;

-- ------------------------------------------------------------
-- UPDATED_AT TRIGGERS
-- ------------------------------------------------------------

CREATE TRIGGER set_tarpaulin_settings_updated_at
BEFORE UPDATE ON public.tarpaulin_settings
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_tarpaulin_sizes_updated_at
BEFORE UPDATE ON public.tarpaulin_sizes
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_tarpaulin_materials_updated_at
BEFORE UPDATE ON public.tarpaulin_materials
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_tarpaulin_rates_updated_at
BEFORE UPDATE ON public.tarpaulin_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_tarpaulin_addon_options_updated_at
BEFORE UPDATE ON public.tarpaulin_addon_options
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_tarpaulin_addon_rates_updated_at
BEFORE UPDATE ON public.tarpaulin_addon_rates
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER set_etc_baselines_updated_at
BEFORE UPDATE ON public.etc_baselines
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;