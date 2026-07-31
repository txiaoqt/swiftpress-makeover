BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Authoritative itemized submission pricing snapshots.
--
-- Dependency-safe table order:
--   submission_cost_items
--
-- This migration intentionally does not:
--   - create payments or later operational tables
--   - create or alter enum types
--   - insert seed data
--   - implement calculate_submission_cost()
--   - create item-type/source validation triggers
--   - enforce active-rate or cross-table service consistency
--   - enforce Proceed locking or cost-item immutability
--   - enable Row Level Security
--   - create RLS policies
--   - create grants, revokes, public views, or reporting views
--
-- Protected workflow enforcement remains mandatory for:
--   - backend-authoritative ACC
--   - exact item-type/source-reference matching
--   - active and service-compatible pricing sources
--   - authoritative snapshot copying
--   - post-Proceed immutability
--   - denial of direct customer writes
-- ============================================================

CREATE TABLE public.submission_cost_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  submission_id uuid NOT NULL,

  item_type public.cost_item_type NOT NULL,

  service_code text NOT NULL,

  file_page_analysis_id bigint,

  document_print_rate_id uuid,
  book_binding_rate_id uuid,
  photo_print_rate_id uuid,
  finishing_rate_id uuid,
  tarpaulin_rate_id uuid,
  tarpaulin_addon_rate_id uuid,

  description text NOT NULL,

  quantity numeric(14,4) NOT NULL DEFAULT 1.0000,

  unit_amount numeric(12,2) NOT NULL DEFAULT 0.00,

  line_amount numeric(12,2)
    GENERATED ALWAYS AS (
      round(quantity * unit_amount, 2)
    ) STORED,

  is_provisional_snapshot boolean
    NOT NULL DEFAULT false,

  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,

  created_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT submission_cost_items_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_file_page_analysis_fkey
    FOREIGN KEY (file_page_analysis_id)
    REFERENCES public.file_page_analyses(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_document_print_rate_fkey
    FOREIGN KEY (document_print_rate_id)
    REFERENCES public.document_print_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_book_binding_rate_fkey
    FOREIGN KEY (book_binding_rate_id)
    REFERENCES public.book_binding_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_photo_print_rate_fkey
    FOREIGN KEY (photo_print_rate_id)
    REFERENCES public.photo_print_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_finishing_rate_fkey
    FOREIGN KEY (finishing_rate_id)
    REFERENCES public.finishing_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_tarpaulin_rate_fkey
    FOREIGN KEY (tarpaulin_rate_id)
    REFERENCES public.tarpaulin_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_tarpaulin_addon_rate_fkey
    FOREIGN KEY (tarpaulin_addon_rate_id)
    REFERENCES public.tarpaulin_addon_rates(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_cost_items_quantity_check
    CHECK (quantity > 0),

  CONSTRAINT submission_cost_items_unit_amount_check
    CHECK (unit_amount >= 0),

  CONSTRAINT submission_cost_items_description_check
    CHECK (trim(description) <> '')
);

CREATE INDEX submission_cost_items_submission_idx
  ON public.submission_cost_items (
    submission_id,
    item_type
  );

CREATE INDEX submission_cost_items_page_analysis_idx
  ON public.submission_cost_items (
    file_page_analysis_id
  )
  WHERE file_page_analysis_id IS NOT NULL;

COMMIT;