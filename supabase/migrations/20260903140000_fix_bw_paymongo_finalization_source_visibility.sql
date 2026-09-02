BEGIN;

CREATE POLICY order_submissions_bw_reg_owner_payment_gateway_select
ON public.order_submissions
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND service_code = 'bw_print'
  AND order_type = 'registered'
  AND guest_session_id IS NULL
  AND status = 'payment_pending'
  AND configuration_locked_at IS NOT NULL
);

CREATE POLICY order_files_bw_reg_owner_payment_gateway_select
ON public.order_files
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'registered'
  AND deleted_at IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'bw_print'
      AND submission_record.order_type = 'registered'
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status = 'payment_pending'
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

CREATE POLICY file_analyses_bw_reg_owner_payment_gateway_select
ON public.file_analyses
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND service_code = 'bw_print'
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'registered'
      AND file_record.deleted_at IS NULL
      AND submission_record.service_code = 'bw_print'
      AND submission_record.order_type = 'registered'
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status = 'payment_pending'
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

CREATE POLICY file_page_analyses_bw_reg_owner_payment_gateway_select
ON public.file_page_analyses
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record
      ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE analysis_record.id = file_page_analyses.file_analysis_id
      AND analysis_record.service_code = 'bw_print'
      AND file_record.storage_scope = 'registered'
      AND file_record.deleted_at IS NULL
      AND submission_record.service_code = 'bw_print'
      AND submission_record.order_type = 'registered'
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status = 'payment_pending'
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

COMMIT;
