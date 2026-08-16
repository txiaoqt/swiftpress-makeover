BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Minimum operational bridge for the Registered-Customer Book
-- Binding vertical: tracking, Processing, Ready for Claiming,
-- secure claim credential, release, Completion, and inventory.
-- ============================================================

INSERT INTO public.inventory_items (
  code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold,
  is_provisional
)
VALUES
  ('short_bond_paper', 'Short Bond Paper', 'paper', 'sheet', 'ream', 500, 1, false),
  ('long_bond_paper',  'Long Bond Paper',  'paper', 'sheet', 'ream', 500, 1, false),
  ('a4_bond_paper',    'A4 Bond Paper',    'paper', 'sheet', 'ream', 500, 1, false),
  ('binding_material', 'Binding Material', 'binding', 'piece', NULL, 1, 1, true)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.inventory_usage_rules (
  service_code, inventory_item_id, paper_size,
  consumption_basis, quantity_per_unit, is_provisional
)
SELECT 'book_binding', inventory_record.id, selector.paper_size,
       selector.consumption_basis, 1.0000, selector.is_provisional
FROM (VALUES
  ('short_bond_paper', 'short'::public.paper_size, 'per_printed_page'::public.inventory_consumption_basis, false),
  ('long_bond_paper',  'long'::public.paper_size,  'per_printed_page'::public.inventory_consumption_basis, false),
  ('a4_bond_paper',    'a4'::public.paper_size,    'per_printed_page'::public.inventory_consumption_basis, false),
  ('binding_material', NULL::public.paper_size,    'per_copy'::public.inventory_consumption_basis, true)
) AS selector(item_code, paper_size, consumption_basis, is_provisional)
JOIN public.inventory_items AS inventory_record
  ON inventory_record.code = selector.item_code
ON CONFLICT DO NOTHING;

GRANT USAGE ON TYPE
  public.claim_token_status,
  public.claim_token_invalidation_reason,
  public.release_action_type,
  public.verification_method,
  public.inventory_consumption_basis,
  public.inventory_transaction_type
TO swiftpress_function_owner;

GRANT SELECT, UPDATE ON public.orders TO swiftpress_function_owner;
GRANT SELECT, UPDATE ON public.order_files TO swiftpress_function_owner;
GRANT SELECT ON public.payments TO swiftpress_function_owner;
GRANT SELECT, INSERT, UPDATE ON public.claim_tokens TO swiftpress_function_owner;
GRANT SELECT, INSERT ON public.release_records TO swiftpress_function_owner;
GRANT SELECT ON public.inventory_items TO swiftpress_function_owner;
GRANT SELECT, UPDATE ON public.branch_inventory TO swiftpress_function_owner;
GRANT SELECT ON public.inventory_usage_rules TO swiftpress_function_owner;
GRANT SELECT, INSERT ON public.inventory_transactions TO swiftpress_function_owner;

GRANT USAGE, SELECT ON SEQUENCE
  public.release_records_id_seq,
  public.inventory_transactions_id_seq
TO swiftpress_function_owner;

ALTER TABLE public.claim_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.release_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_usage_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_transactions ENABLE ROW LEVEL SECURITY;

CREATE POLICY payments_operations_owner_select
ON public.payments FOR SELECT TO swiftpress_function_owner
USING (
  EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = payments.order_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

CREATE POLICY orders_operations_owner_update
ON public.orders FOR UPDATE TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id))
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE POLICY order_files_operations_owner_update
ON public.order_files FOR UPDATE TO swiftpress_function_owner
USING (
  order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_files.order_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
)
WITH CHECK (
  order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_files.order_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

CREATE POLICY order_files_customer_order_owner_select
ON public.order_files FOR SELECT TO swiftpress_function_owner
USING (
  order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_files.order_id
      AND order_record.customer_id = public.current_profile_id()
      AND order_record.order_type = 'registered'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY notifications_operations_owner_insert
ON public.notifications FOR INSERT TO swiftpress_function_owner
WITH CHECK (
  order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = notifications.order_id
      AND order_record.customer_id = notifications.customer_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

CREATE POLICY claim_tokens_operations_owner_all
ON public.claim_tokens FOR ALL TO swiftpress_function_owner
USING (
  EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = claim_tokens.order_id
      AND (
        public.is_branch_admin_for(order_record.branch_id)
        OR (order_record.customer_id = public.current_profile_id()
            AND public.current_user_role() = 'customer')
      )
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = claim_tokens.order_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

CREATE POLICY release_records_operations_owner_select
ON public.release_records FOR SELECT TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id));

CREATE POLICY release_records_operations_owner_insert
ON public.release_records FOR INSERT TO swiftpress_function_owner
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE POLICY branch_inventory_operations_owner_all
ON public.branch_inventory FOR ALL TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id))
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE POLICY inventory_usage_rules_operations_owner_select
ON public.inventory_usage_rules FOR SELECT TO swiftpress_function_owner
USING (is_active = true);

CREATE POLICY inventory_transactions_operations_owner_select
ON public.inventory_transactions FOR SELECT TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id));

CREATE POLICY inventory_transactions_operations_owner_insert
ON public.inventory_transactions FOR INSERT TO swiftpress_function_owner
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE FUNCTION public.get_registered_customer_orders()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress orders require an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'id', order_record.id,
      'order_reference', order_record.order_reference,
      'service_display_name', order_record.service_display_name_snapshot,
      'status', order_record.status,
      'total_amount', order_record.total_amount,
      'total_pages', order_record.total_pages,
      'created_at', order_record.created_at,
      'earliest_ready_at', estimate_record.earliest_ready_at,
      'estimate_status', estimate_record.status
    ) ORDER BY order_record.created_at DESC
  ), '[]'::jsonb)
  INTO v_result
  FROM public.orders AS order_record
  LEFT JOIN public.order_estimates AS estimate_record
    ON estimate_record.order_id = order_record.id
  WHERE order_record.customer_id = public.current_profile_id()
    AND order_record.order_type = 'registered';

  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.get_registered_customer_order_detail(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress order details require an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'id', order_record.id,
    'order_reference', order_record.order_reference,
    'status', order_record.status,
    'service_code', order_record.service_code,
    'service_display_name', order_record.service_display_name_snapshot,
    'branch_name', branch_record.name,
    'quantity', order_record.quantity,
    'paper_size', order_record.paper_size,
    'total_pages', order_record.total_pages,
    'total_amount', order_record.total_amount,
    'created_at', order_record.created_at,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'ready_at', order_record.ready_at,
    'completed_at', order_record.completed_at,
    'estimate', CASE WHEN estimate_record.order_id IS NULL THEN NULL ELSE
      pg_catalog.jsonb_build_object(
        'status', estimate_record.status,
        'earliest_ready_at', estimate_record.earliest_ready_at,
        'latest_ready_at', estimate_record.latest_ready_at,
        'unavailable_reason', estimate_record.unavailable_reason
      ) END,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', file_record.id,
        'original_file_name', file_record.original_file_name,
        'page_count', file_record.page_count,
        'created_at', file_record.created_at
      ) ORDER BY file_record.file_sequence)
      FROM public.order_files AS file_record
      WHERE file_record.order_id = order_record.id
    ), '[]'::jsonb),
    'history', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'from_status', history_record.from_status,
        'to_status', history_record.to_status,
        'changed_at', history_record.changed_at,
        'reason', history_record.reason
      ) ORDER BY history_record.changed_at)
      FROM public.order_status_history AS history_record
      WHERE history_record.order_id = order_record.id
    ), '[]'::jsonb),
    'cost_items', order_record.pricing_snapshot -> 'cost_items'
  ) INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record ON branch_record.id = order_record.branch_id
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  WHERE order_record.id = p_order_id
    AND order_record.customer_id = public.current_profile_id()
    AND order_record.order_type = 'registered';

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.get_branch_book_binding_queue()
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
    RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', order_record.id,
    'order_reference', order_record.order_reference,
    'customer_name', order_record.customer_display_name_snapshot,
    'status', order_record.status,
    'quantity', order_record.quantity,
    'total_pages', order_record.total_pages,
    'position', queue_record.position,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'earliest_ready_at', estimate_record.earliest_ready_at
  ) ORDER BY
    CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,
    queue_record.position NULLS FIRST), '[]'::jsonb)
  INTO v_result
  FROM public.orders AS order_record
  LEFT JOIN public.queue_entries AS queue_record
    ON queue_record.order_id = order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id = order_record.id
  WHERE order_record.branch_id = v_branch_id
    AND order_record.service_code = 'book_binding'
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN ('confirmed', 'processing', 'ready_for_claiming');

  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.start_next_book_binding_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_expected_order_id uuid;
  v_duration integer;
  v_walk_in_streak integer := 0;
  v_recent record;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0));

  IF EXISTS (
    SELECT 1 FROM public.orders
    WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND status = 'processing'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Standard lane already has a Processing order'
      USING ERRCODE = '55000';
  END IF;

  FOR v_recent IN
    SELECT order_type
    FROM public.orders
    WHERE branch_id = v_branch_id
      AND queue_lane = 'standard'
      AND processing_started_at IS NOT NULL
    ORDER BY processing_started_at DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_walk_in_streak := v_walk_in_streak + 1;
  END LOOP;

  IF v_walk_in_streak >= 5 AND EXISTS (
    SELECT 1 FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard'
      AND queue_record.removed_at IS NULL AND order_record.status='confirmed'
      AND order_record.order_type='registered'
  ) THEN
    SELECT queue_record.order_id INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard'
      AND queue_record.removed_at IS NULL AND order_record.status='confirmed'
      AND order_record.order_type='registered'
    ORDER BY queue_record.position LIMIT 1 FOR UPDATE OF queue_record;
  ELSE
    SELECT queue_record.order_id INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard'
      AND queue_record.removed_at IS NULL AND order_record.status='confirmed'
    ORDER BY CASE WHEN order_record.order_type='walk_in' THEN 0 ELSE 1 END,
      queue_record.position
    LIMIT 1 FOR UPDATE OF queue_record;
  END IF;

  IF v_expected_order_id IS NULL OR v_expected_order_id <> p_order_id THEN
    RAISE EXCEPTION 'Only the next eligible Standard order may start Processing'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1 FROM public.orders
  WHERE id = p_order_id AND branch_id = v_branch_id
    AND service_code = 'book_binding' AND status = 'confirmed'
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE = 'P0002'; END IF;

  UPDATE public.orders SET status = 'processing', processing_started_at = v_now WHERE id = p_order_id;
  INSERT INTO public.order_status_history (order_id, from_status, to_status, actor_type, changed_by, reason, changed_at)
  VALUES (p_order_id, 'confirmed', 'processing', 'admin', public.current_profile_id(), 'Production started', v_now);

  UPDATE public.queue_entries SET removed_at = v_now, removal_reason = 'processing_started'
  WHERE order_id = p_order_id AND removed_at IS NULL;

  UPDATE public.queue_entries SET position = position + 1000000
  WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL;
  WITH normalized AS (
    SELECT id, pg_catalog.row_number() OVER (ORDER BY position)::integer AS next_position
    FROM public.queue_entries
    WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL
  )
  UPDATE public.queue_entries AS queue_record
  SET position = normalized.next_position
  FROM normalized WHERE normalized.id = queue_record.id;

  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);
  v_duration := public.swiftpress_order_duration_seconds(p_order_id);
  IF v_duration IS NULL THEN
    INSERT INTO public.order_estimates (order_id, branch_id, queue_lane, calculation_mode, status,
      queue_wait_seconds, job_duration_seconds, unavailable_reason, calculation_snapshot, calculated_at)
    VALUES (p_order_id, v_branch_id, 'standard', 'queue_based', 'unavailable', 0, 0,
      'missing_etc_baseline', '{}'::jsonb, v_now)
    ON CONFLICT (order_id) DO UPDATE SET status='unavailable', earliest_ready_at=NULL,
      latest_ready_at=NULL, unavailable_reason='missing_etc_baseline', calculated_at=v_now;
  ELSE
    INSERT INTO public.order_estimates (order_id, branch_id, queue_lane, calculation_mode, status,
      queue_wait_seconds, job_duration_seconds, earliest_ready_at, latest_ready_at,
      calculation_snapshot, calculated_at)
    VALUES (p_order_id, v_branch_id, 'standard', 'queue_based', 'available', 0, v_duration,
      v_now + pg_catalog.make_interval(secs => v_duration),
      v_now + pg_catalog.make_interval(secs => v_duration),
      pg_catalog.jsonb_build_object('processing_started_at', v_now, 'job_duration_seconds', v_duration), v_now)
    ON CONFLICT (order_id) DO UPDATE SET status='available', queue_wait_seconds=0,
      job_duration_seconds=v_duration, earliest_ready_at=EXCLUDED.earliest_ready_at,
      latest_ready_at=EXCLUDED.latest_ready_at, unavailable_reason=NULL,
      calculation_snapshot=EXCLUDED.calculation_snapshot, calculated_at=v_now;
  END IF;

  RETURN pg_catalog.jsonb_build_object('order_id', p_order_id, 'status', 'processing');
END;
$function$;

CREATE FUNCTION public.mark_book_binding_order_ready(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_token text;
  v_hash text;
  v_fingerprint text;
  v_encryption_key text;
BEGIN
  SELECT * INTO v_order FROM public.orders
  WHERE id = p_order_id AND status = 'processing' AND service_code = 'book_binding'
  FOR UPDATE;

  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN
    RAISE EXCEPTION 'SwiftPress Ready transition is unavailable' USING ERRCODE = '42501';
  END IF;

  v_encryption_key := pg_catalog.current_setting('app.settings.jwt_secret', true);
  IF v_encryption_key IS NULL OR pg_catalog.length(v_encryption_key) < 32 THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption is not configured' USING ERRCODE = '55000';
  END IF;

  v_token := pg_catalog.lpad((100000 + ((('x' || pg_catalog.encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 900000)))::text, 6, '0');
  v_hash := extensions.crypt(v_token, extensions.gen_salt('bf', 10));
  v_fingerprint := pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token, 'sha256'), 'hex'), 1, 12);

  UPDATE public.orders SET status='ready_for_claiming', ready_at=v_now WHERE id=p_order_id;
  DELETE FROM public.order_estimates WHERE order_id=p_order_id;
  INSERT INTO public.order_status_history (order_id, from_status, to_status, actor_type, changed_by, reason, changed_at)
  VALUES (p_order_id, 'processing', 'ready_for_claiming', 'admin', public.current_profile_id(), 'Production completed', v_now);
  INSERT INTO public.claim_tokens (
    order_id, generation_number, status, token_hash, encrypted_token,
    token_fingerprint, generated_by
  ) VALUES (
    p_order_id, 1, 'active', v_hash,
    pg_catalog.encode(extensions.pgp_sym_encrypt(v_token, v_encryption_key, 'cipher-algo=aes256,compress-algo=0'), 'base64'),
    v_fingerprint, public.current_profile_id()
  );
  INSERT INTO public.notifications (customer_id, order_id, type, title, body, data)
  VALUES (v_order.customer_id, p_order_id, 'ready_for_claiming', 'Order ready for claiming',
    'Your Book Binding order is ready. Open the order to view your secure claim PIN.',
    pg_catalog.jsonb_build_object('order_reference', v_order.order_reference));

  RETURN pg_catalog.jsonb_build_object('order_id', p_order_id, 'status', 'ready_for_claiming');
END;
$function$;

CREATE FUNCTION public.get_registered_customer_claim_token(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb; v_key text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress claim token requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;
  v_key := pg_catalog.current_setting('app.settings.jwt_secret', true);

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
    AND order_record.status='ready_for_claiming';

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress claim token is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.release_book_binding_order(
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
  v_rule_count integer := 0;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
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

  FOR v_rule IN
    SELECT usage_record.id, usage_record.inventory_item_id,
           usage_record.consumption_basis, usage_record.quantity_per_unit,
           usage_record.is_provisional, inventory_record.code
    FROM public.inventory_usage_rules AS usage_record
    JOIN public.inventory_items AS inventory_record ON inventory_record.id=usage_record.inventory_item_id
    WHERE usage_record.service_code='book_binding'
      AND usage_record.is_active=true AND inventory_record.is_active=true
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
$function$;

REVOKE ALL ON FUNCTION
  public.get_registered_customer_orders(),
  public.get_registered_customer_order_detail(uuid),
  public.get_branch_book_binding_queue(),
  public.start_next_book_binding_order(uuid),
  public.mark_book_binding_order_ready(uuid),
  public.get_registered_customer_claim_token(uuid),
  public.release_book_binding_order(uuid, text, public.verification_method)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.get_registered_customer_orders(),
  public.get_registered_customer_order_detail(uuid),
  public.get_registered_customer_claim_token(uuid),
  public.get_branch_book_binding_queue(),
  public.start_next_book_binding_order(uuid),
  public.mark_book_binding_order_ready(uuid),
  public.release_book_binding_order(uuid, text, public.verification_method)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
ALTER FUNCTION public.get_registered_customer_orders() OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_registered_customer_order_detail(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_branch_book_binding_queue() OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.start_next_book_binding_order(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.mark_book_binding_order_ready(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_registered_customer_claim_token(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.release_book_binding_order(uuid, text, public.verification_method) OWNER TO swiftpress_function_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
