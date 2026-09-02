BEGIN;

SET ROLE postgres;

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.proceed_registered_customer_colored_print_submission(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_printable integer;
  v_locked_at timestamptz;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print'
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_cost_preview :=
    public.calculate_registered_customer_colored_print_cost(p_submission_id);

  v_printable := (v_cost_preview->>'printable_pages')::integer;
  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'colored_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_printable IS NULL
     OR v_printable <= 0
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print'
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

SET ROLE postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner FROM postgres
GRANTED BY postgres;

RESET ROLE;

COMMIT;
