BEGIN;

SET ROLE postgres;

GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT swiftpress_function_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

GRANT swiftpress_function_owner TO swiftpress_registered_order_owner
WITH INHERIT FALSE, SET TRUE;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_bw_print_analysis_results(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
  v_result jsonb;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'file_id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'validation_status', file_record.validation_status,
          'analysis', CASE WHEN analysis_record.id IS NULL THEN NULL ELSE
            pg_catalog.jsonb_build_object(
              'status', analysis_record.status,
              'total_pages', analysis_record.total_pages,
              'pages', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                  pg_catalog.jsonb_build_object(
                    'page_number', page_record.page_number,
                    'tier_code_snapshot', page_record.tier_code_snapshot,
                    'tier_name_snapshot', page_record.tier_name_snapshot,
                    'has_graphic', page_record.has_graphic,
                    'black_coverage_pct', page_record.black_coverage_pct,
                    'is_blank', page_record.analysis_payload->'is_blank',
                    'commercial_coverage_pct', page_record.analysis_payload->'commercial_coverage_pct',
                    'visual_content_state', page_record.analysis_payload->>'visual_content_state',
                    'visual_content_union_pct', page_record.analysis_payload->'visual_content_union_pct',
                    'visual_only', page_record.analysis_payload->'visual_only',
                    'logo_state', page_record.analysis_payload->>'logo_state'
                  ) ORDER BY page_record.page_number
                )
                FROM public.file_page_analyses AS page_record
                WHERE page_record.file_analysis_id = analysis_record.id
              ), '[]'::jsonb)
            )
          END
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      LEFT JOIN public.file_analyses AS analysis_record
        ON analysis_record.file_id = file_record.id
       AND analysis_record.service_code = 'bw_print'
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_profile_id
    AND submission_record.service_code = 'bw_print'
    AND submission_record.order_type = 'registered'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(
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
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary'
      USING ERRCODE = '42501';
  END IF;

  IF p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos <= 0
     OR p_paid_at IS NULL
     OR p_event_id IS NULL
     OR pg_catalog.btrim(p_event_id) = '' THEN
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
    SELECT id, order_reference
    INTO v_order_id, v_order_reference
    FROM public.orders
    WHERE id = v_payment.order_id;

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

  IF v_submission.service_code = 'colored_print' THEN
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
       OR v_source <> v_printable + v_blank
       OR v_printable <> v_mono + v_color
       OR v_submission.total_pages IS DISTINCT FROM v_source THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT full_name INTO v_customer_name
  FROM public.profiles
  WHERE id = v_submission.customer_id
    AND role = 'customer'
    AND is_active;

  SELECT display_name INTO v_service_name
  FROM public.services
  WHERE code = v_submission.service_code;

  IF v_customer_name IS NULL OR v_service_name IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_order_id := pg_catalog.gen_random_uuid();
  v_order_reference := 'ORD-'
    || pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYY')
    || '-'
    || pg_catalog.upper(pg_catalog.substr(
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
    ),
    p_paid_at, p_paid_at
  );

  UPDATE public.order_files
  SET order_id = v_order_id
  WHERE submission_id = v_submission.id
    AND deleted_at IS NULL
    AND order_id IS NULL;

  INSERT INTO public.order_status_history(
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

  INSERT INTO public.queue_entries(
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

  INSERT INTO public.notifications(customer_id, order_id, type, title, body, data)
  VALUES (
    v_submission.customer_id,
    v_order_id,
    'confirmed',
    'Order confirmed',
    pg_catalog.format(
      'Your %s order has been paid and added to the Standard queue.',
      v_service_name
    ),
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

CREATE OR REPLACE FUNCTION public.proceed_registered_customer_bw_print_submission(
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
    AND service_code = 'bw_print';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'bw_print'
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_cost_preview :=
    public.calculate_registered_customer_bw_print_cost(p_submission_id);

  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'bw_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_cost_preview->'calculation_snapshot'->>'version' IS DISTINCT FROM '4'
     OR v_cost_preview->'calculation_snapshot'->>'service_code' IS DISTINCT FROM 'bw_print'
     OR v_cost_preview->'calculation_snapshot'->>'algorithm_version'
       IS DISTINCT FROM 'bw-printable-visual-v8'
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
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
    AND service_code = 'bw_print'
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
    RAISE EXCEPTION 'SwiftPress B&W submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_colored_print_cost_preview(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
  v_result jsonb;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Colored preview requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'service', pg_catalog.jsonb_build_object(
      'code', service_record.code,
      'display_name', service_record.display_name
    ),
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'paper_stock_display_name', submission_record.calculation_snapshot->>'paper_stock_display_name',
    'quantity', submission_record.quantity,
    'total_pages', submission_record.total_pages,
    'printable_pages', (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer,
    'blank_pages', (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration,
    'calculation_snapshot', submission_record.calculation_snapshot,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'mime_type', file_record.mime_type,
          'page_count', file_record.page_count,
          'has_preview', file_record.preview_object_path IS NOT NULL
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
      )
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', cost_record.id,
          'item_type', cost_record.item_type,
          'description', cost_record.description,
          'quantity', cost_record.quantity,
          'unit_amount', cost_record.unit_amount,
          'line_amount', cost_record.line_amount,
          'is_provisional_snapshot', cost_record.is_provisional_snapshot,
          'metadata', cost_record.metadata
        ) ORDER BY cost_record.id
      )
      FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'finishing_amount', submission_record.finishing_amount,
    'total_amount', submission_record.total_amount
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_profile_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.order_type = 'registered'
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.total_pages IS NOT NULL
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot) = 'object'
    AND submission_record.calculation_snapshot->>'version' = '5'
    AND submission_record.calculation_snapshot->>'service_code' = 'colored_print'
    AND submission_record.calculation_snapshot->>'algorithm_version' = 'colored-printable-color-v5'
    AND submission_record.calculation_snapshot->>'branch_id' = submission_record.branch_id::text
    AND submission_record.calculation_snapshot->>'paper_size' = submission_record.paper_size::text
    AND submission_record.calculation_snapshot->>'paper_stock'
      IS NOT DISTINCT FROM submission_record.colored_paper_stock::text
    AND submission_record.calculation_snapshot->>'copies' = submission_record.quantity::text
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'source_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'printable_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'blank_pages_skipped_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'monochrome_pages_per_copy') = 'number'
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'actual_color_pages_per_copy') = 'number'
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer > 0
    AND (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer >= 0
    AND (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'blank_pages_skipped_per_copy')::integer
    AND (submission_record.calculation_snapshot->>'printable_pages_per_copy')::integer
      = (submission_record.calculation_snapshot->>'monochrome_pages_per_copy')::integer
        + (submission_record.calculation_snapshot->>'actual_color_pages_per_copy')::integer
    AND submission_record.total_pages
      = (submission_record.calculation_snapshot->>'source_pages_per_copy')::integer;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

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
  v_color integer;
BEGIN
  IF TG_TABLE_NAME = 'order_submissions' THEN
    IF NEW.service_code <> 'colored_print' OR NEW.status <> 'payment_pending' THEN
      RETURN NEW;
    END IF;
    v_submission := NEW;
  ELSIF TG_TABLE_NAME = 'payments' THEN
    IF pg_catalog.current_setting('request.jwt.claims', true) IS NULL THEN
      RETURN NEW;
    END IF;
    SELECT * INTO v_submission
    FROM public.order_submissions
    WHERE id = NEW.submission_id;
  ELSIF TG_TABLE_NAME = 'orders' THEN
    IF pg_catalog.current_setting('request.jwt.claims', true) IS NULL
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
     OR v_snapshot->>'version' IS DISTINCT FROM '5'
     OR v_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
     OR v_snapshot->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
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
     OR v_source <> v_printable + v_blank
     OR v_printable <> v_mono + v_color
     OR v_submission.total_pages IS DISTINCT FROM v_source THEN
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

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_bw_print_cost(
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
  v_page record;
  v_rate record;
  v_file_count integer;
  v_active_file_count integer;
  v_total_pages integer;
  v_evidence_page_count integer;
  v_page_subtotal numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files_snapshot jsonb;
  v_page_work jsonb;
  v_pages_snapshot jsonb;
  v_finishing_snapshot jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_description text;
  v_visual_tier_code text;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W costing requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND service_code = 'bw_print'
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity <= 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.sum(file_record.page_count) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
        AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
    )
  INTO v_file_count, v_active_file_count, v_total_pages, v_files_snapshot
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'bw_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count IS NULL OR v_file_count = 0
     OR v_file_count <> v_active_file_count
     OR v_total_pages IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    COALESCE(pg_catalog.bool_or(
      page_record.black_coverage_pct IS NULL
      OR page_record.analysis_payload->>'algorithm_version'
        IS DISTINCT FROM 'bw-printable-visual-v8'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')
        IS DISTINCT FROM 'boolean'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'logo_coverage_pct')
        IS DISTINCT FROM 'number'
      OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only')
        IS DISTINCT FROM 'boolean'
      OR page_record.analysis_payload->>'visual_content_state'
        NOT IN ('DETECTED', 'NOT_DETECTED')
      OR page_record.analysis_payload->>'logo_state'
        NOT IN ('DETECTED', 'NOT_DETECTED', 'UNCERTAIN')
      OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
      OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric NOT BETWEEN 0 AND 100
      OR (
        page_record.analysis_payload->>'logo_state' = 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <= 0
      )
      OR (
        page_record.analysis_payload->>'logo_state' <> 'DETECTED'
        AND (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'true'
        AND (
          tier_record.tier_code <> 'bw_blank'
          OR tier_record.trigger_type <> 'blank_content'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'visual_content_union_pct')::numeric <> 0
          OR (page_record.analysis_payload->>'logo_coverage_pct')::numeric <> 0
          OR page_record.analysis_payload->>'visual_only' <> 'false'
          OR page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          OR page_record.analysis_payload->>'logo_state' <> 'NOT_DETECTED'
        )
      )
      OR (
        page_record.analysis_payload->>'is_blank' = 'false'
        AND (
          tier_record.tier_code NOT IN ('bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole')
          OR tier_record.trigger_type <> 'percentage_range'
          OR (page_record.analysis_payload->>'commercial_coverage_pct')::numeric
            NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'true'
        AND (
          page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
          OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
        )
      )
      OR (
        page_record.analysis_payload->>'visual_only' = 'false'
        AND CASE
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 8.57 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 13.29 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'QUARTER_VISUAL'
          WHEN (page_record.analysis_payload->>'visual_content_union_pct')::numeric <= 19.95 THEN
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'MEDIUM_VISUAL'
          ELSE
            page_record.analysis_payload->>'visual_content_state' <> 'DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS DISTINCT FROM 'WHOLE_VISUAL'
        END
      )
    ), false),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'coverage_tier_id', page_record.coverage_tier_id,
        'tier_code_snapshot', page_record.tier_code_snapshot,
        'tier_name_snapshot', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number
      ) ORDER BY file_record.file_sequence, page_record.page_number
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'page_number', page_record.page_number,
        'tier_code', page_record.tier_code_snapshot,
        'tier_name', page_record.tier_name_snapshot,
        'black_coverage_pct', page_record.black_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_evidence_page_count, v_invalid_evidence, v_page_work, v_pages_snapshot
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'bw_print'
   AND analysis_record.status = 'completed'
   AND analysis_record.summary->>'algorithm_version' = 'bw-printable-visual-v8'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
   AND file_record.order_id IS NULL
   AND file_record.deleted_at IS NULL
   AND file_record.validation_status = 'valid'
   AND file_record.sha256_hex IS NOT NULL
  JOIN public.coverage_tiers AS tier_record
    ON tier_record.id = page_record.coverage_tier_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_evidence_page_count IS DISTINCT FROM v_total_pages OR v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress B&W v8 pricing evidence is incomplete or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      coverage_tier_id uuid,
      tier_code_snapshot text,
      tier_name_snapshot text,
      black_coverage_pct numeric,
      analysis_payload jsonb,
      original_file_name text,
      file_sequence integer,
      page_number integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'is_blank' = 'true' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code = 'bw_blank'
        AND tier_record.trigger_type = 'blank_content';

      IF NOT FOUND OR v_rate.amount <> 0 THEN
        RAISE EXCEPTION 'SwiftPress B&W Blank rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - Blank', v_page.original_file_name, v_page.page_number
      );
    ELSE
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id = v_page.coverage_tier_id
        AND rate_record.is_active
        AND tier_record.is_active
        AND tier_record.tier_code IN ('bw_minimum','bw_quarter','bw_half','bw_whole');

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W base price rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      v_description := pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name, v_page.page_number, v_page.tier_name_snapshot
      );
    END IF;

    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
      v_description, v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.tier_code_snapshot,
        'coverage_pct', (v_page.analysis_payload->>'commercial_coverage_pct')::numeric,
        'coverage_basis', CASE
          WHEN v_page.analysis_payload->>'is_blank' = 'true' THEN 'blank'
          WHEN v_page.analysis_payload->>'visual_only' = 'true' THEN 'visual_only'
          ELSE 'text'
        END,
        'file_sequence', v_page.file_sequence,
        'page_number', v_page.page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code := CASE v_page.analysis_payload->>'visual_surcharge_tier'
        WHEN 'QUARTER_VISUAL' THEN 'bw_visual_quarter'
        WHEN 'MEDIUM_VISUAL' THEN 'bw_visual_medium'
        WHEN 'WHOLE_VISUAL' THEN 'bw_visual_whole'
        ELSE NULL
      END;

      IF v_visual_tier_code IS NULL THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge classification is invalid'
          USING ERRCODE = '55000';
      END IF;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = v_visual_tier_code
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W visual surcharge rate is unavailable'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          '%s - Page %s - %s surcharge',
          v_page.original_file_name,
          v_page.page_number,
          CASE v_visual_tier_code
            WHEN 'bw_visual_quarter' THEN 'Quarter visual'
            WHEN 'bw_visual_medium' THEN 'Medium visual'
            ELSE 'Whole visual'
          END
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'visual_content',
          'visual_tier', v_page.analysis_payload->>'visual_surcharge_tier',
          'coverage_pct', (v_page.analysis_payload->>'visual_content_union_pct')::numeric
        )
      );
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'is_blank' = 'false'
       AND v_page.analysis_payload->>'visual_only'='false'
       AND v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code = 'bw_print'
        AND rate_record.paper_size IS NULL
        AND rate_record.is_active
        AND tier_record.tier_code = 'bw_logo'
        AND tier_record.is_active;

      IF NOT FOUND OR v_rate.amount <> 2.00 THEN
        RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable or inconsistent'
          USING ERRCODE = '55000';
      END IF;

      INSERT INTO public.submission_cost_items(
        submission_id, item_type, service_code, file_page_analysis_id,
        document_print_rate_id, description, quantity, unit_amount,
        is_provisional_snapshot, metadata
      ) VALUES (
        p_submission_id, 'document_page', 'bw_print', v_page.id, v_rate.id,
        pg_catalog.format(
          '%s - Page %s - Logo', v_page.original_file_name, v_page.page_number
        ),
        v_submission.quantity, v_rate.amount, v_rate.is_provisional,
        pg_catalog.jsonb_build_object(
          'component', 'logo',
          'coverage_pct', (v_page.analysis_payload->>'logo_coverage_pct')::numeric
        )
      );
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1
    FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id = p_submission_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code = finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable'
      USING ERRCODE = '55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*, rate_record.id AS rate_id,
      rate_record.amount, rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_record.finishing_code
     AND rate_record.is_active
    WHERE finishing_record.submission_id = p_submission_id
    ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'bw_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'), 0),
    COALESCE(pg_catalog.sum(line_amount) FILTER (
      WHERE item_type IN ('staple', 'folder', 'lamination')
    ), 0)
  INTO v_page_subtotal, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id
    ),
    '[]'::jsonb
  )
  INTO v_finishing_snapshot
  FROM public.submission_finishing_items AS finishing_record
  WHERE finishing_record.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_total_pages,
      subtotal_amount = v_page_subtotal,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_subtotal + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version',4,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'bw_print',
        'algorithm_version', 'bw-printable-visual-v8',
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'copies', v_submission.quantity,
        'total_pages_per_copy', v_total_pages,
        'files', v_files_snapshot,
        'page_analyses', v_pages_snapshot,
        'finishing_items', v_finishing_snapshot,
        'subtotal_amount', v_page_subtotal,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_subtotal + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
END;
$function$;

ALTER FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
OWNER TO swiftpress_function_owner;

SET ROLE postgres;

REVOKE ALL ON FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid)
TO authenticated;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;

REVOKE swiftpress_registered_order_owner FROM postgres
GRANTED BY postgres;

REVOKE swiftpress_function_owner FROM postgres
GRANTED BY postgres;

REVOKE swiftpress_function_owner FROM swiftpress_registered_order_owner
GRANTED BY postgres;

RESET ROLE;

COMMIT;
