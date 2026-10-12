-- MR-08 preserves final MR-02 snapshot validation and every other pg_proc attribute.
BEGIN;
CREATE TEMP TABLE mr08_proc_before ON COMMIT DROP AS SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE p.oid IN ('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
'public.attach_registered_customer_paymongo_checkout(uuid,text,text)'::regprocedure,
'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
'public.enforce_bw_printable_output()'::regprocedure,
'public.enforce_colored_printable_output()'::regprocedure,
'public.release_bw_print_order(uuid,text,verification_method)'::regprocedure,
'public.release_colored_print_order(uuid,text,verification_method)'::regprocedure,
'public.release_book_binding_order(uuid,text,verification_method)'::regprocedure,
'public.release_photo_print_order(uuid,text,verification_method)'::regprocedure,
'public.release_tarpaulin_order(uuid,text,verification_method)'::regprocedure,
'public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'::regprocedure,
'public.get_registered_customer_claim_token(uuid)'::regprocedure,
'public.get_guest_claim_credential_engine(uuid,uuid,uuid)'::regprocedure,
'public.match_branch_admin_claim_credential(text,uuid)'::regprocedure,
'public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure,
'public.swiftpress_recalculate_standard_estimates_at(uuid,timestamp with time zone)'::regprocedure,
'public.get_branch_standard_queue_schedule()'::regprocedure);
CREATE TEMP TABLE mr08_memberships_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure),chr(13),''))<>'da655a437ffd66d9d137af08a02a8760' THEN RAISE EXCEPTION 'Unexpected protected baseline: get_or_create_registered_customer_paymongo_payment(uuid)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_or_create_registered_customer_paymongo_payment(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE v_customer_id uuid; v_submission public.order_submissions%ROWTYPE; v_payment public.payments%ROWTYPE; v_service_name text; v_kind text; v_amount numeric; v_order public.orders%ROWTYPE;
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer_id AND guest_session_id IS NULL AND order_type='registered' AND service_code IN('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing') FOR UPDATE;
  IF NOT FOUND OR v_submission.status NOT IN ('payment_pending','converted') OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<=0 THEN RAISE EXCEPTION 'SwiftPress submission is not eligible for payment' USING ERRCODE='55000'; END IF;
  PERFORM public.swiftpress_mr08_assert_collectible(p_submission_id);
  SELECT * INTO v_order FROM public.orders WHERE submission_id=p_submission_id FOR UPDATE;
  IF v_submission.status='converted' THEN
    IF v_submission.payment_arrangement<>'installments' OR v_order.id IS NULL OR v_order.status='completed'
      OR public.swiftpress_order_financially_clear(v_order.id) THEN
      RAISE EXCEPTION 'SwiftPress balance is not collectible' USING ERRCODE='55000'; END IF;
    v_kind:='balance';
  ELSE v_kind:=CASE WHEN v_submission.payment_arrangement='installments' THEN 'deposit' ELSE 'full' END; END IF;
  v_amount:=public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,v_kind)/100.0;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code AND is_active;
  SELECT * INTO v_payment FROM public.payments WHERE submission_id=p_submission_id AND method='gcash_online' AND status='pending' AND installment_kind=v_kind AND NOT (metadata ? 'noncollectible_resolution_reference') ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN
    PERFORM public.swiftpress_mr08_assert_attempts_terminal(p_submission_id);
    INSERT INTO public.payments(submission_id,branch_id,method,amount,provider,idempotency_key,metadata,installment_kind,order_id) VALUES(p_submission_id,v_submission.branch_id,'gcash_online',v_amount,'paymongo','paymongo-checkout:'||p_submission_id::text||':'||pg_catalog.gen_random_uuid()::text,pg_catalog.jsonb_build_object('provider_api_version','v2'),v_kind,v_order.id) RETURNING * INTO v_payment;
  ELSIF v_payment.amount<>v_amount OR v_payment.branch_id<>v_submission.branch_id OR v_payment.provider<>'paymongo' THEN RAISE EXCEPTION 'SwiftPress pending payment is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'submission_id',v_payment.submission_id,'arrangement',v_submission.payment_arrangement,'installment_kind',v_kind,'service_code',v_submission.service_code,'service_display_name',v_service_name,'amount',v_payment.amount,'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,'checkout_url',v_payment.metadata->>'checkout_url');
END;$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.attach_registered_customer_paymongo_checkout(uuid,text,text)'::regprocedure),chr(13),''))<>'d39d0bd81306421a8d4e70cc9eb47457' THEN RAISE EXCEPTION 'Unexpected protected baseline: attach_registered_customer_paymongo_checkout(uuid,text,text)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.attach_registered_customer_paymongo_checkout(p_payment_id uuid, p_checkout_session_id text, p_checkout_url text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_checkout_session_id IS NULL OR p_checkout_url IS NULL OR p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_checkout_url !~ '^https://checkout[.]paymongo[.]com/' THEN
    RAISE EXCEPTION 'SwiftPress received an invalid PayMongo checkout response'
      USING ERRCODE = '22023';
  END IF;

  PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
  PERFORM public.swiftpress_mr08_assert_collectible((SELECT submission_id FROM public.payments WHERE id=p_payment_id));
  SELECT payment_record.* INTO v_payment
  FROM public.payments AS payment_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = payment_record.submission_id
  WHERE payment_record.id = p_payment_id
    AND payment_record.status = 'pending'
    AND payment_record.method = 'gcash_online'
    AND payment_record.provider = 'paymongo'
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.status IN ('payment_pending','converted')
    AND NOT (payment_record.metadata ? 'noncollectible_resolution_reference')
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
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),chr(13),''))<>'778dfa21b2268693921c081f4cc768f7' THEN RAISE EXCEPTION 'Unexpected protected baseline: confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text, p_amount_centavos bigint, p_paid_at timestamp with time zone, p_event_id text, p_livemode boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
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
  v_black numeric; v_balance_order public.orders%ROWTYPE;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary'
      USING ERRCODE = '42501';
  END IF;
  IF p_checkout_session_id IS NULL
     OR p_provider_payment_id IS NULL
     OR p_amount_centavos IS NULL
     OR p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos <= 0 OR p_paid_at IS NULL
     OR p_livemode IS NULL OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id) = '' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_submission FROM public.order_submissions
    WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
  SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF v_payment.method<>'gcash_online' OR v_payment.provider IS DISTINCT FROM 'paymongo'
    OR v_payment.provider_reference IS DISTINCT FROM p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent' USING ERRCODE='55000'; END IF;
  IF v_submission.id IS NULL OR v_submission.order_type<>'registered'
    OR v_submission.guest_session_id IS NOT NULL OR v_submission.configuration_locked_at IS NULL
    OR v_submission.branch_id IS DISTINCT FROM v_payment.branch_id
    OR v_submission.service_code NOT IN ('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing')
    OR v_submission.calculation_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text THEN
    RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment' USING ERRCODE='55000'; END IF;
  -- Identity repetition is idempotent; distinct or late funds remain exceptional receipts.
  IF EXISTS(SELECT 1 FROM public.payments WHERE provider='paymongo' AND status='successful'
       AND metadata->>'provider_payment_id'=p_provider_payment_id)
    OR v_payment.status<>'pending' OR v_payment.exceptional_receipt
    OR v_payment.metadata ? 'noncollectible_resolution_reference'
    OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_submission.id AND closed_at IS NOT NULL)
    OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_submission.id AND status='successful'
       AND (exceptional_receipt OR installment_kind=v_payment.installment_kind))
    OR (v_payment.amount*100)::bigint IS DISTINCT FROM p_amount_centavos
    OR public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,v_payment.installment_kind)
       IS DISTINCT FROM p_amount_centavos THEN
    RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
      p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;
  IF v_payment.installment_kind='balance' THEN
    SELECT * INTO v_balance_order FROM public.orders WHERE submission_id=v_submission.id FOR UPDATE;
    IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL
      OR v_submission.payment_arrangement<>'installments' OR NOT EXISTS(SELECT 1 FROM public.payments
        WHERE order_id=v_balance_order.id AND installment_kind='deposit' AND status='successful' AND NOT exceptional_receipt) THEN
      RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
        p_amount_centavos,p_paid_at,p_event_id,p_livemode);
    END IF;
    UPDATE public.payments SET status='successful',order_id=v_balance_order.id,paid_at=p_paid_at,
      metadata=metadata||jsonb_build_object('provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,
        'livemode',p_livemode,'verified_at',clock_timestamp()) WHERE id=v_payment.id;
    RETURN jsonb_build_object('payment_id',v_payment.id,'order_id',v_balance_order.id,
      'order_reference',v_balance_order.order_reference,'status','successful','already_finalized',false);
  END IF;
  IF v_submission.status<>'payment_pending' THEN
    RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
      p_amount_centavos,p_paid_at,p_event_id,p_livemode);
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
         OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR (v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7')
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
      CASE WHEN v_payment.installment_kind='deposit' THEN
        'Your down payment for the %s order was verified, and your order was added to the %s queue. The remaining balance is payable when Ready for Claiming.'
      ELSE 'Your %s order has been paid and added to the %s queue.' END,
      v_service_name, CASE WHEN v_lane='tarpaulin' THEN 'Tarpaulin' ELSE 'Standard' END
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
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.enforce_bw_printable_output()'::regprocedure),chr(13),''))<>'c7fb9fc0efff2d8aa21db291540981a9' THEN RAISE EXCEPTION 'Unexpected protected baseline: enforce_bw_printable_output()' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.enforce_bw_printable_output()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
       OR (NOT NEW.exceptional_receipt AND (NEW.amount*100)::bigint IS DISTINCT FROM
         public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,NEW.installment_kind)) THEN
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
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.enforce_colored_printable_output()'::regprocedure),chr(13),''))<>'69850825258155169a68eda01f61fdf6' THEN RAISE EXCEPTION 'Unexpected protected baseline: enforce_colored_printable_output()' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.enforce_colored_printable_output()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
       NOT ((v_snapshot->>'version' = '5' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
         OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR (v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7'))
     ))
     OR (TG_TABLE_NAME IN ('payments','orders') AND NOT (
       (v_snapshot->>'version' = '4'
        AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v4')
       OR (v_snapshot->>'version' = '5'
           AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v5')
       OR (v_snapshot->>'version' = '6' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v6')
         OR (v_snapshot->>'version' = '7' AND v_snapshot->>'algorithm_version' = 'colored-printable-color-v7')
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
     OR (v_snapshot->>'version' IN ('5','6')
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
     OR (v_snapshot->>'version' IN ('5','6')
         AND (v_scanned <> 0 OR v_printable <> v_mono + v_color)) THEN
    RAISE EXCEPTION 'SwiftPress Colored production snapshot is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  IF TG_TABLE_NAME = 'payments' THEN
    IF NEW.branch_id IS DISTINCT FROM v_submission.branch_id
       OR (NOT NEW.exceptional_receipt AND (NEW.amount*100)::bigint IS DISTINCT FROM
         public.swiftpress_installment_centavos(v_submission.total_amount,v_submission.payment_arrangement,NEW.installment_kind)) THEN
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
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.release_bw_print_order(uuid,text,verification_method)'::regprocedure),chr(13),''))<>'04b3705258209ac2fac1174dc8bfc950' THEN RAISE EXCEPTION 'Unexpected protected baseline: release_bw_print_order(uuid,text,verification_method)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.release_bw_print_order(p_order_id uuid, p_token text, p_verification_method verification_method)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  v_physical boolean;
  v_has_paper boolean := false;
  v_has_toner boolean := false;
  v_has_finishing boolean := false;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_black numeric;
  v_divisor numeric;
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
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

  v_physical := public.swiftpress_physical_ink_model();
  PERFORM public.swiftpress_require_finishing_inventory('bw_print',v_order.pricing_snapshot->'finishing_items');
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
    ELSIF v_rule.code='black_ink' AND v_physical THEN
      v_has_toner := true;
      v_required := public.swiftpress_v5_page_ink(v_order.pricing_snapshot,v_order.service_code,v_rule.code,v_rule.formula_parameters,v_order.quantity);
    ELSIF v_rule.finishing_code IN ('folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
      v_has_finishing := true;
      SELECT coalesce(sum((f->>'quantity')::integer),0) INTO v_required FROM jsonb_array_elements(v_order.pricing_snapshot->'finishing_items') f WHERE f->>'finishing_code'=v_rule.finishing_code;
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
      ) || CASE
        WHEN v_rule.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND v_physical THEN
          pg_catalog.jsonb_build_object('ink_model','v5_tiered_physical','provisional',true,'physical_model_version',5,'provenance',v_rule.formula_parameters->'provenance','color_policy',CASE WHEN v_order.service_code='colored_print' THEN 'equal_cmyk_quarters' ELSE 'black_only' END)
        WHEN v_rule.code IN ('black_toner_yield','colored_toner_yield') THEN
          pg_catalog.jsonb_build_object('ink_model','legacy_yield')
        ELSE '{}'::jsonb
      END
    );
  END LOOP;

  IF NOT v_has_paper OR NOT v_has_toner OR (
    EXISTS (
      SELECT 1
      FROM pg_catalog.jsonb_array_elements(v_order.pricing_snapshot->'finishing_items') AS item(value)
      WHERE item.value->>'finishing_code' IN ('lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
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
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.release_colored_print_order(uuid,text,verification_method)'::regprocedure),chr(13),''))<>'ea995cb6595dc784a133470352d86978' THEN RAISE EXCEPTION 'Unexpected protected baseline: release_colored_print_order(uuid,text,verification_method)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.release_colored_print_order(p_order_id uuid, p_token text, p_verification_method verification_method)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_scanned integer;
  v_black_coverage_sum numeric;
  v_colored_coverage_sum numeric;
  v_physical boolean;
  v_has_paper boolean := false;
  v_has_black boolean := false;
  v_has_color boolean := false;
  v_has_finishing boolean := false;
  v_paper_code text;
  v_stock_code text;
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
  IF p_token IS NULL
    OR p_token !~ '^[0-9]{6,8}$'
    OR p_verification_method IS NULL
  THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN
    RAISE EXCEPTION 'SwiftPress release is unavailable for this branch'
      USING ERRCODE = '42501';
  END IF;

  IF v_order.status = 'completed'
    AND v_order.service_code = 'colored_print'
    AND EXISTS (
      SELECT 1
      FROM public.release_records
      WHERE order_id = p_order_id
        AND action_type = 'order_released'
    )
  THEN
    RETURN pg_catalog.jsonb_build_object(
      'order_id', p_order_id,
      'status', 'completed',
      'already_released', true
    );
  END IF;

  IF v_order.status <> 'ready_for_claiming'
    OR v_order.service_code <> 'colored_print'
    OR NOT EXISTS (
      SELECT 1
      FROM public.payments
      WHERE order_id = p_order_id
        AND status = 'successful'
    )
  THEN
    RAISE EXCEPTION 'SwiftPress Colored order is not ready for release'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    metrics.source_pages,
    metrics.printable_pages,
    metrics.blank_pages,
    metrics.monochrome_pages,
    metrics.color_pages,
    metrics.scanned_pages,
    metrics.black_coverage_sum,
    metrics.colored_coverage_sum
  INTO
    v_source,
    v_printable,
    v_blank,
    v_mono,
    v_color,
    v_scanned,
    v_black_coverage_sum,
    v_colored_coverage_sum
  FROM public.swiftpress_colored_release_inventory_metrics(
    v_order.submission_id
  ) AS metrics;

  IF v_printable IS NULL
    OR v_printable <= 0
    OR v_source IS DISTINCT FROM v_order.total_pages
  THEN
    RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_stock_code := v_order.pricing_snapshot->>'paper_stock';
  v_paper_code := CASE
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'short'
      THEN 'short_bond_paper'
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'a4'
      THEN 'a4_bond_paper'
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'long'
      THEN 'long_bond_paper'
    WHEN v_stock_code = 'c2s_glossy_120' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_glossy_120_paper'
    WHEN v_stock_code = 'c2s_glossy_120' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_glossy_120_paper'
    WHEN v_stock_code = 'c2s_glossy_150' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_glossy_150_paper'
    WHEN v_stock_code = 'c2s_glossy_150' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_glossy_150_paper'
    WHEN v_stock_code = 'c2s_matte_150' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_matte_150_paper'
    WHEN v_stock_code = 'c2s_matte_150' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_matte_150_paper'
    ELSE NULL
  END;

  IF v_paper_code IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored paper stock snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;

  SELECT *
  INTO v_token
  FROM public.claim_tokens
  WHERE order_id = p_order_id
    AND status = 'active'
  FOR UPDATE;

  IF NOT FOUND
    OR extensions.crypt(p_token, v_token.token_hash) <> v_token.token_hash
  THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid'
      USING ERRCODE = '28000';
  END IF;

  v_physical := public.swiftpress_physical_ink_model();
  PERFORM public.swiftpress_require_finishing_inventory('colored_print',(SELECT coalesce(jsonb_agg(to_jsonb(f)),'[]'::jsonb) FROM public.submission_finishing_items f WHERE submission_id=v_order.submission_id));
  INSERT INTO public.release_records(
    order_id,
    branch_id,
    action_type,
    verification_method,
    performed_by,
    order_reference_snapshot,
    customer_display_name_snapshot,
    order_type_snapshot,
    token_fingerprint,
    metadata,
    occurred_at
  )
  VALUES (
    p_order_id,
    v_order.branch_id,
    'order_released',
    p_verification_method,
    public.current_profile_id(),
    v_order.order_reference,
    v_order.customer_display_name_snapshot,
    v_order.order_type,
    v_token.token_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', 'colored_print',
      'source_pages', v_source,
      'printable_pages', v_printable,
      'blank_pages_skipped', v_blank,
      'monochrome_pages', v_mono,
      'scanned_pages', v_scanned,
      'actual_color_pages', v_color - v_scanned,
      'paper_stock', v_stock_code,
      'paper_inventory_code', v_paper_code
    ),
    v_now
  )
  RETURNING id INTO v_release_id;

  FOR v_rule IN
    SELECT rule.*, item.code, item.category
    FROM public.inventory_usage_rules AS rule
    JOIN public.inventory_items AS item
      ON item.id = rule.inventory_item_id
    WHERE rule.service_code = 'colored_print'
      AND rule.is_active
      AND item.is_active
      AND (item.category <> 'paper' OR item.code = v_paper_code)
      AND (rule.paper_size IS NULL OR rule.paper_size = v_order.paper_size)
      AND (
        rule.finishing_code IS NULL
        OR EXISTS (
          SELECT 1
          FROM public.submission_finishing_items
          WHERE submission_id = v_order.submission_id
            AND finishing_code = rule.finishing_code
        )
      )
    ORDER BY rule.inventory_item_id
  LOOP
    IF v_rule.code = 'black_toner_yield' THEN
      v_has_black := true;
      v_required := pg_catalog.round(
        COALESCE(v_black_coverage_sum, 0) / 5.0 * v_order.quantity,
        4
      );
    ELSIF v_rule.code = 'colored_toner_yield' THEN
      v_has_color := true;
      v_required := pg_catalog.round(
        COALESCE(v_colored_coverage_sum, 0) / 5.0 * v_order.quantity,
        4
      );
    ELSIF v_rule.code='black_ink' AND v_physical THEN
      v_has_black := true;
      v_required := public.swiftpress_v5_page_ink(v_order.pricing_snapshot,v_order.service_code,v_rule.code,v_rule.formula_parameters,v_order.quantity);
    ELSIF v_rule.code IN ('cyan_ink','magenta_ink','yellow_ink') AND v_physical THEN
      v_has_color := true;
      v_required := public.swiftpress_v5_page_ink(v_order.pricing_snapshot,v_order.service_code,v_rule.code,v_rule.formula_parameters,v_order.quantity);
    ELSIF v_rule.finishing_code IN ('folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
      v_has_finishing := true;
      SELECT coalesce(sum(quantity),0) INTO v_required FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code=v_rule.finishing_code;
    ELSIF v_rule.finishing_code = 'lamination' THEN
      v_has_finishing := true;
      SELECT COALESCE(pg_catalog.sum(quantity), 0) * v_rule.quantity_per_unit
      INTO v_required
      FROM public.submission_finishing_items
      WHERE submission_id = v_order.submission_id
        AND finishing_code = 'lamination';
    ELSIF v_rule.consumption_basis = 'per_printed_page'
      AND v_rule.code = v_paper_code
    THEN
      v_has_paper := true;
      v_required := v_printable
        * v_order.quantity
        * v_rule.quantity_per_unit;
    ELSE
      RAISE EXCEPTION 'SwiftPress Colored inventory rule is unsupported'
        USING ERRCODE = '55000';
    END IF;

    IF v_required IS NULL OR v_required < 0 THEN
      RAISE EXCEPTION 'SwiftPress Colored inventory requirement is invalid'
        USING ERRCODE = '55000';
    END IF;

    IF v_required = 0 THEN
      CONTINUE;
    END IF;

    SELECT quantity_on_hand
    INTO v_before
    FROM public.branch_inventory
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id
    FOR UPDATE;

    IF NOT FOUND OR v_before < v_required THEN
      RAISE EXCEPTION 'Insufficient SwiftPress inventory for %', v_rule.code
        USING ERRCODE = '23514';
    END IF;

    v_after := v_before - v_required;

    UPDATE public.branch_inventory
    SET quantity_on_hand = v_after
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id;

    INSERT INTO public.inventory_transactions(
      branch_id,
      inventory_item_id,
      order_id,
      release_record_id,
      transaction_type,
      quantity_delta,
      quantity_before,
      quantity_after,
      performed_by,
      idempotency_key,
      reason,
      metadata
    )
    VALUES (
      v_order.branch_id,
      v_rule.inventory_item_id,
      p_order_id,
      v_release_id,
      'automatic_deduction',
      -v_required,
      v_before,
      v_after,
      public.current_profile_id(),
      'release:' || p_order_id::text || ':inventory:'
        || v_rule.inventory_item_id::text,
      'Colored Print order release',
      pg_catalog.jsonb_build_object(
        'usage_rule_id',v_rule.id,
        'is_provisional', v_rule.is_provisional,
        'source_pages', v_source,
        'printable_pages', v_printable,
        'blank_pages_skipped', v_blank,
        'paper_stock', v_stock_code
      ) || CASE
        WHEN v_rule.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND v_physical THEN
          pg_catalog.jsonb_build_object('ink_model','v5_tiered_physical','provisional',true,'physical_model_version',5,'provenance',v_rule.formula_parameters->'provenance','color_policy',CASE WHEN v_order.service_code='colored_print' THEN 'equal_cmyk_quarters' ELSE 'black_only' END)
        WHEN v_rule.code IN ('black_toner_yield','colored_toner_yield') THEN
          pg_catalog.jsonb_build_object('ink_model','legacy_yield')
        ELSE '{}'::jsonb
      END
    );
  END LOOP;

  IF NOT v_has_paper
    OR NOT v_has_black
    OR NOT v_has_color
    OR (
      EXISTS (
        SELECT 1
        FROM public.submission_finishing_items
        WHERE submission_id = v_order.submission_id
          AND finishing_code IN ('lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
      )
      AND NOT v_has_finishing
    )
  THEN
    RAISE EXCEPTION 'SwiftPress Colored inventory configuration is unavailable'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.orders
  SET status = 'completed', completed_at = v_now
  WHERE id = p_order_id;

  UPDATE public.claim_tokens
  SET
    status = 'invalidated',
    encrypted_token = NULL,
    invalidated_at = v_now,
    invalidation_reason = 'order_completed',
    invalidated_by = public.current_profile_id()
  WHERE id = v_token.id
    AND status = 'active';

  INSERT INTO public.order_status_history(
    order_id,
    from_status,
    to_status,
    actor_type,
    changed_by,
    reason,
    changed_at
  )
  VALUES (
    p_order_id,
    'ready_for_claiming',
    'completed',
    'admin',
    public.current_profile_id(),
    'Order securely released',
    v_now
  );

  UPDATE public.order_files
  SET retention_delete_at = v_now + pg_catalog.make_interval(days => 30)
  WHERE order_id = p_order_id
    AND deleted_at IS NULL;

  INSERT INTO public.notifications(
    customer_id,
    order_id,
    type,
    title,
    body,
    data
  )
  VALUES (
    v_order.customer_id,
    p_order_id,
    'completed',
    'Order claimed',
    'Your Colored Print order was released successfully.',
    pg_catalog.jsonb_build_object(
      'order_reference', v_order.order_reference
    )
  );

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'completed',
    'release_record_id', v_release_id,
    'already_released', false
  );
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.release_book_binding_order(uuid,text,verification_method)'::regprocedure),chr(13),''))<>'83fb9f10b6e1e2a11f1c5d6fa9435429' THEN RAISE EXCEPTION 'Unexpected protected baseline: release_book_binding_order(uuid,text,verification_method)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.release_book_binding_order(p_order_id uuid, p_token text, p_verification_method verification_method)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token public.claim_tokens%ROWTYPE;
  v_release_id bigint;
  v_rule record;
  v_required numeric(14,4);
  v_before numeric(14,4);
  v_after numeric(14,4);
  v_rule_count integer := 0;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
  IF p_token IS NULL OR p_token !~ '^[0-9]{6,8}$' OR p_verification_method IS NULL THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN
    RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501';
  END IF;
  IF v_order.status <> 'ready_for_claiming' OR v_order.service_code <> 'book_binding' THEN
    RAISE EXCEPTION 'SwiftPress order is not ready for release' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN
    RAISE EXCEPTION 'SwiftPress order has no successful payment' USING ERRCODE='55000';
  END IF;

  SELECT * INTO v_token FROM public.claim_tokens
  WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token, v_token.token_hash) <> v_token.token_hash THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000';
  END IF;

  INSERT INTO public.release_records (
    order_id, branch_id, action_type, verification_method, performed_by,
    order_reference_snapshot, customer_display_name_snapshot,
    order_type_snapshot, token_fingerprint, metadata, occurred_at
  ) VALUES (
    p_order_id, v_order.branch_id, 'order_released', p_verification_method,
    public.current_profile_id(), v_order.order_reference,
    v_order.customer_display_name_snapshot, v_order.order_type,
    v_token.token_fingerprint,
    pg_catalog.jsonb_build_object('service_code', v_order.service_code), v_now
  ) RETURNING id INTO v_release_id;

  PERFORM public.swiftpress_service_ink_requirements(p_order_id);

  FOR v_rule IN
    SELECT usage_record.id, usage_record.inventory_item_id,
           usage_record.consumption_basis, usage_record.quantity_per_unit,
           usage_record.is_provisional, inventory_record.code
    FROM public.inventory_usage_rules AS usage_record
    JOIN public.inventory_items AS inventory_record ON inventory_record.id=usage_record.inventory_item_id
    WHERE usage_record.service_code='book_binding'
      AND usage_record.is_active=true AND inventory_record.is_active=true
      AND inventory_record.code NOT IN ('black_ink','cyan_ink','magenta_ink','yellow_ink')
      AND (usage_record.paper_size IS NULL OR usage_record.paper_size=v_order.paper_size)
      AND usage_record.coverage_tier_id IS NULL
      AND usage_record.photo_option_id IS NULL
      AND usage_record.photo_material IS NULL
      AND usage_record.finishing_code IS NULL
      AND usage_record.tarpaulin_material_id IS NULL
      AND usage_record.tarpaulin_addon_code IS NULL
    ORDER BY usage_record.inventory_item_id
  LOOP
    v_rule_count := v_rule_count + 1;
    v_required := CASE v_rule.consumption_basis
      WHEN 'per_printed_page' THEN v_order.total_pages * v_order.quantity * v_rule.quantity_per_unit
      WHEN 'per_copy' THEN v_order.quantity * v_rule.quantity_per_unit
      WHEN 'per_order' THEN v_rule.quantity_per_unit
      ELSE NULL END;
    IF v_required IS NULL OR v_required <= 0 THEN
      RAISE EXCEPTION 'SwiftPress Book Binding inventory rule is unsupported' USING ERRCODE='55000';
    END IF;

    SELECT quantity_on_hand INTO v_before
    FROM public.branch_inventory
    WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id
    FOR UPDATE;
    IF NOT FOUND OR v_before < v_required THEN
      RAISE EXCEPTION 'Insufficient SwiftPress inventory for %', v_rule.code USING ERRCODE='23514';
    END IF;
    v_after := v_before - v_required;
    UPDATE public.branch_inventory SET quantity_on_hand=v_after
    WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id;
    INSERT INTO public.inventory_transactions (
      branch_id, inventory_item_id, order_id, release_record_id,
      transaction_type, quantity_delta, quantity_before, quantity_after,
      performed_by, idempotency_key, reason, metadata
    ) VALUES (
      v_order.branch_id, v_rule.inventory_item_id, p_order_id, v_release_id,
      'automatic_deduction', -v_required, v_before, v_after,
      public.current_profile_id(),
      'release:' || p_order_id::text || ':inventory:' || v_rule.inventory_item_id::text,
      'Book Binding order release',
      pg_catalog.jsonb_build_object('usage_rule_id', v_rule.id, 'is_provisional', v_rule.is_provisional)
    );
  END LOOP;

  IF v_rule_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding inventory configuration is unavailable'
      USING ERRCODE='55000';
  END IF;

  PERFORM public.swiftpress_deduct_service_ink(p_order_id,v_release_id);

  UPDATE public.orders SET status='completed', completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated', encrypted_token=NULL,
    invalidated_at=v_now, invalidation_reason='order_completed', invalidated_by=public.current_profile_id()
  WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history (order_id, from_status, to_status, actor_type, changed_by, reason, changed_at)
  VALUES (p_order_id, 'ready_for_claiming', 'completed', 'admin', public.current_profile_id(), 'Order securely released', v_now);
  UPDATE public.order_files SET retention_delete_at=v_now + pg_catalog.make_interval(days => 30)
  WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications (customer_id, order_id, type, title, body, data)
  VALUES (v_order.customer_id, p_order_id, 'completed', 'Order claimed',
    'Your Book Binding order was released successfully.',
    pg_catalog.jsonb_build_object('order_reference', v_order.order_reference));

  RETURN pg_catalog.jsonb_build_object('order_id', p_order_id, 'status', 'completed', 'release_record_id', v_release_id);
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.release_photo_print_order(uuid,text,verification_method)'::regprocedure),chr(13),''))<>'190dd356bfa02889f704487efcf0a279' THEN RAISE EXCEPTION 'Unexpected protected baseline: release_photo_print_order(uuid,text,verification_method)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.release_photo_print_order(p_order_id uuid, p_token text, p_verification_method verification_method)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_inventory_usage jsonb; v_inventory_item_id uuid; v_inventory_item_code text;
  v_coefficient numeric(14,4); v_quantity integer;
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'photo_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Photo order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  PERFORM public.swiftpress_service_ink_requirements(p_order_id);
  v_quantity := (v_order.pricing_snapshot->'photo_configuration'->>'sets_or_pieces')::integer;
  v_inventory_usage := v_order.pricing_snapshot->'inventory_usage';
  IF pg_catalog.jsonb_typeof(v_inventory_usage) IS DISTINCT FROM 'object'
     OR v_inventory_usage->>'is_provisional' IS DISTINCT FROM 'true'
     OR v_inventory_usage->>'consumption_basis' NOT IN ('per_package','per_printed_piece') THEN
    RAISE EXCEPTION 'SwiftPress locked Photo inventory snapshot is invalid' USING ERRCODE='55000';
  END IF;
  v_inventory_item_id := (v_inventory_usage->>'inventory_item_id')::uuid;
  v_inventory_item_code := v_inventory_usage->>'inventory_item_code';
  v_coefficient := (v_inventory_usage->>'quantity_per_unit')::numeric;
  v_required := pg_catalog.round(v_quantity * v_coefficient,4);
  IF v_quantity < 1 OR v_coefficient <= 0 OR v_required <= 0 THEN
    RAISE EXCEPTION 'SwiftPress Photo inventory requirement is invalid' USING ERRCODE='55000';
  END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','photo_print'),v_now) RETURNING id INTO v_release_id;
  SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
  WHERE branch_id=v_order.branch_id AND inventory_item_id=v_inventory_item_id FOR UPDATE;
  IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_inventory_item_code USING ERRCODE='23514'; END IF;
  v_after:=v_before-v_required;
  UPDATE public.branch_inventory SET quantity_on_hand=v_after
  WHERE branch_id=v_order.branch_id AND inventory_item_id=v_inventory_item_id;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
  VALUES(v_order.branch_id,v_inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_inventory_item_id::text,'Photo Print order release',pg_catalog.jsonb_build_object('usage_rule_id',v_inventory_usage->>'usage_rule_id','is_provisional',true,'policy','provisional_a4_sheet_equivalent','locked_quantity_per_unit',v_coefficient));
  PERFORM public.swiftpress_deduct_service_ink(p_order_id,v_release_id);
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Photo Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.release_tarpaulin_order(uuid,text,verification_method)'::regprocedure),chr(13),''))<>'778616cda6adcdd0670f45d5bc283241' THEN RAISE EXCEPTION 'Unexpected protected baseline: release_tarpaulin_order(uuid,text,verification_method)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.release_tarpaulin_order(p_order_id uuid, p_token text, p_verification_method verification_method)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_inventory_usage jsonb; v_inventory_item_id uuid; v_inventory_item_code text;
  v_coefficient numeric(14,4); v_quantity integer;
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'tarpaulin_printing' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Photo order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  IF NOT public.swiftpress_tarpaulin_production_ready(p_order_id) THEN RAISE EXCEPTION 'Approved production artwork unavailable' USING ERRCODE='55000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','tarpaulin_printing'),v_now) RETURNING id INTO v_release_id;
  PERFORM public.swiftpress_tarpaulin_inventory(p_order_id,v_release_id);
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Tarpaulin order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'::regprocedure),chr(13),''))<>'0f4a60b39e4190bfbbb8f1e4b6ddc465' THEN RAISE EXCEPTION 'Unexpected protected baseline: regenerate_branch_admin_walk_in_claim_credential(uuid,integer)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.regenerate_branch_admin_walk_in_claim_credential(p_order_id uuid, p_expected_generation integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token_row public.claim_tokens%ROWTYPE;
  v_branch_id uuid;
  v_actor_id uuid;
  v_now timestamptz;
  v_token text;
  v_fingerprint text;
  v_key text;
  v_attempt integer;
  v_count integer;
BEGIN
  PERFORM public.swiftpress_mr08_lock_order_lane(p_order_id);
  IF NOT public.swiftpress_order_financially_clear(p_order_id) THEN
    RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
  IF p_order_id IS NULL OR p_expected_generation IS NULL OR p_expected_generation < 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery input is invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM public.get_branch_admin_context();
  v_branch_id := public.current_branch_id();
  v_actor_id := public.current_profile_id();

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_order_id::text || ':guest-claim-recovery', 0)
  );
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND OR v_order.branch_id IS DISTINCT FROM v_branch_id
     OR NOT public.is_branch_admin_for(v_order.branch_id)
     OR v_order.order_type <> 'walk_in' OR v_order.customer_id IS NOT NULL
     OR v_order.guest_session_id IS NULL OR v_order.queue_lane <> 'standard'
     OR v_order.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     OR v_order.status <> 'ready_for_claiming'
     OR NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id = p_order_id AND p.status = 'successful') THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_token_row FROM public.claim_tokens
  WHERE order_id = p_order_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND OR v_token_row.generation_number IS DISTINCT FROM p_expected_generation THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  IF v_token_row.encrypted_token IS NULL OR pg_catalog.btrim(v_token_row.token_hash) = ''
     OR v_token_row.token_fingerprint !~ '^[0-9a-f]{12}$'
     OR v_token_row.invalidated_at IS NOT NULL
     OR v_token_row.invalidation_reason IS NOT NULL OR v_token_row.invalidated_by IS NOT NULL
     OR v_token_row.generation_number < 1 OR v_token_row.generation_number >= 32767 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = '55000';
  END IF;

  v_key := public.swiftpress_claim_token_encryption_key();
  FOR v_attempt IN 1..10 LOOP
    v_token := pg_catalog.lpad((100000 + ((('x' || pg_catalog.encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 900000)))::text, 6, '0');
    v_fingerprint := pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token, 'sha256'), 'hex'), 1, 12);
    EXIT WHEN v_fingerprint <> v_token_row.token_fingerprint;
  END LOOP;
  IF v_fingerprint = v_token_row.token_fingerprint THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential generation is unavailable' USING ERRCODE = '55000';
  END IF;

  v_now := pg_catalog.clock_timestamp();
  UPDATE public.claim_tokens SET status = 'invalidated', encrypted_token = NULL,
    invalidated_at = v_now, invalidation_reason = 'regenerated', invalidated_by = v_actor_id
  WHERE id = v_token_row.id AND status = 'active';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;

  INSERT INTO public.claim_tokens (
    order_id, generation_number, status, token_hash, encrypted_token,
    token_fingerprint, generated_by
  ) VALUES (
    p_order_id, (v_token_row.generation_number + 1)::smallint, 'active',
    extensions.crypt(v_token, extensions.gen_salt('bf', 10)),
    pg_catalog.encode(extensions.pgp_sym_encrypt(v_token, v_key, 'cipher-algo=aes256,compress-algo=0'), 'base64'),
    v_fingerprint, v_actor_id
  );

  INSERT INTO public.release_records (
    order_id, branch_id, action_type, verification_method, performed_by,
    order_reference_snapshot, customer_display_name_snapshot,
    order_type_snapshot, token_fingerprint, metadata, occurred_at
  ) VALUES (
    p_order_id, v_order.branch_id, 'token_regenerated', NULL, v_actor_id,
    v_order.order_reference, v_order.customer_display_name_snapshot,
    v_order.order_type, v_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', v_order.service_code,
      'previous_generation', v_token_row.generation_number,
      'new_generation', v_token_row.generation_number + 1,
      'previous_token_fingerprint', v_token_row.token_fingerprint,
      'recovery_reason', 'guest_access_unavailable'
    ), v_now
  );

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id, 'order_reference', v_order.order_reference,
    'service_code', v_order.service_code,
    'generation_number', v_token_row.generation_number + 1, 'token', v_token
  );
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_registered_customer_claim_token(uuid)'::regprocedure),chr(13),''))<>'82b5e153d5d75e8aa7b6f7005fd8762e' THEN RAISE EXCEPTION 'Unexpected protected baseline: get_registered_customer_claim_token(uuid)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_registered_customer_claim_token(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb; v_key text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress claim token requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;
  v_key := public.swiftpress_claim_token_encryption_key();

  SELECT pg_catalog.jsonb_build_object(
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'token', extensions.pgp_sym_decrypt(pg_catalog.decode(token_record.encrypted_token, 'base64'), v_key),
    'token_fingerprint', token_record.token_fingerprint,
    'generation_number', token_record.generation_number,
    'created_at', token_record.created_at
  ) INTO v_result
  FROM public.orders AS order_record
  JOIN public.claim_tokens AS token_record ON token_record.order_id=order_record.id AND token_record.status='active'
  WHERE order_record.id=p_order_id
    AND order_record.customer_id=public.current_profile_id()
    AND order_record.order_type='registered'
    AND order_record.status='ready_for_claiming' AND public.swiftpress_order_financially_clear(order_record.id);

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress claim token is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_guest_claim_credential_engine(uuid,uuid,uuid)'::regprocedure),chr(13),''))<>'d298923640f272a2b87aa905c7321b7b' THEN RAISE EXCEPTION 'Unexpected protected baseline: get_guest_claim_credential_engine(uuid,uuid,uuid)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_guest_claim_credential_engine(p_order_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
  v_key text;
BEGIN
  IF p_order_id IS NULL
     OR p_guest_session_id IS NULL
     OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest claim input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest claim requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  v_key := public.swiftpress_claim_token_encryption_key();
  IF v_key IS NULL OR v_key = '' THEN
    RAISE EXCEPTION 'SwiftPress claim credential is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'token', extensions.pgp_sym_decrypt(
      pg_catalog.decode(token_record.encrypted_token, 'base64'),
      v_key
    )
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.services AS service_record
    ON service_record.code = order_record.service_code
   AND service_record.is_active
   AND service_record.allows_walk_in_orders
  JOIN public.claim_tokens AS token_record
    ON token_record.order_id = order_record.id
   AND token_record.status = 'active'
   AND token_record.encrypted_token IS NOT NULL
   AND token_record.invalidated_at IS NULL
   AND token_record.invalidation_reason IS NULL
   AND token_record.invalidated_by IS NULL
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = p_guest_branch_id
    AND order_record.guest_session_id = p_guest_session_id
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.queue_lane = 'standard'
    AND order_record.status='ready_for_claiming' AND public.swiftpress_order_financially_clear(order_record.id)
    AND order_record.service_code IN (
      'book_binding', 'bw_print', 'colored_print', 'photo_print'
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress claim credential is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure),chr(13),''))<>'5d8b94b31ada8b9197b468a8b709b2aa' THEN RAISE EXCEPTION 'Unexpected protected baseline: match_branch_admin_claim_credential(text,uuid)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.match_branch_admin_claim_credential(p_token text, p_order_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_branch_id uuid; v_count integer; v_match jsonb;
BEGIN
 PERFORM public.throttle_branch_admin_claim_verification();
 v_branch_id:=public.current_branch_id();
 IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
   OR v_branch_id IS NULL OR NOT public.is_branch_admin_for(v_branch_id) THEN
  RAISE EXCEPTION 'SwiftPress claim verification is unavailable' USING ERRCODE='42501';
 END IF;
 IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' THEN
  RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023';
 END IF;
 WITH candidates AS (
  SELECT o.id,o.order_reference,o.customer_display_name_snapshot,o.order_type,
    o.service_code,s.display_name AS service_display_name,b.name AS branch_name,
    payment.method,o.total_amount AS amount
  FROM public.orders o
  JOIN public.services s ON s.code=o.service_code
  JOIN public.branches b ON b.id=o.branch_id
  JOIN public.claim_tokens token ON token.order_id=o.id AND token.status='active'
    AND token.invalidated_at IS NULL
  JOIN LATERAL (
    SELECT p.method,p.amount FROM public.payments p
    WHERE p.order_id=o.id AND p.status='successful' AND NOT p.exceptional_receipt
    ORDER BY p.paid_at DESC NULLS LAST,p.created_at DESC LIMIT 1
  ) payment ON true
  WHERE o.branch_id=v_branch_id AND o.status='ready_for_claiming' AND public.swiftpress_order_financially_clear(o.id)
    AND o.service_code IN('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    AND (p_order_id IS NULL OR o.id=p_order_id)
    AND extensions.crypt(p_token,token.token_hash)=token.token_hash
 )
 SELECT pg_catalog.count(*)::integer,
   CASE WHEN pg_catalog.count(*)=1 THEN pg_catalog.max(pg_catalog.jsonb_build_object(
    'matched',true,'id',id,'order_reference',order_reference,
    'customer_display_name',customer_display_name_snapshot,'order_type',order_type,
    'service_code',service_code,'service_display_name',service_display_name,
    'branch_name',branch_name,'status','ready_for_claiming',
    'payment',pg_catalog.jsonb_build_object('method',method,'status','successful','amount',amount)
   )::text)::jsonb END
 INTO v_count,v_match FROM candidates;
 IF v_count=0 THEN RETURN pg_catalog.jsonb_build_object('matched',false,'reason','no_match'); END IF;
 IF v_count>1 THEN RETURN pg_catalog.jsonb_build_object('matched',false,'reason','ambiguous'); END IF;
 RETURN v_match;
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure),chr(13),''))<>'fa4dd84ce27aa3d3d9dfb1435fb2a648' THEN RAISE EXCEPTION 'Unexpected protected baseline: swiftpress_start_next_standard_order(uuid,text)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.swiftpress_start_next_standard_order(p_order_id uuid, p_service_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_processing integer;
  v_expected_order_id uuid;
  v_queue_row record;
  v_next_position integer;
  v_removed_count bigint;
  v_prior_fairness_scope text;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR p_service_code NOT IN ('bw_print','colored_print','book_binding','photo_print') THEN
    RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
  );

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id
    AND branch_record.is_active = true;

  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_processing
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing' AND order_record.closed_at IS NULL;

  IF v_processing >= v_capacity THEN
    RAISE EXCEPTION 'SwiftPress Standard production capacity is full'
      USING ERRCODE = '55000';
  END IF;

  IF public.swiftpress_standard_lane_requires_registered(v_branch_id) THEN
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
      AND order_record.order_type = 'registered'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY queue_record.position, queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  ELSE
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY
      CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
      queue_record.position,
      queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  END IF;

  IF v_expected_order_id IS NULL OR v_expected_order_id <> p_order_id THEN
    RAISE EXCEPTION 'Only the next eligible Standard order may start Processing'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.orders AS order_record
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = v_branch_id
    AND order_record.service_code = p_service_code
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Standard order is unavailable' USING ERRCODE = 'P0002';
  END IF;

  -- Selection is complete. Disable the legacy Colored SELECT shim before the
  -- fifth Walk-in transition can hide active queue rows from this owner.
  v_prior_fairness_scope := pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness', true);
  PERFORM pg_catalog.set_config('swiftpress.ba3_colored_start_fairness', 'off', true);
  BEGIN
    UPDATE public.orders
    SET status = 'processing', processing_started_at = v_now
    WHERE id = p_order_id;

    INSERT INTO public.order_status_history (
      order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
    ) VALUES (
      p_order_id, 'confirmed', 'processing', 'admin',
      public.current_profile_id(), 'Production started', v_now
    );

    UPDATE public.queue_entries
    SET removed_at = v_now, removal_reason = 'processing_started'
    WHERE order_id = p_order_id
      AND branch_id = v_branch_id
      AND queue_lane = 'standard'
      AND removed_at IS NULL;
    GET DIAGNOSTICS v_removed_count = ROW_COUNT;
    IF v_removed_count <> 1 THEN
      RAISE EXCEPTION 'SwiftPress Standard queue removal failed'
        USING ERRCODE = '55000';
    END IF;

    -- Ascending, row-at-a-time assignment only enters an already vacant position.
    -- The branch Standard advisory transaction lock above serializes lane mutation.
    v_next_position := 0;
    FOR v_queue_row IN
      SELECT queue_record.id, queue_record.position
      FROM public.queue_entries AS queue_record
      WHERE queue_record.branch_id = v_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
      ORDER BY queue_record.position, queue_record.id
    LOOP
      v_next_position := v_next_position + 1;
      IF v_queue_row.position <> v_next_position THEN
        UPDATE public.queue_entries AS queue_record
        SET position = v_next_position
        WHERE queue_record.id = v_queue_row.id;
      END IF;
    END LOOP;

    PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);
  EXCEPTION WHEN OTHERS THEN
    PERFORM pg_catalog.set_config(
      'swiftpress.ba3_colored_start_fairness',
      COALESCE(v_prior_fairness_scope, ''),
      true
    );
    RAISE;
  END;

  PERFORM pg_catalog.set_config(
    'swiftpress.ba3_colored_start_fairness',
    COALESCE(v_prior_fairness_scope, ''),
    true
  );
  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'processing'
  );
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.swiftpress_recalculate_standard_estimates_at(uuid,timestamp with time zone)'::regprocedure),chr(13),''))<>'81b2808c802c15723a771ab51afdfca1' THEN RAISE EXCEPTION 'Unexpected protected baseline: swiftpress_recalculate_standard_estimates_at(uuid,timestamp with time zone)' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.swiftpress_recalculate_standard_estimates_at(p_branch_id uuid, p_now timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_paused boolean;
  v_active boolean;
  v_capacity integer;
  v_now timestamptz := p_now;
  v_slots timestamptz[];
  v_slot_index integer := 0;
  v_slot_at timestamptz;
  v_processing record;
  v_entry record;
  v_duration integer;
  v_ready_at timestamptz;
  v_wait integer;
  v_walk_in_streak integer := 0;
  v_recent record;
  v_scheduled uuid[] := ARRAY[]::uuid[];
  v_remaining integer;
  v_iteration integer;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_branch_id::text || ':standard', 0)
  );

  SELECT queue_paused, is_active, standard_processing_capacity
  INTO v_paused, v_active, v_capacity
  FROM public.branches
  WHERE id = p_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = 'P0002';
  END IF;

  -- Inactive branches have no productive opening; preserve existing estimates.
  IF NOT v_active THEN RETURN; END IF;

  v_slots := pg_catalog.array_fill(public.swiftpress_branch_next_opening(p_branch_id,v_now), ARRAY[v_capacity]);

  FOR v_processing IN
    SELECT order_record.id, order_record.processing_started_at,
      pg_catalog.row_number() OVER (
        ORDER BY order_record.processing_started_at, order_record.id
      )::integer AS slot_number
    FROM public.orders AS order_record
    WHERE order_record.branch_id = p_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.status = 'processing' AND order_record.closed_at IS NULL
    ORDER BY order_record.processing_started_at, order_record.id
  LOOP
    v_slot_index := v_processing.slot_number;
    v_duration := public.swiftpress_order_duration_seconds(v_processing.id);
    IF v_slot_index <= v_capacity THEN
      IF v_duration IS NULL OR v_processing.processing_started_at IS NULL THEN
        v_slots[v_slot_index] := NULL;
        v_ready_at := NULL;
      ELSE
        v_ready_at := public.swiftpress_branch_advance_productive_seconds(p_branch_id,v_processing.processing_started_at,v_duration);
        v_slots[v_slot_index] := public.swiftpress_branch_next_opening(p_branch_id,greatest(v_now,v_ready_at));
      END IF;
    END IF;

    INSERT INTO public.order_estimates (
      order_id, branch_id, queue_lane, calculation_mode, status,
      queue_wait_seconds, job_duration_seconds,
      earliest_ready_at, latest_ready_at, unavailable_reason,
      calculation_snapshot, calculated_at
    ) VALUES (
      v_processing.id, p_branch_id, 'standard', 'queue_based',
      (CASE WHEN v_ready_at IS NULL THEN 'unavailable' ELSE 'available' END)::public.estimate_status,
      0, COALESCE(v_duration, 0), v_ready_at, v_ready_at,
      CASE WHEN v_ready_at IS NULL THEN 'missing_etc_baseline' END,
      pg_catalog.jsonb_build_object(
        'standard_processing_capacity', v_capacity,
        'virtual_slot', v_processing.slot_number,
        'processing_started_at', v_processing.processing_started_at,
        'job_duration_seconds', COALESCE(v_duration, 0)
      ),
      v_now
    )
    ON CONFLICT (order_id) DO UPDATE SET
      status = EXCLUDED.status,
      queue_wait_seconds = EXCLUDED.queue_wait_seconds,
      job_duration_seconds = EXCLUDED.job_duration_seconds,
      earliest_ready_at = EXCLUDED.earliest_ready_at,
      latest_ready_at = EXCLUDED.latest_ready_at,
      unavailable_reason = EXCLUDED.unavailable_reason,
      calculation_snapshot = EXCLUDED.calculation_snapshot,
      calculated_at = EXCLUDED.calculated_at;
  END LOOP;

  FOR v_recent IN
    SELECT order_record.order_type
    FROM public.orders AS order_record
    WHERE order_record.branch_id = p_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.processing_started_at IS NOT NULL
    ORDER BY order_record.processing_started_at DESC, order_record.id DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_walk_in_streak := v_walk_in_streak + 1;
  END LOOP;

  SELECT pg_catalog.count(*)
  INTO v_remaining
  FROM public.queue_entries AS queue_record
  JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
  WHERE queue_record.branch_id = p_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL
    AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_iteration IN 1..v_remaining LOOP
    IF v_walk_in_streak >= 5 AND EXISTS (
      SELECT 1
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
    ) THEN
      SELECT queue_record.order_id, queue_record.position, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY queue_record.position, queue_record.id
      LIMIT 1;
    ELSE
      SELECT queue_record.order_id, queue_record.position, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY
        CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position,
        queue_record.id
      LIMIT 1;
    END IF;

    EXIT WHEN v_entry.order_id IS NULL;
    v_scheduled := pg_catalog.array_append(v_scheduled, v_entry.order_id);
    IF v_entry.order_type = 'walk_in' THEN
      v_walk_in_streak := v_walk_in_streak + 1;
    ELSE
      v_walk_in_streak := 0;
    END IF;

    SELECT slot.slot_number, slot.available_at
    INTO v_slot_index, v_slot_at
    FROM pg_catalog.unnest(v_slots) WITH ORDINALITY AS slot(available_at, slot_number)
    WHERE slot.available_at IS NOT NULL
    ORDER BY slot.available_at, slot.slot_number
    LIMIT 1;

    IF v_slot_at IS NOT NULL THEN v_slot_at := public.swiftpress_branch_next_opening(p_branch_id,v_slot_at); END IF;
    v_duration := public.swiftpress_order_duration_seconds(v_entry.order_id);
    v_wait := CASE WHEN v_slot_at IS NULL THEN 0 ELSE
      greatest(extract(epoch FROM (v_slot_at - v_now))::integer, 0)
    END;

    IF v_paused OR v_duration IS NULL OR v_slot_at IS NULL THEN
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        unavailable_reason, calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'unavailable'::public.estimate_status,
        v_wait, COALESCE(v_duration, 0),
        CASE WHEN v_paused THEN 'branch_queue_paused' ELSE 'missing_etc_baseline' END,
        pg_catalog.jsonb_build_object(
          'standard_processing_capacity', v_capacity,
          'virtual_slot', v_slot_index,
          'queue_position', v_entry.position,
          'queue_wait_seconds', v_wait,
          'job_duration_seconds', COALESCE(v_duration, 0)
        ),
        v_now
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

      IF NOT v_paused AND v_duration IS NULL AND v_slot_index IS NOT NULL THEN
        v_slots[v_slot_index] := NULL;
      END IF;
    ELSE
      v_ready_at := public.swiftpress_branch_advance_productive_seconds(p_branch_id,v_slot_at,v_duration);
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        earliest_ready_at, latest_ready_at,
        calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'available'::public.estimate_status,
        v_wait, v_duration, v_ready_at, v_ready_at,
        pg_catalog.jsonb_build_object(
          'standard_processing_capacity', v_capacity,
          'virtual_slot', v_slot_index,
          'queue_position', v_entry.position,
          'queue_wait_seconds', v_wait,
          'job_duration_seconds', v_duration
        ),
        v_now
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

      v_slots[v_slot_index] := public.swiftpress_branch_next_opening(p_branch_id,v_ready_at);
    END IF;

    v_entry := NULL;
    v_slot_index := NULL;
    v_slot_at := NULL;
  END LOOP;
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_standard_queue_schedule()'::regprocedure),chr(13),''))<>'cca50281509a33f7dd4817a57cf94a4c' THEN RAISE EXCEPTION 'Unexpected protected baseline: get_branch_standard_queue_schedule()' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_standard_queue_schedule()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_in_use integer;
  v_streak integer := 0;
  v_recent record;
  v_entry record;
  v_remaining integer;
  v_scheduled uuid[] := ARRAY[]::uuid[];
  v_items jsonb := '[]'::jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id AND branch_record.is_active = true;
  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an active branch'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*) INTO v_in_use
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing' AND order_record.closed_at IS NULL;

  FOR v_recent IN
    SELECT order_record.order_type
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.processing_started_at IS NOT NULL
    ORDER BY order_record.processing_started_at DESC, order_record.id DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_streak := v_streak + 1;
  END LOOP;

  SELECT pg_catalog.count(*) INTO v_remaining
  FROM public.queue_entries AS queue_record
  JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
  WHERE queue_record.branch_id = v_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL
    AND order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_position IN 1..v_remaining LOOP
    IF v_streak >= 5 AND EXISTS (
      SELECT 1 FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
    ) THEN
      SELECT queue_record.order_id, order_record.service_code, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY queue_record.position, queue_record.id LIMIT 1;
    ELSE
      SELECT queue_record.order_id, order_record.service_code, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position, queue_record.id LIMIT 1;
    END IF;

    IF v_entry.order_id IS NULL THEN
      RAISE EXCEPTION 'SwiftPress Standard queue schedule is incomplete' USING ERRCODE = '22023';
    END IF;
    v_scheduled := pg_catalog.array_append(v_scheduled, v_entry.order_id);
    v_items := v_items || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'order_id', v_entry.order_id,
      'service_code', v_entry.service_code,
      'order_type', v_entry.order_type,
      'effective_position', v_position,
      'can_start_now', v_position = 1 AND v_in_use < v_capacity,
      'start_block_reason', CASE WHEN v_position > 1 THEN 'waiting_turn'
        WHEN v_in_use >= v_capacity THEN 'capacity_full' ELSE NULL END
    ));
    IF v_entry.order_type = 'walk_in' THEN
      v_streak := v_streak + 1;
    ELSE
      v_streak := 0;
    END IF;
  END LOOP;

  RETURN pg_catalog.jsonb_build_object(
    'capacity', v_capacity, 'in_use', v_in_use,
    'available_slots', GREATEST(0, v_capacity - v_in_use),
    'items', v_items
  );
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM mr08_proc_before b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM mr08_memberships_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL
 (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_memberships_before)) THEN
 RAISE EXCEPTION 'MR-08 protected metadata changed' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
