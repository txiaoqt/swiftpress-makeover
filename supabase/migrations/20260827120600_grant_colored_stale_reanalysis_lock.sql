BEGIN;

-- PostgreSQL requires UPDATE privilege for SELECT ... FOR UPDATE. Grant the
-- isolated analysis owner only the immutable identity column needed to lock
-- the customer-owned draft row before stale analysis rows are reconciled.
GRANT UPDATE (id)
ON TABLE public.order_submissions
TO swiftpress_file_analysis_owner;

CREATE POLICY order_submissions_stale_colored_analysis_owner_lock
ON public.order_submissions
FOR UPDATE
TO swiftpress_file_analysis_owner
USING (
  public.current_user_role() = 'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'::public.order_type
  AND guest_session_id IS NULL
  AND service_code = 'colored_print'
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() = 'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'::public.order_type
  AND guest_session_id IS NULL
  AND service_code = 'colored_print'
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
);

COMMIT;
