BEGIN;

-- BA-6 extends the existing protected inventory authority with manual
-- adjustments and a branch-scoped, safe transaction-ledger reader.

GRANT SELECT (order_id, release_record_id)
ON public.inventory_transactions
TO swiftpress_function_owner;

CREATE FUNCTION public.adjust_branch_inventory(
  p_inventory_item_id uuid,
  p_quantity_delta numeric,
  p_idempotency_key text,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_item record;
  v_existing public.inventory_transactions%ROWTYPE;
  v_before numeric(14,4);
  v_after numeric;
  v_reason text;
BEGIN
  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF v_actor_id IS NULL
     OR v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress inventory adjustment requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_inventory_item_id IS NULL THEN
    RAISE EXCEPTION 'Select an inventory item to adjust'
      USING ERRCODE = '22023';
  END IF;

  IF p_quantity_delta IS NULL
     OR p_quantity_delta::text IN ('NaN', 'Infinity', '-Infinity')
     OR p_quantity_delta = 0
     OR p_quantity_delta <> pg_catalog.round(p_quantity_delta, 4)
     OR pg_catalog.abs(p_quantity_delta) > 9999999999.9999 THEN
    RAISE EXCEPTION 'Adjustment must be a finite nonzero number with no more than four decimal places'
      USING ERRCODE = '22023';
  END IF;

  IF p_idempotency_key IS NULL
     OR p_idempotency_key !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$' THEN
    RAISE EXCEPTION 'Adjustment request identifier is invalid'
      USING ERRCODE = '22023';
  END IF;

  v_reason := pg_catalog.btrim(p_reason);
  IF v_reason IS NULL OR v_reason = '' THEN
    RAISE EXCEPTION 'Adjustment reason is required'
      USING ERRCODE = '22023';
  END IF;

  IF pg_catalog.char_length(v_reason) > 200 THEN
    RAISE EXCEPTION 'Adjustment reason must be 200 characters or fewer'
      USING ERRCODE = '22023';
  END IF;

  SELECT item.id, item.code, item.display_name, item.base_unit
  INTO v_item
  FROM public.inventory_items AS item
  WHERE item.id = p_inventory_item_id
    AND item.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The selected inventory item is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT balance.quantity_on_hand
  INTO v_before
  FROM public.branch_inventory AS balance
  WHERE balance.branch_id = v_branch_id
    AND balance.inventory_item_id = p_inventory_item_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The selected inventory item is unavailable for this branch'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    transaction_record.transaction_type,
    transaction_record.branch_id,
    transaction_record.inventory_item_id,
    transaction_record.performed_by,
    transaction_record.quantity_delta,
    transaction_record.reason,
    transaction_record.quantity_before,
    transaction_record.quantity_after
  INTO
    v_existing.transaction_type,
    v_existing.branch_id,
    v_existing.inventory_item_id,
    v_existing.performed_by,
    v_existing.quantity_delta,
    v_existing.reason,
    v_existing.quantity_before,
    v_existing.quantity_after
  FROM public.inventory_transactions AS transaction_record
  WHERE transaction_record.idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing.transaction_type = 'manual_adjustment'::public.inventory_transaction_type
       AND v_existing.branch_id = v_branch_id
       AND v_existing.inventory_item_id = p_inventory_item_id
       AND v_existing.performed_by = v_actor_id
       AND v_existing.quantity_delta = p_quantity_delta
       AND v_existing.reason = v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'inventory_item_id', v_item.id,
        'code', v_item.code,
        'display_name', v_item.display_name,
        'base_unit', v_item.base_unit,
        'quantity_before', v_existing.quantity_before,
        'quantity_adjusted', v_existing.quantity_delta,
        'quantity_on_hand', v_existing.quantity_after,
        'already_applied', true
      );
    END IF;

    RAISE EXCEPTION 'Adjustment request identifier has already been used'
      USING ERRCODE = '23505';
  END IF;

  v_after := v_before + p_quantity_delta;
  IF v_after < 0 THEN
    RAISE EXCEPTION 'Adjustment cannot reduce inventory below zero'
      USING ERRCODE = '22003';
  END IF;

  IF v_after > 9999999999.9999 THEN
    RAISE EXCEPTION 'Adjustment exceeds the supported inventory balance'
      USING ERRCODE = '22003';
  END IF;

  UPDATE public.branch_inventory
  SET quantity_on_hand = v_after
  WHERE branch_id = v_branch_id
    AND inventory_item_id = p_inventory_item_id;

  INSERT INTO public.inventory_transactions (
    branch_id,
    inventory_item_id,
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
    v_branch_id,
    p_inventory_item_id,
    'manual_adjustment',
    p_quantity_delta,
    v_before,
    v_after,
    v_actor_id,
    p_idempotency_key,
    v_reason,
    pg_catalog.jsonb_build_object('source', 'branch_inventory_adjustment_ui')
  );

  RETURN pg_catalog.jsonb_build_object(
    'inventory_item_id', v_item.id,
    'code', v_item.code,
    'display_name', v_item.display_name,
    'base_unit', v_item.base_unit,
    'quantity_before', v_before,
    'quantity_adjusted', p_quantity_delta,
    'quantity_on_hand', v_after,
    'already_applied', false
  );
END;
$function$;

COMMENT ON FUNCTION public.adjust_branch_inventory(uuid, numeric, text, text) IS
  'Atomically applies an idempotent signed correction to the authenticated Branch Admin assigned-branch balance and appends one manual-adjustment ledger row.';

CREATE FUNCTION public.get_branch_inventory_transactions(p_page integer DEFAULT 1)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_page integer;
  v_total bigint;
  v_items jsonb;
BEGIN
  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF v_actor_id IS NULL
     OR v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress inventory transactions requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;

  SELECT pg_catalog.count(*)
  INTO v_total
  FROM public.inventory_transactions AS transaction_record
  WHERE transaction_record.branch_id = v_branch_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'inventory_item_id', page_record.inventory_item_id,
        'item_display_name', page_record.display_name,
        'item_code', page_record.code,
        'base_unit', page_record.base_unit,
        'transaction_type', page_record.transaction_type,
        'quantity_delta', page_record.quantity_delta,
        'quantity_before', page_record.quantity_before,
        'quantity_after', page_record.quantity_after,
        'actor_source', CASE
          WHEN page_record.transaction_type = 'automatic_deduction'::public.inventory_transaction_type
            THEN 'Release engine'
          ELSE 'Branch Admin'
        END,
        'order_id', page_record.order_id,
        'release_record_id', page_record.release_record_id,
        'reason', page_record.reason,
        'created_at', page_record.created_at
      )
      ORDER BY page_record.created_at DESC, page_record.id DESC
    ),
    '[]'::jsonb
  )
  INTO v_items
  FROM (
    SELECT
      transaction_record.id,
      transaction_record.inventory_item_id,
      item.display_name,
      item.code,
      item.base_unit,
      transaction_record.transaction_type,
      transaction_record.quantity_delta,
      transaction_record.quantity_before,
      transaction_record.quantity_after,
      transaction_record.order_id,
      transaction_record.release_record_id,
      transaction_record.reason,
      transaction_record.created_at
    FROM public.inventory_transactions AS transaction_record
    JOIN public.inventory_items AS item
      ON item.id = transaction_record.inventory_item_id
    WHERE transaction_record.branch_id = v_branch_id
    ORDER BY transaction_record.created_at DESC, transaction_record.id DESC
    LIMIT 25 OFFSET ((v_page::bigint - 1) * 25)
  ) AS page_record;

  RETURN pg_catalog.jsonb_build_object(
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE
      WHEN v_total = 0 THEN 0
      ELSE pg_catalog.ceil(v_total / 25.0)::integer
    END
  );
END;
$function$;

COMMENT ON FUNCTION public.get_branch_inventory_transactions(integer) IS
  'Returns a safe, newest-first 25-row page of inventory movements for the authenticated Branch Admin assigned branch.';

REVOKE ALL
ON FUNCTION public.adjust_branch_inventory(uuid, numeric, text, text)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.get_branch_inventory_transactions(integer)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.adjust_branch_inventory(uuid, numeric, text, text)
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.get_branch_inventory_transactions(integer)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.adjust_branch_inventory(uuid, numeric, text, text)
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.get_branch_inventory_transactions(integer)
OWNER TO swiftpress_function_owner;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

NOTIFY pgrst, 'reload schema';

COMMIT;
