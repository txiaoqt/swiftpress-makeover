BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Submission-level Staple, Folder, and targeted Lamination
-- selections.
--
-- Dependency-safe table order:
--   submission_finishing_items
--
-- This migration intentionally does not:
--   - create Tarpaulin detail or add-on tables
--   - create file-analysis or cost-item tables
--   - create or alter enum types
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create ACC, validation, lifecycle, locking, or
--     immutability functions or triggers
--
-- Cross-table validation remains mandatory for:
--   - Staple quantity matching submission quantity
--   - target file belonging to the same submission
--   - Lamination page bounds
--   - null-page standalone JPG/PNG eligibility
--   - Tarpaulin exclusion
--   - locked-submission immutability
-- ============================================================

CREATE TABLE public.submission_finishing_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  submission_id uuid NOT NULL,
  finishing_code text NOT NULL,

  quantity integer NOT NULL DEFAULT 1,

  target_file_id uuid,
  target_page_number integer,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT submission_finishing_items_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_finishing_items_finishing_fkey
    FOREIGN KEY (finishing_code)
    REFERENCES public.finishing_options(code)
    ON DELETE RESTRICT,

  CONSTRAINT submission_finishing_items_target_file_fkey
    FOREIGN KEY (target_file_id)
    REFERENCES public.order_files(id)
    ON DELETE RESTRICT,

  CONSTRAINT submission_finishing_items_quantity_check
    CHECK (quantity > 0),

  CONSTRAINT submission_finishing_items_target_page_check
    CHECK (
      target_page_number IS NULL
      OR target_page_number > 0
    ),

  CONSTRAINT submission_finishing_items_target_shape_check
    CHECK (
      (
        finishing_code IN ('staple', 'folder')
        AND target_file_id IS NULL
        AND target_page_number IS NULL
      )
      OR
      (
        finishing_code = 'lamination'
        AND target_file_id IS NOT NULL
      )
    )
);

-- At most one shared Staple row and one shared Folder row
-- per submission.
CREATE UNIQUE INDEX submission_single_finishing_uidx
  ON public.submission_finishing_items (
    submission_id,
    finishing_code
  )
  WHERE finishing_code IN ('staple', 'folder');

-- A Lamination target is unique per submission, file, and page.
-- Page zero is an index-only sentinel for the approved null-page
-- standalone JPG/PNG case. It is not stored in the table.
CREATE UNIQUE INDEX submission_lamination_target_uidx
  ON public.submission_finishing_items (
    submission_id,
    target_file_id,
    COALESCE(target_page_number, 0)
  )
  WHERE finishing_code = 'lamination';

CREATE TRIGGER set_submission_finishing_items_updated_at
BEFORE UPDATE ON public.submission_finishing_items
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;