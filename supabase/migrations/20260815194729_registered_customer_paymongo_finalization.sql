BEGIN;

-- ============================================================
-- SWIFTPRESS
-- PayMongo payment attempts, verified payment finalization,
-- Confirmed Registered order creation, Standard enqueueing,
-- initial estimate, history, and notification.
-- ============================================================

INSERT INTO public.etc_baselines (
  baseline_code, baseline_type, service_code, queue_lane,
  calculation_mode, calculation_basis,
  minimum_duration_seconds, maximum_duration_seconds,
  is_provisional
)
VALUES
  (
    'book_binding_setup_default', 'service_setup', 'book_binding',
    'standard', 'queue_based', 'per_order', 900, 900, true
  ),
  (
    'book_binding_per_page_default', 'service_per_page', 'book_binding',
    'standard', 'queue_based', 'per_page', 5, 5, true
  )
ON CONFLICT DO NOTHING;

CREATE FUNCTION public.swiftpress_is_service_role_request()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    NULLIF(pg_catalog.current_setting('request.jwt.claim.role', true), ''),
    ''
  ) = 'service_role';
$function$;

GRANT USAGE ON TYPE
  public.payment_method, public.payment_status,
  public.order_status, public.queue_lane, public.estimate_mode,
  public.estimate_status, public.status_change_actor,
  public.notification_type, public.etc_baseline_type
TO swiftpress_function_owner;

GRANT SELECT (id, full_name, role, branch_id, is_active)
ON public.profiles TO swiftpress_function_owner;

GRANT SELECT (id, queue_paused)
ON public.branches TO swiftpress_function_owner;

GRANT SELECT (
  id, baseline_code, branch_id, baseline_type, service_code,
  queue_lane, calculation_mode, calculation_basis,
  minimum_duration_seconds, maximum_duration_seconds,
  is_active, is_provisional
)
ON public.etc_baselines TO swiftpress_function_owner;

GRANT SELECT, INSERT, UPDATE
ON public.payments TO swiftpress_function_owner;

GRANT SELECT, INSERT
ON public.orders TO swiftpress_function_owner;

GRANT UPDATE (order_id)
ON public.order_files TO swiftpress_function_owner;

GRANT SELECT, INSERT, UPDATE
ON public.queue_entries TO swiftpress_function_owner;

GRANT SELECT, INSERT, UPDATE, DELETE
ON public.order_estimates TO swiftpress_function_owner;

GRANT SELECT, INSERT
ON public.order_status_history TO swiftpress_function_owner;

GRANT SELECT, INSERT
ON public.notifications TO swiftpress_function_owner;

GRANT USAGE, SELECT
ON SEQUENCE public.order_status_history_id_seq
TO swiftpress_function_owner;

ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.queue_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_estimates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- The SECURITY DEFINER owner remains subject to RLS. Customer
-- operations are ownership-scoped; gateway finalization is admitted
-- only when PostgREST supplied the service_role JWT claim.
CREATE POLICY order_submissions_gateway_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'registered'
);

CREATE POLICY order_submissions_gateway_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'registered'
  AND status = 'payment_pending'
  AND configuration_locked_at IS NOT NULL
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND order_type = 'registered'
  AND status = 'converted'
  AND configuration_locked_at IS NOT NULL
);

CREATE POLICY order_files_gateway_owner_select
ON public.order_files FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'registered'
);

CREATE POLICY order_files_gateway_owner_update
ON public.order_files FOR UPDATE TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'registered'
  AND order_id IS NULL
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'registered'
  AND order_id IS NOT NULL
);

CREATE POLICY submission_cost_items_gateway_owner_select
ON public.submission_cost_items FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
);

CREATE POLICY payments_lifecycle_owner_all
ON public.payments FOR ALL TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = payments.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND public.current_user_role() = 'customer'
  )
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  OR EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = payments.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY orders_lifecycle_owner_select
ON public.orders FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR (
    customer_id = public.current_profile_id()
    AND order_type = 'registered'
    AND public.current_user_role() = 'customer'
  )
  OR public.can_access_branch(branch_id)
);

CREATE POLICY orders_lifecycle_owner_insert
ON public.orders FOR INSERT TO swiftpress_function_owner
WITH CHECK (
  public.swiftpress_is_service_role_request()
);

CREATE POLICY queue_entries_lifecycle_owner_all
ON public.queue_entries FOR ALL TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR public.can_access_branch(branch_id)
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  OR public.can_access_branch(branch_id)
);

CREATE POLICY order_estimates_lifecycle_owner_all
ON public.order_estimates FOR ALL TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR public.can_access_branch(branch_id)
  OR EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_estimates.order_id
      AND order_record.customer_id = public.current_profile_id()
      AND public.current_user_role() = 'customer'
  )
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  OR public.can_access_branch(branch_id)
);

CREATE POLICY order_status_history_lifecycle_owner_select
ON public.order_status_history FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_status_history.order_id
      AND (
        (order_record.customer_id = public.current_profile_id()
         AND public.current_user_role() = 'customer')
        OR public.can_access_branch(order_record.branch_id)
      )
  )
);

CREATE POLICY order_status_history_lifecycle_owner_insert
ON public.order_status_history FOR INSERT TO swiftpress_function_owner
WITH CHECK (
  public.swiftpress_is_service_role_request()
  OR EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_status_history.order_id
      AND public.can_access_branch(order_record.branch_id)
  )
);

CREATE POLICY notifications_lifecycle_owner_select
ON public.notifications FOR SELECT TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  OR (
    customer_id = public.current_profile_id()
    AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY notifications_lifecycle_owner_insert
ON public.notifications FOR INSERT TO swiftpress_function_owner
WITH CHECK (
  public.swiftpress_is_service_role_request()
  OR (
    customer_id = public.current_profile_id()
    AND public.current_user_role() = 'customer'
  )
);

CREATE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
RETURNS integer
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_setup integer;
  v_unit integer;
BEGIN
  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id;

  IF NOT FOUND OR v_order.queue_lane <> 'standard' THEN
    RETURN NULL;
  END IF;

  SELECT baseline_record.maximum_duration_seconds
  INTO v_setup
  FROM public.etc_baselines AS baseline_record
  WHERE baseline_record.is_active = true
    AND baseline_record.baseline_type = 'service_setup'
    AND baseline_record.service_code = v_order.service_code
    AND baseline_record.queue_lane = 'standard'
    AND baseline_record.calculation_mode = 'queue_based'
    AND baseline_record.calculation_basis = 'per_order'
    AND (baseline_record.branch_id = v_order.branch_id OR baseline_record.branch_id IS NULL)
  ORDER BY (baseline_record.branch_id IS NOT NULL) DESC
  LIMIT 1;

  SELECT baseline_record.maximum_duration_seconds
  INTO v_unit
  FROM public.etc_baselines AS baseline_record
  WHERE baseline_record.is_active = true
    AND baseline_record.baseline_type = 'service_per_page'
    AND baseline_record.service_code = v_order.service_code
    AND baseline_record.queue_lane = 'standard'
    AND baseline_record.calculation_mode = 'queue_based'
    AND baseline_record.calculation_basis IN ('per_page', 'per_piece')
    AND (baseline_record.branch_id = v_order.branch_id OR baseline_record.branch_id IS NULL)
  ORDER BY (baseline_record.branch_id IS NOT NULL) DESC
  LIMIT 1;

  IF v_setup IS NULL OR v_unit IS NULL OR v_order.total_pages IS NULL THEN
    RETURN NULL;
  END IF;

  RETURN v_setup + (v_unit * v_order.total_pages * v_order.quantity);
END;
$function$;

CREATE FUNCTION public.swiftpress_recalculate_standard_estimates(p_branch_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_paused boolean;
  v_wait integer := 0;
  v_duration integer;
  v_entry record;
  v_processing_id uuid;
  v_processing_started_at timestamptz;
  v_processing_unknown boolean := false;
BEGIN
  SELECT queue_paused INTO v_paused
  FROM public.branches
  WHERE id = p_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT order_record.id, order_record.processing_started_at
  INTO v_processing_id, v_processing_started_at
  FROM public.orders AS order_record
  WHERE order_record.branch_id = p_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'processing'
  ORDER BY order_record.processing_started_at
  LIMIT 1;

  IF v_processing_id IS NOT NULL THEN
    v_duration := public.swiftpress_order_duration_seconds(v_processing_id);
    IF v_duration IS NULL THEN
      v_processing_unknown := true;
    ELSE
      v_wait := greatest(
        v_duration - extract(epoch FROM
          (pg_catalog.clock_timestamp() - v_processing_started_at))::integer,
        0
      );
    END IF;
  END IF;

  FOR v_entry IN
    SELECT queue_record.order_id, queue_record.position
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = p_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed'
    ORDER BY queue_record.position
  LOOP
    v_duration := public.swiftpress_order_duration_seconds(v_entry.order_id);

    IF v_paused OR v_duration IS NULL OR v_processing_unknown THEN
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        unavailable_reason, calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'unavailable',
        v_wait, COALESCE(v_duration, 0),
        CASE WHEN v_paused THEN 'branch_queue_paused' ELSE 'missing_etc_baseline' END,
        pg_catalog.jsonb_build_object('queue_position', v_entry.position),
        pg_catalog.clock_timestamp()
      )
      ON CONFLICT (order_id) DO UPDATE SET
        status = EXCLUDED.status,
        queue_wait_seconds = EXCLUDED.queue_wait_seconds,
        job_duration_seconds = EXCLUDED.job_duration_seconds,
        earliest_ready_at = NULL,
        latest_ready_at = NULL,
        unavailable_reason = EXCLUDED.unavailable_reason,
        calculation_snapshot = EXCLUDED.calculation_snapshot,
        calculated_at = EXCLUDED.calculated_at;
    ELSE
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        earliest_ready_at, latest_ready_at,
        calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'available',
        v_wait, v_duration,
        pg_catalog.clock_timestamp() + pg_catalog.make_interval(secs => v_wait + v_duration),
        pg_catalog.clock_timestamp() + pg_catalog.make_interval(secs => v_wait + v_duration),
        pg_catalog.jsonb_build_object(
          'queue_position', v_entry.position,
          'queue_wait_seconds', v_wait,
          'job_duration_seconds', v_duration
        ),
        pg_catalog.clock_timestamp()
      )
      ON CONFLICT (order_id) DO UPDATE SET
        status = EXCLUDED.status,
        queue_wait_seconds = EXCLUDED.queue_wait_seconds,
        job_duration_seconds = EXCLUDED.job_duration_seconds,
        earliest_ready_at = EXCLUDED.earliest_ready_at,
        latest_ready_at = EXCLUDED.latest_ready_at,
        unavailable_reason = NULL,
        calculation_snapshot = EXCLUDED.calculation_snapshot,
        calculated_at = EXCLUDED.calculated_at;

      v_wait := v_wait + v_duration;
    END IF;
  END LOOP;
END;
$function$;

CREATE FUNCTION public.get_or_create_registered_customer_paymongo_payment(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_submission public.order_submissions%ROWTYPE;
  v_payment public.payments%ROWTYPE;
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_customer_id
    AND guest_session_id IS NULL
    AND order_type = 'registered'
    AND service_code = 'book_binding';

  IF NOT FOUND OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount <= 0 THEN
    RAISE EXCEPTION 'SwiftPress submission is not eligible for payment'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_payment
  FROM public.payments
  WHERE submission_id = p_submission_id
    AND method = 'gcash_online'
    AND status = 'pending'
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.payments (
      submission_id, branch_id, method, amount, provider,
      idempotency_key, metadata
    ) VALUES (
      p_submission_id, v_submission.branch_id, 'gcash_online',
      v_submission.total_amount, 'paymongo',
      'paymongo-checkout:' || p_submission_id::text || ':' ||
        pg_catalog.gen_random_uuid()::text,
      pg_catalog.jsonb_build_object('provider_api_version', 'v2')
    ) RETURNING * INTO v_payment;
  ELSIF v_payment.amount <> v_submission.total_amount
        OR v_payment.branch_id <> v_submission.branch_id
        OR v_payment.provider <> 'paymongo' THEN
    RAISE EXCEPTION 'SwiftPress pending payment is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id,
    'submission_id', v_payment.submission_id,
    'amount', v_payment.amount,
    'amount_centavos', (v_payment.amount * 100)::bigint,
    'currency', 'PHP',
    'provider', v_payment.provider,
    'provider_reference', v_payment.provider_reference,
    'idempotency_key', v_payment.idempotency_key,
    'checkout_url', v_payment.metadata ->> 'checkout_url'
  );
END;
$function$;

CREATE FUNCTION public.attach_registered_customer_paymongo_checkout(
  p_payment_id uuid,
  p_checkout_session_id text,
  p_checkout_url text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_checkout_url !~ '^https://checkout[.]paymongo[.]com/' THEN
    RAISE EXCEPTION 'SwiftPress received an invalid PayMongo checkout response'
      USING ERRCODE = '22023';
  END IF;

  SELECT payment_record.* INTO v_payment
  FROM public.payments AS payment_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = payment_record.submission_id
  WHERE payment_record.id = p_payment_id
    AND payment_record.status = 'pending'
    AND payment_record.method = 'gcash_online'
    AND payment_record.provider = 'paymongo'
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.status = 'payment_pending'
  FOR UPDATE OF payment_record;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_payment.provider_reference IS NOT NULL
     AND v_payment.provider_reference <> p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress payment attempt already has a checkout session'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.payments
  SET provider_reference = p_checkout_session_id,
      metadata = metadata || pg_catalog.jsonb_build_object(
        'checkout_url', p_checkout_url,
        'checkout_attached_at', pg_catalog.clock_timestamp()
      )
  WHERE id = p_payment_id
  RETURNING * INTO v_payment;

  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id,
    'provider_reference', v_payment.provider_reference,
    'checkout_url', v_payment.metadata ->> 'checkout_url'
  );
END;
$function$;

CREATE FUNCTION public.confirm_registered_customer_paymongo_payment(
  p_payment_id uuid,
  p_checkout_session_id text,
  p_provider_payment_id text,
  p_amount_centavos bigint,
  p_paid_at timestamptz,
  p_event_id text,
  p_livemode boolean
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order_id uuid;
  v_order_reference text;
  v_queue_position integer;
  v_customer_name text;
  v_service_name text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary'
      USING ERRCODE = '42501';
  END IF;

  IF p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos <= 0 OR p_paid_at IS NULL
     OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id) = '' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_payment
  FROM public.payments
  WHERE id = p_payment_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_payment.status = 'successful' THEN
    SELECT id, order_reference INTO v_order_id, v_order_reference
    FROM public.orders WHERE id = v_payment.order_id;
    RETURN pg_catalog.jsonb_build_object(
      'payment_id', v_payment.id,
      'order_id', v_order_id,
      'order_reference', v_order_reference,
      'status', 'successful',
      'already_finalized', true
    );
  END IF;

  IF v_payment.status <> 'pending'
     OR v_payment.method <> 'gcash_online'
     OR v_payment.provider <> 'paymongo'
     OR v_payment.provider_reference <> p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions
  WHERE id = v_payment.submission_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.order_type <> 'registered'
     OR v_submission.guest_session_id IS NOT NULL
     OR v_submission.service_code <> 'book_binding'
     OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount <> v_payment.amount
     OR (v_submission.total_amount * 100)::bigint <> p_amount_centavos
     OR v_submission.branch_id <> v_payment.branch_id THEN
    RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment'
      USING ERRCODE = '55000';
  END IF;

  SELECT profile_record.full_name INTO v_customer_name
  FROM public.profiles AS profile_record
  WHERE profile_record.id = v_submission.customer_id
    AND profile_record.role = 'customer'
    AND profile_record.is_active = true;

  SELECT service_record.display_name INTO v_service_name
  FROM public.services AS service_record
  WHERE service_record.code = v_submission.service_code;

  IF v_customer_name IS NULL OR v_service_name IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_order_id := pg_catalog.gen_random_uuid();
  v_order_reference := 'ORD-' || pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYY') || '-' ||
    pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(v_order_id::text, '-', ''), 1, 8));

  INSERT INTO public.orders (
    id, order_reference, submission_id, branch_id, customer_id,
    service_code, order_type, status, queue_lane, quantity,
    paper_size, total_pages, total_amount,
    uses_provisional_configuration, customer_display_name_snapshot,
    service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at
  ) VALUES (
    v_order_id, v_order_reference, v_submission.id, v_submission.branch_id,
    v_submission.customer_id, v_submission.service_code, 'registered',
    'confirmed', 'standard', v_submission.quantity,
    v_submission.paper_size, v_submission.total_pages, v_submission.total_amount,
    v_submission.uses_provisional_configuration, v_customer_name,
    v_service_name,
    v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
      'cost_items', (
        SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(cost_record) ORDER BY cost_record.id)
        FROM public.submission_cost_items AS cost_record
        WHERE cost_record.submission_id = v_submission.id
      )
    ),
    p_paid_at, p_paid_at
  );

  UPDATE public.order_files
  SET order_id = v_order_id
  WHERE submission_id = v_submission.id
    AND deleted_at IS NULL
    AND order_id IS NULL;

  INSERT INTO public.order_status_history (
    order_id, from_status, to_status, actor_type, reason, changed_at
  ) VALUES (
    v_order_id, NULL, 'confirmed', 'payment_gateway',
    'Authoritative PayMongo payment confirmation', p_paid_at
  );

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':standard', 0)
  );

  SELECT COALESCE(pg_catalog.max(position), 0) + 1
  INTO v_queue_position
  FROM public.queue_entries
  WHERE branch_id = v_submission.branch_id
    AND queue_lane = 'standard'
    AND removed_at IS NULL;

  INSERT INTO public.queue_entries (
    order_id, branch_id, queue_lane, position, enqueued_at
  ) VALUES (
    v_order_id, v_submission.branch_id, 'standard', v_queue_position, p_paid_at
  );

  UPDATE public.payments
  SET status = 'successful',
      order_id = v_order_id,
      paid_at = p_paid_at,
      metadata = metadata || pg_catalog.jsonb_build_object(
        'provider_payment_id', p_provider_payment_id,
        'provider_event_id', p_event_id,
        'livemode', p_livemode,
        'verified_at', pg_catalog.clock_timestamp()
      )
  WHERE id = v_payment.id;

  UPDATE public.order_submissions
  SET status = 'converted'
  WHERE id = v_submission.id;

  INSERT INTO public.notifications (
    customer_id, order_id, type, title, body, data
  ) VALUES (
    v_submission.customer_id,
    v_order_id,
    'confirmed',
    'Order confirmed',
    'Your Book Binding order has been paid and added to the Standard queue.',
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );

  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);

  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id,
    'order_id', v_order_id,
    'order_reference', v_order_reference,
    'status', 'successful',
    'already_finalized', false
  );
END;
$function$;

CREATE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'submission_status', submission_record.status,
    'total_amount', submission_record.total_amount,
    'payment_id', payment_record.id,
    'payment_status', payment_record.status,
    'provider_reference', payment_record.provider_reference,
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'order_status', order_record.status
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  LEFT JOIN LATERAL (
    SELECT payment_candidate.*
    FROM public.payments AS payment_candidate
    WHERE payment_candidate.submission_id = submission_record.id
    ORDER BY payment_candidate.created_at DESC
    LIMIT 1
  ) AS payment_record ON true
  LEFT JOIN public.orders AS order_record
    ON order_record.id = payment_record.order_id
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered'
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status IN ('payment_pending', 'converted');

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress payment state is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION
  public.swiftpress_is_service_role_request(),
  public.swiftpress_order_duration_seconds(uuid),
  public.swiftpress_recalculate_standard_estimates(uuid),
  public.get_or_create_registered_customer_paymongo_payment(uuid),
  public.attach_registered_customer_paymongo_checkout(uuid, text, text),
  public.confirm_registered_customer_paymongo_payment(uuid, text, text, bigint, timestamptz, text, boolean),
  public.get_registered_customer_payment_state(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_or_create_registered_customer_paymongo_payment(uuid),
  public.attach_registered_customer_paymongo_checkout(uuid, text, text),
  public.get_registered_customer_payment_state(uuid)
TO authenticated;

GRANT EXECUTE ON FUNCTION
  public.confirm_registered_customer_paymongo_payment(uuid, text, text, bigint, timestamptz, text, boolean)
TO service_role;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.swiftpress_order_duration_seconds(uuid)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.swiftpress_is_service_role_request()
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.swiftpress_recalculate_standard_estimates(uuid)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_or_create_registered_customer_paymongo_payment(uuid)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.attach_registered_customer_paymongo_checkout(uuid, text, text)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.confirm_registered_customer_paymongo_payment(uuid, text, text, bigint, timestamptz, text, boolean)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_registered_customer_payment_state(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- The finalizer calls internal helpers after ownership transfer.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION
  public.swiftpress_order_duration_seconds(uuid),
  public.swiftpress_recalculate_standard_estimates(uuid)
TO swiftpress_function_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
