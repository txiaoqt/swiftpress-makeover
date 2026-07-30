BEGIN;

-- ============================================================
-- SWIFTPRESS
-- One normalized Tarpaulin configuration and transactional
-- snapshot per Tarpaulin submission.
--
-- Dependency-safe table order:
--   submission_tarpaulin_details
--
-- This migration intentionally does not:
--   - create submission_tarpaulin_addons
--   - create file-analysis or cost-item tables
--   - create or alter enum types
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create ACC, ETC, validation, lifecycle, locking, or
--     immutability functions or triggers
--
-- Cross-table validation remains mandatory for:
--   - Tarpaulin service eligibility
--   - registered-only ordering
--   - active size and material selection
--   - selected normalized-size matching
--   - configured dimension limits and increments
--   - active fixed-rate availability
--   - exactly one active file before Proceed
--   - quantity-limit validation
--   - authoritative snapshot copying
--   - locked-submission immutability
-- ============================================================

CREATE TABLE public.submission_tarpaulin_details (
  submission_id uuid PRIMARY KEY,

  tarpaulin_size_id uuid NOT NULL,
  tarpaulin_material_id uuid NOT NULL,

  requested_width_ft numeric(8,2) NOT NULL,
  requested_height_ft numeric(8,2) NOT NULL,

  area_sq_ft numeric(12,2)
    GENERATED ALWAYS AS (
      requested_width_ft * requested_height_ft
    ) STORED,

  perimeter_ft numeric(12,2)
    GENERATED ALWAYS AS (
      2 * (
        requested_width_ft +
        requested_height_ft
      )
    ) STORED,

  size_label_snapshot text NOT NULL,
  material_name_snapshot text NOT NULL,
  material_weight_oz_snapshot numeric(6,2) NOT NULL,

  is_provisional_snapshot boolean
    NOT NULL DEFAULT false,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT submission_tarpaulin_details_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_tarpaulin_details_size_fkey
    FOREIGN KEY (tarpaulin_size_id)
    REFERENCES public.tarpaulin_sizes(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_tarpaulin_details_material_fkey
    FOREIGN KEY (tarpaulin_material_id)
    REFERENCES public.tarpaulin_materials(id)
    ON DELETE RESTRICT
);

CREATE TRIGGER set_submission_tarpaulin_details_updated_at
BEFORE UPDATE ON public.submission_tarpaulin_details
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;