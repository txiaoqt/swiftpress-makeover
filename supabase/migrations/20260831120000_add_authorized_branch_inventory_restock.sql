BEGIN;

-- Authorized assigned-branch inventory read and restock operations.
-- No application table is created and browser roles retain no direct table writes.

GRANT SELECT (
  id, code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, is_active
)
ON public.inventory_items
TO swiftpress_function_owner;

GRANT SELECT (
  branch_id, inventory_item_id, quantity_on_hand, minimum_threshold
), UPDATE (quantity_on_hand)
ON public.branch_inventory
TO swiftpress_function_owner;

GRANT SELECT (
  id, branch_id, inventory_item_id, transaction_type, quantity_delta,
  quantity_before, quantity_after, performed_by, idempotency_key, reason,
  metadata, created_at
), INSERT (
  branch_id, inventory_item_id, transaction_type, quantity_delta,
  quantity_before, quantity_after, performed_by, idempotency_key, reason,
  metadata
)
ON public.inventory_transactions
TO swiftpress_function_owner;

GRANT USAGE, SELECT
ON SEQUENCE public.inventory_transactions_id_seq
TO swiftpress_function_owner;

CREATE POLICY branch_inventory_restock_owner_select
ON public.branch_inventory
FOR SELECT
TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id));

CREATE POLICY branch_inventory_restock_owner_update
ON public.branch_inventory
FOR UPDATE
TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id))
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE POLICY inventory_transactions_restock_owner_select
ON public.inventory_transactions
FOR SELECT
TO swiftpress_function_owner
USING (public.is_branch_admin_for(branch_id));

CREATE POLICY inventory_transactions_restock_owner_insert
ON public.inventory_transactions
FOR INSERT
TO swiftpress_function_owner
WITH CHECK (public.is_branch_admin_for(branch_id));

CREATE OR REPLACE FUNCTION public.get_branch_inventory()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();

  IF v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress branch inventory requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'inventory_item_id', item.id,
        'code', item.code,
        'display_name', item.display_name,
        'category', item.category,
        'base_unit', item.base_unit,
        'reporting_unit', item.reporting_unit,
        'units_per_reporting_unit', item.units_per_reporting_unit,
        'quantity_on_hand', balance.quantity_on_hand,
        'minimum_threshold', balance.minimum_threshold
      )
      ORDER BY item.category, item.display_name
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.branch_inventory AS balance
  JOIN public.inventory_items AS item
    ON item.id = balance.inventory_item_id
  WHERE balance.branch_id = v_branch_id
    AND item.is_active = true;

  RETURN v_result;
END;
$function$;

COMMENT ON FUNCTION public.get_branch_inventory() IS
  'Returns active inventory balances for the authenticated Branch Admin assigned branch.';

CREATE OR REPLACE FUNCTION public.restock_branch_inventory(
  p_inventory_item_id uuid,
  p_quantity numeric,
  p_idempotency_key text,
  p_reason text DEFAULT NULL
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
  v_after numeric(14,4);
  v_reason text;
BEGIN
  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF v_actor_id IS NULL
     OR v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress inventory restock requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_inventory_item_id IS NULL THEN
    RAISE EXCEPTION 'Select an inventory item to restock'
      USING ERRCODE = '22023';
  END IF;

  IF p_quantity IS NULL
     OR p_quantity::text IN ('NaN', 'Infinity', '-Infinity')
     OR p_quantity <= 0
     OR p_quantity <> pg_catalog.round(p_quantity, 4)
     OR p_quantity > 9999999999.9999 THEN
    RAISE EXCEPTION 'Restock quantity must be a finite positive number with no more than four decimal places'
      USING ERRCODE = '22023';
  END IF;

  IF p_idempotency_key IS NULL
     OR p_idempotency_key !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$' THEN
    RAISE EXCEPTION 'Restock request identifier is invalid'
      USING ERRCODE = '22023';
  END IF;

  v_reason := NULLIF(pg_catalog.btrim(p_reason), '');
  IF v_reason IS NOT NULL AND pg_catalog.char_length(v_reason) > 200 THEN
    RAISE EXCEPTION 'Restock reason must be 200 characters or fewer'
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
    IF v_existing.transaction_type = 'manual_restock'::public.inventory_transaction_type
       AND v_existing.branch_id = v_branch_id
       AND v_existing.inventory_item_id = p_inventory_item_id
       AND v_existing.performed_by = v_actor_id
       AND v_existing.quantity_delta = p_quantity
       AND v_existing.reason IS NOT DISTINCT FROM v_reason THEN
      RETURN pg_catalog.jsonb_build_object(
        'inventory_item_id', v_item.id,
        'code', v_item.code,
        'display_name', v_item.display_name,
        'base_unit', v_item.base_unit,
        'quantity_before', v_existing.quantity_before,
        'quantity_added', v_existing.quantity_delta,
        'quantity_on_hand', v_existing.quantity_after,
        'already_applied', true
      );
    END IF;

    RAISE EXCEPTION 'Restock request identifier has already been used'
      USING ERRCODE = '23505';
  END IF;

  v_after := v_before + p_quantity;
  IF v_after > 9999999999.9999 THEN
    RAISE EXCEPTION 'Restock quantity exceeds the supported inventory balance'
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
    'manual_restock',
    p_quantity,
    v_before,
    v_after,
    v_actor_id,
    p_idempotency_key,
    v_reason,
    pg_catalog.jsonb_build_object('source', 'branch_inventory_ui')
  );

  RETURN pg_catalog.jsonb_build_object(
    'inventory_item_id', v_item.id,
    'code', v_item.code,
    'display_name', v_item.display_name,
    'base_unit', v_item.base_unit,
    'quantity_before', v_before,
    'quantity_added', p_quantity,
    'quantity_on_hand', v_after,
    'already_applied', false
  );
END;
$function$;

COMMENT ON FUNCTION public.restock_branch_inventory(uuid, numeric, text, text) IS
  'Atomically adds positive stock to the authenticated Branch Admin assigned branch and records one idempotent manual-restock ledger row.';

REVOKE ALL
ON FUNCTION public.get_branch_inventory()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.restock_branch_inventory(uuid, numeric, text, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.get_branch_inventory()
TO authenticated;

GRANT EXECUTE
ON FUNCTION public.restock_branch_inventory(uuid, numeric, text, text)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.get_branch_inventory()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.restock_branch_inventory(uuid, numeric, text, text)
OWNER TO swiftpress_function_owner;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
