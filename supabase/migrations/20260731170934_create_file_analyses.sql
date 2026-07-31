BEGIN;

-- ============================================================
-- SWIFTPRESS
-- File-level Automated File Analysis lifecycle and results.
--
-- Dependency-safe table order:
--   file_analyses
--
-- This migration intentionally does not:
--   - create file_page_analyses
--   - create submission_cost_items
--   - create or alter enum types
--   - add analysis_status to order_files
--   - represent non-AFA services with not_required
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create AFA job, transition, locking, ACC, or ETC
--     functions
--   - create cross-table service, validation, ownership, or
--     submission-lock triggers
--
-- Protected workflow enforcement remains mandatory for:
--   - AFA-service eligibility
--   - file/submission service consistency
--   - successful file validation before analysis
--   - trusted backend-only writes
--   - valid status transitions
--   - completed-result immutability after Proceed
-- ============================================================

CREATE TABLE public.file_analyses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  file_id uuid NOT NULL,
  service_code text NOT NULL,

  status public.analysis_status
    NOT NULL DEFAULT 'queued'::public.analysis_status,

  engine_version text,

  total_pages integer,

  summary jsonb NOT NULL DEFAULT '{}'::jsonb,

  error_code text,
  error_message text,

  started_at timestamptz,
  completed_at timestamptz,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT file_analyses_file_fkey
    FOREIGN KEY (file_id)
    REFERENCES public.order_files(id)
    ON DELETE RESTRICT,

  CONSTRAINT file_analyses_service_fkey
    FOREIGN KEY (service_code)
    REFERENCES public.services(code)
    ON DELETE RESTRICT,

  CONSTRAINT file_analyses_file_key
    UNIQUE (file_id),

  CONSTRAINT file_analyses_total_pages_check
    CHECK (
      total_pages IS NULL
      OR total_pages > 0
    ),

  CONSTRAINT file_analyses_completed_at_check
    CHECK (
      status <> 'completed'::public.analysis_status
      OR completed_at IS NOT NULL
    ),

  CONSTRAINT file_analyses_failed_error_check
    CHECK (
      status <> 'failed'::public.analysis_status
      OR error_code IS NOT NULL
      OR error_message IS NOT NULL
    ),

  CONSTRAINT file_analyses_completed_engine_check
    CHECK (
      status <> 'completed'::public.analysis_status
      OR engine_version IS NOT NULL
    )
);

CREATE TRIGGER set_file_analyses_updated_at
BEFORE UPDATE ON public.file_analyses
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;