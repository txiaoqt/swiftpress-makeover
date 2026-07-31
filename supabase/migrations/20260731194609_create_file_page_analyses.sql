BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Page-level Automated File Analysis output.
--
-- Dependency-safe table order:
--   file_page_analyses
--
-- This migration intentionally does not:
--   - create submission_cost_items
--   - store monetary page prices or totals
--   - create or alter enum types
--   - modify file_analyses or order_files
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create AFA job, replacement, locking, ACC, or ETC
--     functions
--   - enforce cross-table service, page-count, tier, snapshot,
--     ownership, or submission-lock rules
--
-- Protected workflow enforcement remains mandatory for:
--   - completed parent analysis validation
--   - page_number <= file_analyses.total_pages
--   - service-appropriate page output
--   - coverage-tier service consistency
--   - authoritative snapshot copying
--   - trusted backend-only writes
--   - post-Proceed immutability
-- ============================================================

CREATE TABLE public.file_page_analyses (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  file_analysis_id uuid NOT NULL,

  page_number integer NOT NULL,

  coverage_tier_id uuid,

  tier_code_snapshot text,
  tier_name_snapshot text,

  has_graphic boolean NOT NULL DEFAULT false,

  black_coverage_pct numeric(5,2),
  colored_coverage_pct numeric(5,2),

  analysis_payload jsonb NOT NULL DEFAULT '{}'::jsonb,

  created_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT file_page_analyses_file_analysis_fkey
    FOREIGN KEY (file_analysis_id)
    REFERENCES public.file_analyses(id)
    ON DELETE RESTRICT,

  CONSTRAINT file_page_analyses_coverage_tier_fkey
    FOREIGN KEY (coverage_tier_id)
    REFERENCES public.coverage_tiers(id)
    ON DELETE RESTRICT,

  CONSTRAINT file_page_analyses_file_page_key
    UNIQUE (file_analysis_id, page_number),

  CONSTRAINT file_page_analyses_page_number_check
    CHECK (page_number > 0),

  CONSTRAINT file_page_analyses_black_coverage_check
    CHECK (
      black_coverage_pct IS NULL
      OR black_coverage_pct BETWEEN 0 AND 100
    ),

  CONSTRAINT file_page_analyses_colored_coverage_check
    CHECK (
      colored_coverage_pct IS NULL
      OR colored_coverage_pct BETWEEN 0 AND 100
    )
);

CREATE INDEX file_page_analyses_tier_idx
  ON public.file_page_analyses (coverage_tier_id);

COMMIT;