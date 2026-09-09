BEGIN;

CREATE POLICY order_submissions_file_analysis_owner_select_colored_walkin_release
ON public.order_submissions
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  service_code = 'colored_print'
  AND order_type = 'walk_in'::public.order_type
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'converted'::public.submission_status
  AND configuration_locked_at IS NOT NULL
);

CREATE POLICY order_files_file_analysis_owner_select_colored_walkin_release
ON public.order_files
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  storage_scope = 'walk_in_temporary'::public.storage_scope
  AND order_id IS NOT NULL
  AND deleted_at IS NULL
  AND validation_status = 'valid'::public.file_validation_status
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

CREATE POLICY file_analyses_file_analysis_owner_select_colored_walkin_release
ON public.file_analyses
FOR SELECT
TO swiftpress_file_analysis_owner
USING (
  service_code = 'colored_print'
  AND status = 'completed'::public.analysis_status
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
      AND file_record.order_id IS NOT NULL
      AND file_record.deleted_at IS NULL
      AND file_record.validation_status = 'valid'::public.file_validation_status
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

COMMIT;
