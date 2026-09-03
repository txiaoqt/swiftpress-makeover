BEGIN;

SET ROLE postgres;

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_bw_snapshot_production_counts(p_snapshot jsonb)
RETURNS TABLE(
  source_pages integer,
  printable_pages integer,
  blank_pages integer,
  physical_black_coverage_pct numeric
)
LANGUAGE plpgsql
IMMUTABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_black numeric;
  v_page_count integer;
  v_invalid integer;
BEGIN
  IF pg_catalog.jsonb_typeof(p_snapshot) IS DISTINCT FROM 'object'
     OR p_snapshot->>'version' IS DISTINCT FROM '4'
     OR p_snapshot->>'service_code' IS DISTINCT FROM 'bw_print'
     OR p_snapshot->>'algorithm_version' IS DISTINCT FROM 'bw-printable-visual-v8'
     OR pg_catalog.jsonb_typeof(p_snapshot->'total_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'copies') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(p_snapshot->'files') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array'
     OR pg_catalog.jsonb_typeof(p_snapshot->'finishing_items') IS DISTINCT FROM 'array' THEN
    RETURN;
  END IF;

  v_source := (p_snapshot->>'total_pages_per_copy')::integer;
  IF v_source <= 0 OR (p_snapshot->>'copies')::integer <= 0
     OR pg_catalog.jsonb_array_length(p_snapshot->'files') <= 0 THEN
    RETURN;
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    pg_catalog.count(*) FILTER (
      WHERE page.value->'analysis_payload'->>'is_blank' = 'false'
    )::integer,
    pg_catalog.count(*) FILTER (
      WHERE page.value->'analysis_payload'->>'is_blank' = 'true'
    )::integer,
    COALESCE(pg_catalog.sum(
      CASE WHEN page.value->'analysis_payload'->>'is_blank' = 'false'
        THEN (page.value->>'black_coverage_pct')::numeric ELSE 0 END
    ), 0),
    pg_catalog.count(*) FILTER (
      WHERE pg_catalog.jsonb_typeof(page.value) IS DISTINCT FROM 'object'
         OR pg_catalog.jsonb_typeof(page.value->'page_number') IS DISTINCT FROM 'number'
         OR (page.value->>'page_number')::integer <= 0
         OR page.value->>'file_id' IS NULL
         OR pg_catalog.jsonb_typeof(page.value->'black_coverage_pct') IS DISTINCT FROM 'number'
         OR (page.value->>'black_coverage_pct')::numeric NOT BETWEEN 0 AND 100
         OR pg_catalog.jsonb_typeof(page.value->'analysis_payload') IS DISTINCT FROM 'object'
         OR page.value->'analysis_payload'->>'algorithm_version'
              IS DISTINCT FROM 'bw-printable-visual-v8'
         OR pg_catalog.jsonb_typeof(page.value->'analysis_payload'->'is_blank')
              IS DISTINCT FROM 'boolean'
         OR (
           page.value->'analysis_payload'->>'is_blank' = 'true'
           AND (
             page.value->>'tier_code' IS DISTINCT FROM 'bw_blank'
             OR (page.value->>'black_coverage_pct')::numeric <> 0
           )
         )
         OR (
           page.value->'analysis_payload'->>'is_blank' = 'false'
           AND page.value->>'tier_code' = 'bw_blank'
         )
    )::integer
  INTO v_page_count, v_printable, v_blank, v_black, v_invalid
  FROM pg_catalog.jsonb_array_elements(p_snapshot->'page_analyses') AS page(value);

  IF v_page_count <> v_source OR v_invalid <> 0
     OR v_printable + v_blank <> v_source THEN
    RETURN;
  END IF;

  RETURN QUERY SELECT v_source, v_printable, v_blank, v_black;
END;
$function$;

CREATE OR REPLACE FUNCTION public.release_bw_print_order(
  p_order_id uuid,
  p_token text,
  p_verification_method public.verification_method
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token public.claim_tokens%ROWTYPE;
  v_release_id bigint;
  v_rule record;
  v_required numeric(14,4);
  v_before numeric(14,4);
  v_after numeric(14,4);
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_has_paper boolean := false;
  v_has_toner boolean := false;
  v_has_finishing boolean := false;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_black numeric;
  v_divisor numeric;
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9]{6,8}$' OR p_verification_method IS NULL THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN
    RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE = '42501';
  END IF;
  IF v_order.status <> 'ready_for_claiming' OR v_order.service_code <> 'bw_print'
     OR NOT EXISTS (SELECT 1 FROM public.payments WHERE order_id = p_order_id AND status = 'successful') THEN
    RAISE EXCEPTION 'SwiftPress B&W order is not ready for release' USING ERRCODE = '55000';
  END IF;

  SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
    counts.physical_black_coverage_pct
  INTO v_source, v_printable, v_blank, v_black
  FROM public.swiftpress_bw_snapshot_production_counts(v_order.pricing_snapshot) AS counts;
  IF v_printable IS NULL OR v_printable <= 0
     OR v_source IS DISTINCT FROM v_order.total_pages
     OR v_order.pricing_snapshot->>'copies' IS DISTINCT FROM v_order.quantity::text THEN
    RAISE EXCEPTION 'SwiftPress B&W production snapshot is unavailable' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_token
  FROM public.claim_tokens
  WHERE order_id = p_order_id AND status = 'active'
  FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token, v_token.token_hash) <> v_token.token_hash THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE = '28000';
  END IF;

  INSERT INTO public.release_records(
    order_id, branch_id, action_type, verification_method, performed_by,
    order_reference_snapshot, customer_display_name_snapshot, order_type_snapshot,
    token_fingerprint, metadata, occurred_at
  ) VALUES (
    p_order_id, v_order.branch_id, 'order_released', p_verification_method,
    public.current_profile_id(), v_order.order_reference,
    v_order.customer_display_name_snapshot, v_order.order_type,
    v_token.token_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', 'bw_print', 'source_pages', v_source,
      'printable_pages', v_printable, 'blank_pages_skipped', v_blank
    ),
    v_now
  ) RETURNING id INTO v_release_id;

  FOR v_rule IN
    SELECT usage_record.*, inventory_record.code
    FROM public.inventory_usage_rules AS usage_record
    JOIN public.inventory_items AS inventory_record
      ON inventory_record.id = usage_record.inventory_item_id
    WHERE usage_record.service_code = 'bw_print'
      AND usage_record.is_active AND inventory_record.is_active
      AND (usage_record.paper_size IS NULL OR usage_record.paper_size = v_order.paper_size)
      AND (
        usage_record.finishing_code IS NULL
        OR EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'finishing_items') AS item(value)
          WHERE item.value->>'finishing_code' = usage_record.finishing_code::text
        )
      )
    ORDER BY usage_record.inventory_item_id
  LOOP
    IF v_rule.code = 'black_toner_yield' THEN
      v_has_toner := true;
      v_divisor := (v_rule.formula_parameters->>'coverage_divisor_pct')::numeric;
      IF v_divisor IS NULL OR v_divisor <= 0 THEN
        RAISE EXCEPTION 'SwiftPress B&W toner inventory divisor is invalid' USING ERRCODE = '55000';
      END IF;
      v_required := pg_catalog.round(v_black / v_divisor * v_order.quantity, 4);
    ELSIF v_rule.finishing_code = 'staple' THEN
      v_has_finishing := true;
      v_required := v_order.quantity * v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code = 'lamination' THEN
      v_has_finishing := true;
      SELECT COALESCE(pg_catalog.sum(finishing.quantity), 0) * v_rule.quantity_per_unit
      INTO v_required
      FROM pg_catalog.jsonb_to_recordset(v_order.pricing_snapshot->'finishing_items') AS finishing(
        finishing_code text, target_file_id uuid, target_page_number integer, quantity integer
      )
      WHERE finishing.finishing_code = 'lamination'
        AND EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'page_analyses') AS page(value)
          WHERE page.value->>'file_id' = finishing.target_file_id::text
            AND (page.value->>'page_number')::integer = finishing.target_page_number
            AND page.value->'analysis_payload'->>'is_blank' = 'false'
        );
    ELSIF v_rule.consumption_basis = 'per_printed_page' THEN
      v_has_paper := true;
      v_required := v_printable * v_order.quantity * v_rule.quantity_per_unit;
    ELSE
      RAISE EXCEPTION 'SwiftPress B&W inventory rule is unsupported' USING ERRCODE = '55000';
    END IF;

    IF v_required IS NULL OR v_required < 0 THEN
      RAISE EXCEPTION 'SwiftPress B&W inventory requirement is invalid' USING ERRCODE = '55000';
    END IF;
    IF v_required = 0 THEN CONTINUE; END IF;

    SELECT quantity_on_hand INTO v_before
    FROM public.branch_inventory
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id
    FOR UPDATE;
    IF NOT FOUND OR v_before < v_required THEN
      RAISE EXCEPTION 'Insufficient SwiftPress inventory for %', v_rule.code USING ERRCODE = '23514';
    END IF;

    v_after := v_before - v_required;
    UPDATE public.branch_inventory
    SET quantity_on_hand = v_after
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id;

    INSERT INTO public.inventory_transactions(
      branch_id, inventory_item_id, order_id, release_record_id,
      transaction_type, quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key, reason, metadata
    ) VALUES (
      v_order.branch_id, v_rule.inventory_item_id, p_order_id, v_release_id,
      'automatic_deduction', -v_required, v_before, v_after,
      public.current_profile_id(),
      'release:' || p_order_id::text || ':inventory:' || v_rule.inventory_item_id::text,
      'B&W Print order release',
      pg_catalog.jsonb_build_object(
        'usage_rule_id', v_rule.id, 'is_provisional', v_rule.is_provisional,
        'source_pages', v_source, 'printable_pages', v_printable,
        'blank_pages_skipped', v_blank
      )
    );
  END LOOP;

  IF NOT v_has_paper OR NOT v_has_toner OR (
    EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'finishing_items') AS item(value)
      WHERE item.value->>'finishing_code' IN ('staple', 'lamination')
    ) AND NOT v_has_finishing
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W inventory configuration is unavailable' USING ERRCODE = '55000';
  END IF;

  UPDATE public.orders SET status = 'completed', completed_at = v_now WHERE id = p_order_id;
  UPDATE public.claim_tokens
  SET status = 'invalidated', encrypted_token = NULL, invalidated_at = v_now,
      invalidation_reason = 'order_completed', invalidated_by = public.current_profile_id()
  WHERE id = v_token.id AND status = 'active';
  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
  ) VALUES (
    p_order_id, 'ready_for_claiming', 'completed', 'admin',
    public.current_profile_id(), 'Order securely released', v_now
  );
  UPDATE public.order_files
  SET retention_delete_at = v_now + pg_catalog.make_interval(days => 30)
  WHERE order_id = p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id, order_id, type, title, body, data)
  VALUES (
    v_order.customer_id, p_order_id, 'completed', 'Order claimed',
    'Your B&W Print order was released successfully.',
    pg_catalog.jsonb_build_object('order_reference', v_order.order_reference)
  );
  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id, 'status', 'completed', 'release_record_id', v_release_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_bw_snapshot_production_counts(jsonb)
FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.enforce_bw_printable_output()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_black numeric;
BEGIN
  IF TG_TABLE_NAME = 'order_submissions' THEN
    IF NEW.service_code <> 'bw_print' OR NEW.status <> 'payment_pending' THEN RETURN NEW; END IF;
    v_submission := NEW;
    v_snapshot := NEW.calculation_snapshot;
  ELSIF TG_TABLE_NAME = 'payments' THEN
    IF pg_catalog.current_setting('request.jwt.claims', true) IS NULL THEN RETURN NEW; END IF;
    SELECT * INTO v_submission FROM public.order_submissions WHERE id = NEW.submission_id;
    IF NOT FOUND OR v_submission.service_code <> 'bw_print' THEN RETURN NEW; END IF;
    v_snapshot := v_submission.calculation_snapshot;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF pg_catalog.current_setting('request.jwt.claims', true) IS NULL
       OR NEW.service_code <> 'bw_print' THEN RETURN NEW; END IF;
    SELECT * INTO v_submission FROM public.order_submissions WHERE id = NEW.submission_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'SwiftPress B&W locked submission is unavailable' USING ERRCODE = '55000';
    END IF;
    v_snapshot := NEW.pricing_snapshot;
  ELSE
    RAISE EXCEPTION 'SwiftPress B&W printable-output guard is misconfigured' USING ERRCODE = '55000';
  END IF;

  SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
    counts.physical_black_coverage_pct
  INTO v_source, v_printable, v_blank, v_black
  FROM public.swiftpress_bw_snapshot_production_counts(v_snapshot) AS counts;

  IF v_printable IS NULL OR v_printable <= 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W production snapshot is invalid or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  IF v_submission.configuration_locked_at IS NULL
     OR v_submission.total_pages IS DISTINCT FROM v_source
     OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
     OR v_snapshot->>'locked_at' IS NULL
     OR v_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text THEN
    RAISE EXCEPTION 'SwiftPress B&W locked production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME = 'payments' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR NEW.amount IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress B&W payment snapshot is inconsistent' USING ERRCODE = '55000';
    END IF;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF NEW.total_pages IS DISTINCT FROM v_source
       OR NEW.quantity IS DISTINCT FROM v_submission.quantity
       OR NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR NEW.total_amount IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress B&W order snapshot is inconsistent' USING ERRCODE = '55000';
    END IF;
  ELSE
    NEW.calculation_snapshot := NEW.calculation_snapshot || pg_catalog.jsonb_build_object(
      'source_pages_per_copy', v_source,
      'printable_pages_per_copy', v_printable,
      'blank_pages_skipped_per_copy', v_blank
    );
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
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
  v_finishing integer := 0;
  v_source integer;
  v_production integer;
  v_blank integer;
  v_black numeric;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id;
  IF NOT FOUND OR v_order.queue_lane <> 'standard' THEN RETURN NULL; END IF;

  IF v_order.service_code = 'bw_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.physical_black_coverage_pct
    INTO v_source, v_production, v_blank, v_black
    FROM public.swiftpress_bw_snapshot_production_counts(v_order.pricing_snapshot) AS counts;
    IF v_production IS NULL OR v_production <= 0
       OR v_source IS DISTINCT FROM v_order.total_pages
       OR v_order.pricing_snapshot->>'copies' IS DISTINCT FROM v_order.quantity::text THEN
      RETURN NULL;
    END IF;
  ELSE
    v_production := v_order.total_pages;
  END IF;

  SELECT maximum_duration_seconds INTO v_setup
  FROM public.etc_baselines
  WHERE is_active AND baseline_type = 'service_setup'
    AND service_code = v_order.service_code AND queue_lane = 'standard'
    AND calculation_mode = 'queue_based' AND calculation_basis = 'per_order'
    AND (branch_id = v_order.branch_id OR branch_id IS NULL)
  ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;

  SELECT maximum_duration_seconds INTO v_unit
  FROM public.etc_baselines
  WHERE is_active AND baseline_type = 'service_per_page'
    AND service_code = v_order.service_code AND queue_lane = 'standard'
    AND calculation_mode = 'queue_based'
    AND calculation_basis IN ('per_page', 'per_piece')
    AND (branch_id = v_order.branch_id OR branch_id IS NULL)
  ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;

  IF v_setup IS NULL OR v_unit IS NULL OR v_production IS NULL THEN RETURN NULL; END IF;

  IF v_order.service_code = 'bw_print' THEN
    SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis
      WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
      WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds * CASE
        WHEN finishing_record.finishing_code = 'lamination' AND EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'page_analyses') AS page(value)
          WHERE page.value->>'file_id' = finishing_record.target_file_id
            AND (page.value->>'page_number')::integer = finishing_record.target_page_number
            AND page.value->'analysis_payload'->>'is_blank' = 'false'
        ) THEN finishing_record.quantity
        WHEN finishing_record.finishing_code <> 'lamination' THEN finishing_record.quantity
        ELSE 0
      END
      ELSE 0 END), 0)::integer
    INTO v_finishing
    FROM pg_catalog.jsonb_to_recordset(v_order.pricing_snapshot->'finishing_items') AS finishing_record(
      finishing_code text, target_file_id text, target_page_number integer, quantity integer
    )
    JOIN LATERAL (
      SELECT * FROM public.etc_baselines
      WHERE is_active AND baseline_type = 'finishing'
        AND finishing_code::text = finishing_record.finishing_code
        AND queue_lane = 'standard' AND calculation_mode = 'queue_based'
        AND (branch_id = v_order.branch_id OR branch_id IS NULL)
      ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1
    ) AS baseline_record ON true;
  ELSE
    SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis
      WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
      WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds * finishing_record.quantity
      ELSE 0 END), 0)::integer
    INTO v_finishing
    FROM public.submission_finishing_items AS finishing_record
    JOIN LATERAL (
      SELECT * FROM public.etc_baselines
      WHERE is_active AND baseline_type = 'finishing'
        AND finishing_code = finishing_record.finishing_code
        AND queue_lane = 'standard' AND calculation_mode = 'queue_based'
        AND (branch_id = v_order.branch_id OR branch_id IS NULL)
      ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1
    ) AS baseline_record ON true
    WHERE finishing_record.submission_id = v_order.submission_id;
  END IF;

  RETURN v_setup + (v_unit * v_production * v_order.quantity) + v_finishing;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_branch_bw_print_queue()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE = '42501';
  END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', order_record.id, 'order_reference', order_record.order_reference,
    'customer_name', order_record.customer_display_name_snapshot,
    'status', order_record.status, 'quantity', order_record.quantity,
    'total_pages', order_record.total_pages,
    'printable_pages', CASE WHEN counts.source_pages = order_record.total_pages THEN counts.printable_pages ELSE NULL END,
    'blank_pages', CASE WHEN counts.source_pages = order_record.total_pages THEN counts.blank_pages ELSE NULL END,
    'paper_size', order_record.paper_size, 'position', queue_record.position,
    'earliest_ready_at', estimate_record.earliest_ready_at
  ) ORDER BY CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,
    queue_record.position NULLS FIRST), '[]'::jsonb)
  INTO v_result
  FROM public.orders AS order_record
  LEFT JOIN public.queue_entries AS queue_record
    ON queue_record.order_id = order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  LEFT JOIN LATERAL public.swiftpress_bw_snapshot_production_counts(order_record.pricing_snapshot) AS counts ON true
  WHERE order_record.branch_id = v_branch_id AND order_record.service_code = 'bw_print'
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN ('confirmed', 'processing', 'ready_for_claiming');
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(
  p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text,
  p_amount_centavos bigint, p_paid_at timestamptz, p_event_id text, p_livemode boolean
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order_id uuid;
  v_order_reference text;
  v_queue_position integer;
  v_customer_name text;
  v_service_name text;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_black numeric;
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

  SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF v_payment.status = 'successful' THEN
    SELECT id, order_reference INTO v_order_id, v_order_reference
    FROM public.orders WHERE id = v_payment.order_id;
    RETURN pg_catalog.jsonb_build_object(
      'payment_id', v_payment.id, 'order_id', v_order_id,
      'order_reference', v_order_reference, 'status', 'successful',
      'already_finalized', true
    );
  END IF;
  IF v_payment.status <> 'pending' OR v_payment.method <> 'gcash_online'
     OR v_payment.provider <> 'paymongo'
     OR v_payment.provider_reference <> p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions WHERE id = v_payment.submission_id FOR UPDATE;
  IF NOT FOUND OR v_submission.order_type <> 'registered'
     OR v_submission.guest_session_id IS NOT NULL
     OR v_submission.service_code NOT IN ('book_binding', 'bw_print', 'colored_print')
     OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount <> v_payment.amount
     OR (v_submission.total_amount * 100)::bigint <> p_amount_centavos
     OR v_submission.branch_id <> v_payment.branch_id
     OR v_submission.calculation_snapshot->>'locked_total_amount'
       IS DISTINCT FROM v_submission.total_amount::text THEN
    RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment'
      USING ERRCODE = '55000';
  END IF;

  IF v_submission.service_code = 'bw_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.physical_black_coverage_pct
    INTO v_source, v_printable, v_blank, v_black
    FROM public.swiftpress_bw_snapshot_production_counts(
      v_submission.calculation_snapshot
    ) AS counts;
    IF v_printable IS NULL OR v_printable <= 0
       OR v_source IS DISTINCT FROM v_submission.total_pages
       OR v_submission.calculation_snapshot->>'copies'
            IS DISTINCT FROM v_submission.quantity::text
       OR v_submission.calculation_snapshot->>'locked_at' IS NULL THEN
      RAISE EXCEPTION 'SwiftPress B&W production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'colored_print' THEN
    v_snapshot := v_submission.calculation_snapshot;
    IF pg_catalog.jsonb_typeof(v_snapshot) IS DISTINCT FROM 'object'
       OR v_snapshot->>'version' IS DISTINCT FROM '5'
       OR v_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
       OR v_snapshot->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
       OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
       OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
       OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
       OR v_snapshot->>'paper_stock_display_name' IS NULL
       OR v_snapshot->>'locked_at' IS NULL
       OR pg_catalog.jsonb_typeof(v_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
    v_source := (v_snapshot->>'source_pages_per_copy')::integer;
    v_printable := (v_snapshot->>'printable_pages_per_copy')::integer;
    v_blank := (v_snapshot->>'blank_pages_skipped_per_copy')::integer;
    v_mono := (v_snapshot->>'monochrome_pages_per_copy')::integer;
    v_color := (v_snapshot->>'actual_color_pages_per_copy')::integer;
    IF v_source <= 0 OR v_printable <= 0 OR v_blank < 0 OR v_mono < 0 OR v_color < 0
       OR v_source <> v_printable + v_blank OR v_printable <> v_mono + v_color
       OR v_submission.total_pages IS DISTINCT FROM v_source THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT full_name INTO v_customer_name FROM public.profiles
  WHERE id = v_submission.customer_id AND role = 'customer' AND is_active;
  SELECT display_name INTO v_service_name FROM public.services
  WHERE code = v_submission.service_code;
  IF v_customer_name IS NULL OR v_service_name IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_order_id := pg_catalog.gen_random_uuid();
  v_order_reference := 'ORD-' || pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYY')
    || '-' || pg_catalog.upper(pg_catalog.substr(
      pg_catalog.replace(v_order_id::text, '-', ''), 1, 8
    ));
  INSERT INTO public.orders(
    id, order_reference, submission_id, branch_id, customer_id, service_code,
    order_type, status, queue_lane, quantity, paper_size, total_pages,
    total_amount, uses_provisional_configuration, customer_display_name_snapshot,
    service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at
  ) VALUES (
    v_order_id, v_order_reference, v_submission.id, v_submission.branch_id,
    v_submission.customer_id, v_submission.service_code, 'registered', 'confirmed',
    'standard', v_submission.quantity, v_submission.paper_size,
    v_submission.total_pages, v_submission.total_amount,
    v_submission.uses_provisional_configuration, v_customer_name, v_service_name,
    v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
      'cost_items', (
        SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
        FROM public.submission_cost_items AS item
        WHERE item.submission_id = v_submission.id
      )
    ), p_paid_at, p_paid_at
  );
  UPDATE public.order_files SET order_id = v_order_id
  WHERE submission_id = v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, reason, changed_at
  ) VALUES (
    v_order_id, NULL, 'confirmed', 'payment_gateway',
    'Authoritative PayMongo payment confirmation', p_paid_at
  );
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':standard', 0)
  );
  SELECT COALESCE(pg_catalog.max(position), 0) + 1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id = v_submission.branch_id
    AND queue_lane = 'standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
  VALUES (v_order_id, v_submission.branch_id, 'standard', v_queue_position, p_paid_at);
  UPDATE public.payments
  SET status = 'successful', order_id = v_order_id, paid_at = p_paid_at,
      metadata = metadata || pg_catalog.jsonb_build_object(
        'provider_payment_id', p_provider_payment_id,
        'provider_event_id', p_event_id, 'livemode', p_livemode,
        'verified_at', pg_catalog.clock_timestamp()
      )
  WHERE id = v_payment.id;
  UPDATE public.order_submissions SET status = 'converted' WHERE id = v_submission.id;
  INSERT INTO public.notifications(customer_id, order_id, type, title, body, data)
  VALUES (
    v_submission.customer_id, v_order_id, 'confirmed', 'Order confirmed',
    pg_catalog.format(
      'Your %s order has been paid and added to the Standard queue.', v_service_name
    ),
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id, 'order_id', v_order_id,
    'order_reference', v_order_reference, 'status', 'successful',
    'already_finalized', false
  );
END;
$function$;

SET ROLE postgres;

REVOKE SELECT
ON TABLE
  public.order_submissions,
  public.order_files,
  public.file_analyses,
  public.file_page_analyses
FROM service_role;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner FROM postgres
GRANTED BY postgres;

RESET ROLE;

COMMIT;
