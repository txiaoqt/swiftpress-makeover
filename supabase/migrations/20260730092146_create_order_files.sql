BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Private original-file and preview-file metadata.
--
-- Dependency-safe table order:
--   order_files
--
-- This migration intentionally does not:
--   - create file_analyses or file_page_analyses
--   - duplicate analysis_status in order_files
--   - create or alter enum types
--   - create Storage buckets or Storage policies
--   - insert seed data
--   - enable Row Level Security
--   - create RLS policies
--   - create public or reporting views
--   - create upload, validation, AFA, cleanup, or retention
--     functions
--   - create cross-table lifecycle or immutability triggers
--
-- Validation state belongs to order_files.
-- AFA state belongs only to future file_analyses records.
-- ============================================================

CREATE TABLE public.order_files (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  submission_id uuid NOT NULL,
  order_id uuid,

  file_sequence integer NOT NULL DEFAULT 1,

  storage_scope public.storage_scope NOT NULL,

  original_file_name text NOT NULL,
  mime_type text NOT NULL,
  extension text NOT NULL,

  size_bytes bigint NOT NULL,

  sha256_hex text,

  original_bucket text,
  original_object_path text,

  preview_bucket text,
  preview_object_path text,

  page_count integer,

  validation_status public.file_validation_status
    NOT NULL DEFAULT 'pending'::public.file_validation_status,

  validation_message text,

  preview_generated_at timestamptz,

  retention_delete_at timestamptz,

  deleted_at timestamptz,
  deletion_reason text,

  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT order_files_submission_sequence_key
    UNIQUE (submission_id, file_sequence),

  CONSTRAINT order_files_submission_fkey
    FOREIGN KEY (submission_id)
    REFERENCES public.order_submissions(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_files_order_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id)
    ON DELETE RESTRICT,

  CONSTRAINT order_files_file_sequence_check
    CHECK (file_sequence > 0),

  CONSTRAINT order_files_size_bytes_check
    CHECK (size_bytes > 0),

  CONSTRAINT order_files_extension_lowercase_check
    CHECK (extension = lower(extension)),

  CONSTRAINT order_files_page_count_check
    CHECK (
      page_count IS NULL
      OR page_count > 0
    ),

  CONSTRAINT order_files_sha256_hex_check
    CHECK (
      sha256_hex IS NULL
      OR sha256_hex ~ '^[0-9a-f]{64}$'
    ),

  CONSTRAINT order_files_original_storage_pair_check
    CHECK (
      (
        original_bucket IS NULL
        AND original_object_path IS NULL
      )
      OR
      (
        original_bucket IS NOT NULL
        AND original_object_path IS NOT NULL
      )
    ),

  CONSTRAINT order_files_preview_storage_pair_check
    CHECK (
      (
        preview_bucket IS NULL
        AND preview_object_path IS NULL
      )
      OR
      (
        preview_bucket IS NOT NULL
        AND preview_object_path IS NOT NULL
      )
    ),

  CONSTRAINT order_files_active_original_storage_check
    CHECK (
      deleted_at IS NOT NULL
      OR (
        original_bucket IS NOT NULL
        AND original_object_path IS NOT NULL
      )
    ),

  CONSTRAINT order_files_deletion_reason_check
    CHECK (
      deleted_at IS NULL
      OR deletion_reason IS NOT NULL
    )
);

-- Submission-scoped file lookup.
CREATE INDEX order_files_submission_idx
  ON public.order_files (submission_id);

-- Finalized-order file lookup.
CREATE INDEX order_files_order_idx
  ON public.order_files (order_id);

-- One database row per physical original Storage object.
CREATE UNIQUE INDEX order_files_original_object_uidx
  ON public.order_files (
    original_bucket,
    original_object_path
  )
  WHERE original_object_path IS NOT NULL;

-- One database row per generated preview Storage object.
CREATE UNIQUE INDEX order_files_preview_object_uidx
  ON public.order_files (
    preview_bucket,
    preview_object_path
  )
  WHERE preview_object_path IS NOT NULL;

-- Retention cleanup candidate lookup.
CREATE INDEX order_files_cleanup_idx
  ON public.order_files (retention_delete_at)
  WHERE deleted_at IS NULL
    AND retention_delete_at IS NOT NULL;

-- Validation-state workload lookup.
--
-- analysis_status is intentionally absent. AFA lifecycle belongs
-- exclusively to future file_analyses records.
CREATE INDEX order_files_validation_idx
  ON public.order_files (validation_status);

CREATE TRIGGER set_order_files_updated_at
BEFORE UPDATE ON public.order_files
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

COMMIT;