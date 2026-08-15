BEGIN;

CREATE POLICY order_submissions_registered_order_owner_customer_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
);

CREATE POLICY order_files_registered_order_owner_customer_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (
  storage_scope = 'registered'
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND submission_record.service_code = 'book_binding'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY file_analyses_registered_order_owner_customer_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  service_code = 'book_binding'
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'registered'
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND submission_record.service_code = 'book_binding'
      AND public.current_user_role() = 'customer'
  )
);

COMMIT;
