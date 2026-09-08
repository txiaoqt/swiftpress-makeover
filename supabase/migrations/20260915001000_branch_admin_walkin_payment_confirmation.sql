BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;

CREATE POLICY order_submissions_branch_admin_walk_in_payment_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (
  order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
  AND public.is_branch_admin_for(branch_id)
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.submission_id = order_submissions.id
      AND order_record.branch_id = order_submissions.branch_id
      AND order_record.guest_session_id = order_submissions.guest_session_id
      AND order_record.order_type = 'walk_in'
  )
);

CREATE POLICY payments_branch_admin_walk_in_confirmation_update
ON public.payments FOR UPDATE TO swiftpress_registered_order_owner
USING (
  status = 'pending'
  AND method IN ('cash', 'gcash_counter')
  AND order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = payments.order_id
      AND order_record.submission_id = payments.submission_id
      AND order_record.branch_id = payments.branch_id
      AND order_record.order_type = 'walk_in'
      AND order_record.customer_id IS NULL
      AND order_record.guest_session_id IS NOT NULL
      AND order_record.status = 'pending'
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
      AND order_record.total_amount = payments.amount
      AND public.is_branch_admin_for(order_record.branch_id)
  )
)
WITH CHECK (
  status = 'successful'
  AND method IN ('cash', 'gcash_counter')
  AND paid_at IS NOT NULL
  AND failed_at IS NULL
  AND order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = payments.order_id
      AND order_record.submission_id = payments.submission_id
      AND order_record.branch_id = payments.branch_id
      AND order_record.order_type = 'walk_in'
      AND order_record.customer_id IS NULL
      AND order_record.guest_session_id IS NOT NULL
      AND order_record.status = 'pending'
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
      AND order_record.total_amount = payments.amount
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.confirm_branch_admin_walk_in_payment(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_branch_id uuid;
  v_order public.orders%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_payment public.payments%ROWTYPE;
  v_payment_count integer;
  v_queue_position integer;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_profile_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR v_profile_id IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.branches AS branch_record
       WHERE branch_record.id = v_branch_id AND branch_record.is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress payment confirmation is unavailable'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_order
  FROM public.orders AS order_record
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = v_branch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment confirmation is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF v_order.order_type <> 'walk_in'
     OR v_order.guest_session_id IS NULL
     OR v_order.customer_id IS NOT NULL
     OR v_order.queue_lane <> 'standard'
     OR v_order.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print') THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  IF v_order.status = 'confirmed' THEN
    IF (SELECT pg_catalog.count(*) FROM public.payments AS payment_record
        WHERE payment_record.order_id = v_order.id
          AND payment_record.submission_id = v_order.submission_id
          AND payment_record.branch_id = v_order.branch_id
          AND payment_record.method IN ('cash', 'gcash_counter')
          AND payment_record.status = 'successful'
          AND payment_record.amount = v_order.total_amount
          AND payment_record.paid_at = v_order.confirmed_at) <> 1
       OR (SELECT pg_catalog.count(*) FROM public.queue_entries AS queue_record
           WHERE queue_record.order_id = v_order.id
             AND queue_record.branch_id = v_order.branch_id
             AND queue_record.queue_lane = 'standard'
             AND queue_record.removed_at IS NULL
             AND queue_record.enqueued_at = v_order.confirmed_at) <> 1
       OR (SELECT pg_catalog.count(*) FROM public.order_status_history AS history_record
           WHERE history_record.order_id = v_order.id
             AND history_record.from_status = 'pending'
             AND history_record.to_status = 'confirmed'
             AND history_record.actor_type = 'admin'
             AND history_record.changed_by IS NOT NULL
             AND history_record.changed_at = v_order.confirmed_at) <> 1
       OR NOT EXISTS (
         SELECT 1 FROM public.order_estimates AS estimate_record
         WHERE estimate_record.order_id = v_order.id
           AND estimate_record.branch_id = v_order.branch_id
           AND estimate_record.queue_lane = 'standard'
       ) THEN
      RAISE EXCEPTION 'SwiftPress confirmed payment state is inconsistent'
        USING ERRCODE = '55000';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.status,
      'payment_status', 'successful',
      'already_confirmed', true
    );
  END IF;

  IF v_order.status <> 'pending' THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = v_order.submission_id;

  IF NOT FOUND
     OR v_submission.branch_id IS DISTINCT FROM v_order.branch_id
     OR v_submission.service_code IS DISTINCT FROM v_order.service_code
     OR v_submission.order_type <> 'walk_in'
     OR v_submission.guest_session_id IS DISTINCT FROM v_order.guest_session_id
     OR v_submission.customer_id IS NOT NULL
     OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount IS DISTINCT FROM v_order.total_amount
     OR v_submission.quantity IS DISTINCT FROM v_order.quantity
     OR v_submission.paper_size IS DISTINCT FROM v_order.paper_size
     OR v_submission.total_pages IS DISTINCT FROM v_order.total_pages THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_payment_count
  FROM public.payments AS payment_record
  WHERE payment_record.order_id = v_order.id;

  IF v_payment_count <> 1 THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_payment
  FROM public.payments AS payment_record
  WHERE payment_record.order_id = v_order.id
    AND payment_record.submission_id = v_order.submission_id
    AND payment_record.branch_id = v_order.branch_id
    AND payment_record.method IN ('cash', 'gcash_counter')
    AND payment_record.status = 'pending'
    AND payment_record.amount = v_order.total_amount
    AND payment_record.paid_at IS NULL
    AND payment_record.failed_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = '55000';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
  );

  SELECT COALESCE(pg_catalog.max(queue_record.position), 0) + 1
  INTO v_queue_position
  FROM public.queue_entries AS queue_record
  WHERE queue_record.branch_id = v_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL;

  UPDATE public.payments
  SET status = 'successful', paid_at = v_now
  WHERE id = v_payment.id;

  UPDATE public.orders
  SET status = 'confirmed', confirmed_at = v_now
  WHERE id = v_order.id AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress order changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
  ) VALUES (
    v_order.id, 'pending', 'confirmed', 'admin', v_profile_id,
    'Branch Admin confirmed Walk-in payment', v_now
  );

  INSERT INTO public.queue_entries(
    order_id, branch_id, queue_lane, position, enqueued_at
  ) VALUES (
    v_order.id, v_branch_id, 'standard', v_queue_position, v_now
  );

  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);

  RETURN pg_catalog.jsonb_build_object(
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'order_status', 'confirmed',
    'payment_status', 'successful',
    'paid_at', v_now,
    'already_confirmed', false
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.confirm_branch_admin_walk_in_payment(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.confirm_branch_admin_walk_in_payment(uuid)
TO authenticated;

RESET ROLE;

REVOKE ADMIN OPTION FOR swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

NOTIFY pgrst, 'reload schema';

COMMIT;
