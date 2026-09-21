BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

-- R5 owns the complete Registered Colored V4/V5 trigger compatibility guard.
-- Existing trigger attachments continue to call this function.
CREATE OR REPLACE FUNCTION public.enforce_colored_printable_output()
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
  v_mono integer;
  v_scanned integer;
  v_color integer;
BEGIN
  IF TG_TABLE_NAME = 'order_submissions' THEN
    IF NEW.service_code <> 'colored_print' OR NEW.status <> 'payment_pending' THEN
      RETURN NEW;
    END IF;
    v_submission := NEW;
  ELSIF TG_TABLE_NAME = 'payments' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN
      RETURN NEW;
    END IF;
    SELECT * INTO v_submission
    FROM public.order_submissions
    WHERE id = NEW.submission_id;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL
       OR NEW.service_code <> 'colored_print' THEN
      RETURN NEW;
    END IF;
    SELECT * INTO v_submission
    FROM public.order_submissions
    WHERE id = NEW.submission_id;
  ELSE
    RAISE EXCEPTION 'SwiftPress Colored printable-output guard is misconfigured'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME <> 'order_submissions' AND NOT FOUND THEN
    RETURN NEW;
  END IF;
  IF v_submission.service_code <> 'colored_print' THEN RETURN NEW; END IF;

  v_snapshot := v_submission.calculation_snapshot;
  IF v_submission.configuration_locked_at IS NULL
     OR pg_catalog.jsonb_typeof(v_snapshot) IS DISTINCT FROM 'object'
     OR v_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
     OR (TG_TABLE_NAME = 'order_submissions' AND (
       v_snapshot->>'version' IS DISTINCT FROM '5'
       OR v_snapshot->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
     ))
     OR (TG_TABLE_NAME IN ('payments','orders') AND NOT (
       (v_snapshot->>'version' = '4'
        AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v4')
       OR (v_snapshot->>'version' = '5'
           AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
     ))
     OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
     OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
     OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
     OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
     OR v_snapshot->>'locked_at' IS NULL
     OR v_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text
     OR pg_catalog.jsonb_typeof(v_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
     OR pg_catalog.jsonb_typeof(v_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number'
     OR (v_snapshot->>'version' = '4' AND
         pg_catalog.jsonb_typeof(v_snapshot->'scanned_pages_per_copy') IS DISTINCT FROM 'number') THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;

  BEGIN
    v_source := (v_snapshot->>'source_pages_per_copy')::integer;
    v_printable := (v_snapshot->>'printable_pages_per_copy')::integer;
    v_blank := (v_snapshot->>'blank_pages_skipped_per_copy')::integer;
    v_mono := (v_snapshot->>'monochrome_pages_per_copy')::integer;
    v_scanned := CASE WHEN v_snapshot->>'version' = '4'
      THEN (v_snapshot->>'scanned_pages_per_copy')::integer ELSE 0 END;
    v_color := (v_snapshot->>'actual_color_pages_per_copy')::integer;
  EXCEPTION WHEN data_exception OR invalid_text_representation OR numeric_value_out_of_range THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END;

  IF v_printable <= 0
     OR v_source IS DISTINCT FROM v_submission.total_pages
     OR v_source <> v_printable + v_blank
     OR (v_snapshot->>'version' = '4'
         AND v_printable <> v_mono + v_scanned + v_color)
     OR (v_snapshot->>'version' = '5'
         AND (v_scanned <> 0 OR v_printable <> v_mono + v_color)) THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages,
    counts.monochrome_pages,counts.scanned_pages,counts.actual_color_pages
  INTO v_source,v_printable,v_blank,v_mono,v_scanned,v_color
  FROM public.swiftpress_colored_snapshot_production_counts(v_snapshot) AS counts;

  IF v_source IS NULL OR v_printable IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;
  IF v_printable <= 0
     OR v_source IS DISTINCT FROM v_submission.total_pages
     OR v_source <> v_printable + v_blank
     OR (v_snapshot->>'version' = '4'
         AND v_printable <> v_mono + v_scanned + v_color)
     OR (v_snapshot->>'version' = '5'
         AND (v_scanned <> 0 OR v_printable <> v_mono + v_color)) THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME = 'payments' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR NEW.amount IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress Colored payment snapshot is inconsistent'
        USING ERRCODE = '55000';
    END IF;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR NEW.total_pages IS DISTINCT FROM v_source
       OR NEW.total_amount IS DISTINCT FROM v_submission.total_amount
       OR NEW.quantity IS DISTINCT FROM v_submission.quantity
       OR NEW.paper_size IS DISTINCT FROM v_submission.paper_size THEN
      RAISE EXCEPTION 'SwiftPress Colored order snapshot is inconsistent'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_colored_printable_output()
FROM PUBLIC, anon, authenticated, service_role;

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
  v_lane public.queue_lane;
  v_customer_name text;
  v_service_name text;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_scanned integer;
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
     OR v_submission.service_code NOT IN ('book_binding', 'bw_print', 'colored_print', 'photo_print', 'tarpaulin_printing')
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
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.monochrome_pages, counts.scanned_pages, counts.actual_color_pages
    INTO v_source, v_printable, v_blank, v_mono, v_scanned, v_color
    FROM public.swiftpress_colored_snapshot_production_counts(v_snapshot) AS counts;
    IF v_printable IS NULL
       OR NOT (
         (v_snapshot->>'version' = '4'
          AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v4')
         OR (v_snapshot->>'version' = '5'
             AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
       )
       OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
       OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
       OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
       OR v_snapshot->>'paper_stock_display_name' IS NULL
       OR v_snapshot->>'locked_at' IS NULL
       OR v_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text
       OR (v_snapshot->>'total_amount')::numeric IS DISTINCT FROM v_submission.total_amount
       OR v_submission.total_pages IS DISTINCT FROM v_source
       OR (SELECT pg_catalog.count(*)
           FROM pg_catalog.jsonb_array_elements(v_snapshot->'files') AS snapshot_file(value))
            <> (SELECT pg_catalog.count(*)
                FROM public.order_files AS current_file
                WHERE current_file.submission_id = v_submission.id
                  AND current_file.deleted_at IS NULL)
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_array_elements(v_snapshot->'files') AS snapshot_file(value)
         LEFT JOIN public.order_files AS current_file
           ON current_file.id = (snapshot_file.value->>'file_id')::uuid
          AND current_file.submission_id = v_submission.id
          AND current_file.deleted_at IS NULL
         WHERE current_file.id IS NULL
            OR snapshot_file.value->>'canonical_sha256_hex'
                 IS DISTINCT FROM current_file.canonical_sha256_hex
            OR (snapshot_file.value->>'canonical_page_count')::integer
                 IS DISTINCT FROM current_file.page_count
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'tarpaulin_printing' THEN
    IF v_submission.calculation_snapshot->'files' IS DISTINCT FROM
       pg_catalog.jsonb_build_array(public.swiftpress_tarpaulin_source(v_submission.id))
       OR v_submission.calculation_snapshot->>'service_code' IS DISTINCT FROM 'tarpaulin_printing'
       OR v_submission.calculation_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_submission.calculation_snapshot->'tarpaulin_configuration'->>'quantity' IS DISTINCT FROM v_submission.quantity::text
       OR pg_catalog.jsonb_typeof(v_submission.calculation_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
       OR (SELECT pg_catalog.sum(line_amount) FROM public.submission_cost_items WHERE submission_id=v_submission.id) IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress Tarpaulin locked production snapshot is invalid' USING ERRCODE='55000';
    END IF;
  ELSIF v_submission.service_code = 'photo_print' THEN
    IF NOT public.swiftpress_photo_submission_ready_for_finalization(v_submission.id) THEN
      RAISE EXCEPTION 'SwiftPress Photo production snapshot is invalid'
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

  v_lane:=CASE WHEN v_submission.service_code='tarpaulin_printing' THEN 'tarpaulin'::public.queue_lane ELSE 'standard'::public.queue_lane END;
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
    v_lane, v_submission.quantity, v_submission.paper_size,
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
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':' || v_lane::text, 0)
  );
  SELECT COALESCE(pg_catalog.max(position), 0) + 1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id = v_submission.branch_id
    AND queue_lane = v_lane AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
  VALUES (v_order_id, v_submission.branch_id, v_lane, v_queue_position, p_paid_at);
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
      'Your %s order has been paid and added to the %s queue.', v_service_name, CASE WHEN v_lane='tarpaulin' THEN 'Tarpaulin' ELSE 'Standard' END
    ),
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );
  IF v_lane='tarpaulin' THEN
    PERFORM public.swiftpress_tarpaulin_refresh_estimate(v_order_id);
  ELSE
    PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id, 'order_id', v_order_id,
    'order_reference', v_order_reference, 'status', 'successful',
    'already_finalized', false
  );
END;
$function$;

REVOKE ALL ON FUNCTION
  public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
