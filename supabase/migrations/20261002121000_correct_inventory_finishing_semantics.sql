BEGIN;
-- Inventory + Finishing correction. Applied migration history is unchanged.
SET LOCAL search_path = pg_catalog, public;

DO $guard$ BEGIN
IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>40 THEN RAISE EXCEPTION 'Unexpected application table count'; END IF;
END $guard$;
ALTER TABLE public.inventory_transactions DROP CONSTRAINT inventory_transactions_type_rules_check;
ALTER TABLE public.inventory_transactions ADD CONSTRAINT inventory_transactions_type_rules_check CHECK (
(transaction_type='automatic_deduction' AND quantity_delta<0 AND order_id IS NOT NULL AND release_record_id IS NOT NULL)
OR (transaction_type='manual_restock' AND quantity_delta>0 AND performed_by IS NOT NULL)
OR (transaction_type='manual_adjustment' AND performed_by IS NOT NULL)
OR (transaction_type='system_adjustment' AND performed_by IS NULL AND order_id IS NULL AND release_record_id IS NULL
AND quantity_delta<>0 AND reason IS NOT NULL AND btrim(reason)<>'' AND metadata<>'{}'::jsonb));

ALTER TABLE public.finishing_options DROP CONSTRAINT finishing_options_code_check;
ALTER TABLE public.finishing_options ADD CONSTRAINT finishing_options_code_check CHECK (code IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short'));
ALTER TABLE public.finishing_options DROP CONSTRAINT finishing_options_charging_basis_check;
ALTER TABLE public.finishing_options ADD CONSTRAINT finishing_options_charging_basis_check CHECK (
(code='staple' AND charging_basis='per_copy') OR (code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND charging_basis='manual_quantity')
OR (code='lamination' AND charging_basis='per_selected_piece'));
ALTER TABLE public.submission_finishing_items DROP CONSTRAINT submission_finishing_items_target_shape_check;
ALTER TABLE public.submission_finishing_items ADD CONSTRAINT submission_finishing_items_target_shape_check CHECK (
(finishing_code IN ('staple', 'folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND target_file_id IS NULL AND target_page_number IS NULL)
OR (finishing_code='lamination' AND target_file_id IS NOT NULL));
DROP INDEX public.submission_single_finishing_uidx;
CREATE UNIQUE INDEX submission_single_finishing_uidx ON public.submission_finishing_items(submission_id,finishing_code)
WHERE finishing_code IN ('staple','folder','folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short');

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('folder_long','Folder - Long','manual_quantity',true,20);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('folder_long',7,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('folder_long','Folder - Long','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'folder_long','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='folder_long';

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('folder_short','Folder - Short','manual_quantity',true,21);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('folder_short',6,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('folder_short','Folder - Short','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'folder_short','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='folder_short';

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('expanding_envelope_long','Expanding Envelope - Long','manual_quantity',true,22);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('expanding_envelope_long',5,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('expanding_envelope_long','Expanding Envelope - Long','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'expanding_envelope_long','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='expanding_envelope_long';

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('expanding_envelope_short','Expanding Envelope - Short','manual_quantity',true,23);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('expanding_envelope_short',4,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('expanding_envelope_short','Expanding Envelope - Short','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'expanding_envelope_short','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='expanding_envelope_short';

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('brown_envelope_long','Brown Envelope - Long','manual_quantity',true,24);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('brown_envelope_long',5,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('brown_envelope_long','Brown Envelope - Long','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'brown_envelope_long','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='brown_envelope_long';

INSERT INTO public.finishing_options(code,display_name,charging_basis,is_active,sort_order) VALUES ('brown_envelope_short','Brown Envelope - Short','manual_quantity',true,25);
INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES ('brown_envelope_short',4,true,false);
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES ('brown_envelope_short','Brown Envelope - Short','finishing','piece',NULL,1,1,true,false);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,is_provisional) SELECT s.code,i.id,'brown_envelope_short','per_selected_item',1,true,false FROM public.services s CROSS JOIN public.inventory_items i WHERE s.code IN ('bw_print','colored_print') AND i.code='brown_envelope_short';

UPDATE public.finishing_options SET is_active=false WHERE code='folder';
UPDATE public.inventory_usage_rules SET is_active=false WHERE inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('binding_material','staple_piece'));
UPDATE public.inventory_items SET is_active=false WHERE code IN ('binding_material','staple_piece');
UPDATE public.inventory_items SET base_unit='piece',reporting_unit=NULL,units_per_reporting_unit=1 WHERE code='lamination_unit';

-- Reconcile only approved whole-stock items, preserving the immutable ledger.


GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE VIEW public.vw_inventory_movement AS
SELECT transaction_record.branch_id, transaction_record.inventory_item_id,
  item.code AS item_code, item.display_name AS item_display_name,
  item.category, item.base_unit::text AS base_unit,
  item.reporting_unit::text AS reporting_unit, item.units_per_reporting_unit,
  (pg_catalog.timezone('Asia/Manila', transaction_record.created_at))::date AS activity_date,
  COALESCE(pg_catalog.sum(transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'manual_restock'), 0::numeric)::numeric(14,4) AS manual_restock,
  COALESCE(pg_catalog.sum(transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'manual_adjustment'), 0::numeric)::numeric(14,4) AS manual_adjustment,
  COALESCE(pg_catalog.sum(-transaction_record.quantity_delta)
    FILTER (WHERE transaction_record.transaction_type = 'automatic_deduction'), 0::numeric)::numeric(14,4) AS automatic_consumption,
  pg_catalog.sum(transaction_record.quantity_delta)::numeric(14,4) AS net_movement,
  pg_catalog.count(*)::bigint AS transaction_count,
  COALESCE(pg_catalog.sum(transaction_record.quantity_delta) FILTER (WHERE transaction_record.transaction_type='system_adjustment'),0::numeric)::numeric(14,4) AS system_adjustment
FROM public.inventory_transactions AS transaction_record
JOIN public.inventory_items AS item ON item.id = transaction_record.inventory_item_id
GROUP BY transaction_record.branch_id, transaction_record.inventory_item_id,
  item.code, item.display_name, item.category, item.base_unit, item.reporting_unit,
  item.units_per_reporting_unit, activity_date;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.adjust_branch_inventory(p_inventory_item_id uuid, p_quantity_delta numeric, p_idempotency_key text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
     OR p_quantity_delta <> pg_catalog.trunc(p_quantity_delta)
     OR pg_catalog.abs(p_quantity_delta) > 9999999999.9999 THEN
    RAISE EXCEPTION 'Adjustment must be a finite nonzero whole number'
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
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.restock_branch_inventory(p_inventory_item_id uuid, p_quantity numeric, p_idempotency_key text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
     OR p_quantity <> pg_catalog.trunc(p_quantity)
     OR p_quantity > 9999999999.9999 THEN
    RAISE EXCEPTION 'Restock quantity must be a finite positive whole number'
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
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.get_branch_inventory_transactions(p_page integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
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
          WHEN page_record.transaction_type = 'system_adjustment'::public.inventory_transaction_type THEN 'System'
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
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_branch_admin_reports(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_start_at timestamptz;
  v_end_at timestamptz;
  v_branch record;
  v_orders_received bigint;
  v_confirmed bigint;
  v_completed bigint;
  v_registered_orders bigint;
  v_walk_in_orders bigint;
  v_unique_registered bigint;
  v_released bigint;
  v_revenue numeric(14,2);
  v_payment_count bigint;
  v_active_orders bigint;
  v_current_queue bigint;
  v_low_stock bigint;
  v_peak_hour integer;
  v_status_counts jsonb;
  v_payment_methods jsonb;
  v_revenue_order_type jsonb;
  v_daily jsonb;
  v_services jsonb;
  v_inventory_status jsonb;
  v_inventory_movements jsonb;
  v_queue jsonb;
  v_tarpaulin jsonb;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION 'SwiftPress reporting dates are required' USING ERRCODE = '22023';
  END IF;
  IF p_start_date > p_end_date THEN
    RAISE EXCEPTION 'SwiftPress reporting start date must not follow end date' USING ERRCODE = '22023';
  END IF;

  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR v_actor_id IS NULL OR v_branch_id IS NULL
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.name, branch_record.address
  INTO v_branch
  FROM public.profiles AS profile_record
  JOIN public.branches AS branch_record ON branch_record.id = profile_record.branch_id
  WHERE profile_record.id = v_actor_id
    AND profile_record.role = 'branch_admin'::public.user_role
    AND profile_record.is_active = true
    AND profile_record.branch_id = v_branch_id
    AND branch_record.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_start_at := p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end_at := (p_end_date + 1)::timestamp AT TIME ZONE 'Asia/Manila';

  SELECT pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE confirmed_at >= v_start_at AND confirmed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE completed_at >= v_start_at AND completed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered'),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'walk_in'),
    pg_catalog.count(DISTINCT customer_id) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered' AND customer_id IS NOT NULL),
    pg_catalog.count(*) FILTER (WHERE status <> 'completed')
  INTO v_orders_received, v_confirmed, v_completed, v_registered_orders,
    v_walk_in_orders, v_unique_registered, v_active_orders
  FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.jsonb_build_object(
    'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
    'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
    'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
    'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming'),
    'completed', pg_catalog.count(*) FILTER (WHERE status = 'completed'))
  INTO v_status_counts FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.count(*) INTO v_released FROM public.release_records
  WHERE branch_id = v_branch_id AND action_type = 'order_released'
    AND occurred_at >= v_start_at AND occurred_at < v_end_at;

  SELECT COALESCE(pg_catalog.sum(amount), 0::numeric), pg_catalog.count(*)
  INTO v_revenue, v_payment_count FROM public.payments
  WHERE branch_id = v_branch_id AND status = 'successful'
    AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.count(*) INTO v_current_queue FROM public.queue_entries
  WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL;
  SELECT pg_catalog.count(*) INTO v_low_stock FROM public.vw_inventory_status
  WHERE branch_id = v_branch_id AND quantity_on_hand <= minimum_threshold;

  SELECT ordering_hour INTO v_peak_hour FROM (
    SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila', created_at))::integer AS ordering_hour,
      pg_catalog.count(*) AS order_count
    FROM public.orders WHERE branch_id = v_branch_id
      AND created_at >= v_start_at AND created_at < v_end_at
    GROUP BY ordering_hour ORDER BY order_count DESC, ordering_hour ASC LIMIT 1
  ) AS peak;

  SELECT pg_catalog.jsonb_build_object(
    'cash', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'cash'), 0::numeric),
    'gcash_counter', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_counter'), 0::numeric),
    'gcash_online', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_online'), 0::numeric))
  INTO v_payment_methods FROM public.payments WHERE branch_id = v_branch_id
    AND status = 'successful' AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.jsonb_build_object(
    'registered', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'registered'), 0::numeric),
    'walk_in', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'walk_in'), 0::numeric))
  INTO v_revenue_order_type
  FROM public.payments AS payment_record
  JOIN public.orders AS order_record ON order_record.id = payment_record.order_id
    OR (payment_record.order_id IS NULL AND order_record.submission_id = payment_record.submission_id)
  WHERE payment_record.branch_id = v_branch_id AND payment_record.status = 'successful'
    AND payment_record.paid_at >= v_start_at AND payment_record.paid_at < v_end_at;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'date', calendar_day.day::date, 'orders_received', COALESCE(sales.orders_received, 0::bigint),
    'successful_payments', COALESCE(sales.successful_payments, 0::bigint),
    'collected_revenue', COALESCE(sales.collected_revenue, 0::numeric)) ORDER BY calendar_day.day), '[]'::jsonb)
  INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp, p_end_date::timestamp, '1 day'::interval) AS calendar_day(day)
  LEFT JOIN public.vw_daily_sales AS sales ON sales.branch_id = v_branch_id AND sales.activity_date = calendar_day.day::date;

  WITH service_totals AS (
    SELECT service_record.code, service_record.display_name, service_record.sort_order,
      COALESCE(pg_catalog.sum(performance.orders_received), 0::numeric)::bigint AS orders_received,
      COALESCE(pg_catalog.sum(performance.completed_orders), 0::numeric)::bigint AS completed_orders,
      COALESCE(pg_catalog.sum(performance.successful_payments), 0::numeric)::bigint AS successful_payments,
      COALESCE(pg_catalog.sum(performance.collected_revenue), 0::numeric)::numeric(14,2) AS collected_revenue,
      CASE
        WHEN pg_catalog.count(*) FILTER (WHERE performance.orders_received > 0 AND performance.output_quantity IS NULL) > 0 THEN NULL
        ELSE COALESCE(pg_catalog.sum(performance.output_quantity), 0::numeric)::numeric(16,2)
      END AS output_quantity,
      CASE WHEN service_record.code IN ('bw_print', 'colored_print') THEN 'pages'
           WHEN service_record.code = 'book_binding' THEN 'binding jobs' ELSE 'pieces' END AS output_unit
    FROM public.services AS service_record
    LEFT JOIN public.vw_service_performance AS performance
      ON performance.branch_id = v_branch_id AND performance.service_code = service_record.code
     AND performance.activity_date BETWEEN p_start_date AND p_end_date
    WHERE service_record.code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    GROUP BY service_record.code, service_record.display_name, service_record.sort_order
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'service_code', code, 'service_display_name', display_name,
    'orders_received', orders_received,
    'percentage_of_orders', CASE WHEN v_orders_received = 0 THEN 0 ELSE pg_catalog.round(orders_received * 100.0 / v_orders_received, 2) END,
    'completed_orders', completed_orders, 'successful_payments', successful_payments,
    'collected_revenue', collected_revenue,
    'average_order_value', CASE WHEN successful_payments = 0 THEN 0 ELSE pg_catalog.round(collected_revenue / successful_payments, 2) END,
    'output_quantity', output_quantity, 'output_unit', output_unit) ORDER BY sort_order, code)
  INTO v_services FROM service_totals;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'quantity_on_hand', quantity_on_hand, 'minimum_threshold', minimum_threshold,
    'stock_status', stock_status) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_status FROM public.vw_inventory_status WHERE branch_id = v_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment, 'system_adjustment', system_adjustment,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
      pg_catalog.sum(system_adjustment)::numeric(14,4) AS system_adjustment,
      pg_catalog.sum(automatic_consumption)::numeric(14,4) AS automatic_consumption,
      pg_catalog.sum(net_movement)::numeric(14,4) AS net_movement,
      pg_catalog.sum(transaction_count)::bigint AS transaction_count
    FROM public.vw_inventory_movement WHERE branch_id = v_branch_id
      AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit
  ) AS movement;

  SELECT pg_catalog.jsonb_build_object(
    'queue_entries', COALESCE(pg_catalog.sum(queue_entries), 0::numeric),
    'current_queue_count', v_current_queue,
    'average_queue_wait_seconds', CASE WHEN COALESCE(pg_catalog.sum(queue_wait_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(queue_wait_total_seconds) / pg_catalog.sum(queue_wait_sample_count), 2) END,
    'longest_queue_wait_seconds', pg_catalog.max(longest_queue_wait_seconds),
    'average_job_duration_seconds', CASE WHEN COALESCE(pg_catalog.sum(job_duration_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(job_duration_total_seconds) / pg_catalog.sum(job_duration_sample_count), 2) END,
    'average_confirmation_to_ready_seconds', CASE WHEN COALESCE(pg_catalog.sum(turnaround_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(turnaround_total_seconds) / pg_catalog.sum(turnaround_sample_count), 2) END)
  INTO v_queue FROM public.vw_queue_performance WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object(
    'orders_received', COALESCE(pg_catalog.sum(orders_received), 0::numeric),
    'completed_orders', COALESCE(pg_catalog.sum(completed_orders), 0::numeric),
    'pieces_received', COALESCE(pg_catalog.sum(pieces_received), 0::numeric),
    'square_feet_received', COALESCE(pg_catalog.sum(square_feet_received), 0::numeric))
  INTO v_tarpaulin FROM public.vw_tarpaulin_production WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'report', pg_catalog.jsonb_build_object('branch_name', v_branch.name, 'branch_address', v_branch.address,
      'start_date', p_start_date, 'end_date', p_end_date,
      'generated_at', pg_catalog.statement_timestamp(), 'currency', 'PHP'),
    'kpis', pg_catalog.jsonb_build_object('orders_received', v_orders_received, 'confirmed_orders', v_confirmed,
      'completed_orders', v_completed, 'collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_unique_registered + v_walk_in_orders, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_unique_registered + v_walk_in_orders),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT swiftpress_super_admin_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
SET ROLE swiftpress_super_admin_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_super_admin_finishing_active(p_code text, p_expected boolean, p_target boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid finishing activation' USING ERRCODE='22023'; END IF;
  IF p_code='folder' AND p_target THEN RAISE EXCEPTION 'Historical Folder cannot be activated for new selections' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.finishing_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing option missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Finishing option changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.finishing_rates WHERE finishing_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active finishing rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.finishing_options SET is_active=p_target WHERE code=p_code; END IF;
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres;

GRANT swiftpress_super_admin_reporting_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_reporting_owner;
SET ROLE swiftpress_super_admin_reporting_owner;
CREATE OR REPLACE FUNCTION public.get_super_admin_reports(p_branch_id uuid, p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_scope text; v_name text; v_branch_count bigint; v_active_branch_count bigint;
  v_current jsonb; v_peak integer; v_branch_rows jsonb; v_totals record;
  v_customers jsonb; v_unique bigint; v_status jsonb; v_daily jsonb; v_services jsonb;
  v_inventory jsonb; v_movement jsonb; v_queue jsonb; v_tarpaulin jsonb;
  v_start timestamptz; v_end timestamptz;
BEGIN
  IF NOT public.is_super_admin() OR public.current_user_role() IS DISTINCT FROM 'super_admin'::public.user_role THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_start_date>p_end_date THEN
    RAISE EXCEPTION 'Valid inclusive reporting dates required' USING ERRCODE='22023';
  END IF;
  IF p_branch_id IS NOT NULL THEN
    SELECT name INTO v_name FROM public.branches WHERE id=p_branch_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Branch does not exist' USING ERRCODE='P0002'; END IF;
  END IF;
  v_scope:=CASE WHEN p_branch_id IS NULL THEN 'all_branches' ELSE 'branch' END;
  v_start:=p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end:=(p_end_date+1)::timestamp AT TIME ZONE 'Asia/Manila';
  SELECT count(*),count(*) FILTER (WHERE is_active) INTO v_branch_count,v_active_branch_count FROM public.branches WHERE p_branch_id IS NULL OR id=p_branch_id;

  SELECT pg_catalog.jsonb_build_object('pending',count(*) FILTER (WHERE status='pending'),
    'confirmed',count(*) FILTER (WHERE status='confirmed'),'processing',count(*) FILTER (WHERE status='processing'),
    'ready_for_claiming',count(*) FILTER (WHERE status='ready_for_claiming'),'completed',count(*) FILTER (WHERE status='completed')),
    count(*) FILTER (WHERE status<>'completed')
  INTO v_status,v_active_branch_count FROM public.orders WHERE p_branch_id IS NULL OR branch_id=p_branch_id;
  SELECT ordering_hour INTO v_peak FROM (SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila',created_at))::integer ordering_hour,
    count(*) n FROM public.orders WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND created_at>=v_start AND created_at<v_end GROUP BY ordering_hour ORDER BY n DESC,ordering_hour LIMIT 1) h;

  SELECT COALESCE(sum(orders_received),0)::bigint orders_received,COALESCE(sum(confirmed_orders),0)::bigint confirmed_orders,
    COALESCE(sum(completed_orders),0)::bigint completed_orders,COALESCE(sum(registered_orders),0)::bigint registered_orders,
    COALESCE(sum(walk_in_orders),0)::bigint walk_in_orders,COALESCE(sum(successful_payments),0)::bigint successful_payments,
    COALESCE(sum(collected_revenue),0)::numeric(14,2) collected_revenue,
    COALESCE(sum(cash_revenue),0)::numeric(14,2) cash_revenue,
    COALESCE(sum(gcash_counter_revenue),0)::numeric(14,2) gcash_counter_revenue,
    COALESCE(sum(gcash_online_revenue),0)::numeric(14,2) gcash_online_revenue,
    COALESCE(sum(registered_revenue),0)::numeric(14,2) registered_revenue,
    COALESCE(sum(walk_in_revenue),0)::numeric(14,2) walk_in_revenue,
    COALESCE(sum(released_orders),0)::bigint released_orders
  INTO v_totals FROM public.vw_branch_performance WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',b.id,'branch_name',b.name,
    'branch_is_active',b.is_active,'orders_received',COALESCE(x.orders_received,0),
    'confirmed_orders',COALESCE(x.confirmed_orders,0),'completed_orders',COALESCE(x.completed_orders,0),
    'registered_orders',COALESCE(x.registered_orders,0),'walk_in_orders',COALESCE(x.walk_in_orders,0),
    'successful_payments',COALESCE(x.successful_payments,0),'collected_revenue',COALESCE(x.collected_revenue,0),
    'average_order_value',CASE WHEN COALESCE(x.successful_payments,0)=0 THEN 0 ELSE pg_catalog.round(x.collected_revenue/x.successful_payments,2) END,
    'released_orders',COALESCE(x.released_orders,0),'inventory_transaction_count',COALESCE(x.inventory_transaction_count,0),
    'active_orders',(SELECT count(*) FROM public.orders o WHERE o.branch_id=b.id AND o.status<>'completed'),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries q WHERE q.branch_id=b.id AND q.queue_lane='standard' AND q.removed_at IS NULL),
    'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='low_stock'),
    'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status i WHERE i.branch_id=b.id AND i.stock_status='out_of_stock'))
    ORDER BY pg_catalog.lower(b.name),b.id),'[]'::jsonb) INTO v_branch_rows
  FROM public.branches b LEFT JOIN (SELECT branch_id,sum(orders_received) orders_received,sum(confirmed_orders) confirmed_orders,
    sum(completed_orders) completed_orders,sum(registered_orders) registered_orders,sum(walk_in_orders) walk_in_orders,
    sum(successful_payments) successful_payments,sum(collected_revenue) collected_revenue,sum(released_orders) released_orders,
    sum(inventory_transaction_count) inventory_transaction_count FROM public.vw_branch_performance
    WHERE activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) x ON x.branch_id=b.id
  WHERE p_branch_id IS NULL OR b.id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',c.branch_id,'branch_name',b.name,
    'customer_id',c.customer_id,'customer_display_name',c.customer_display_name,
    'orders_received',c.orders_received,'successful_payments',c.successful_payments,
    'collected_revenue',c.collected_revenue,'last_activity_at',c.last_activity_at)
    ORDER BY pg_catalog.lower(c.customer_display_name),c.customer_id,c.branch_id),'[]'::jsonb),
    count(DISTINCT c.customer_id) INTO v_customers,v_unique
  FROM (SELECT branch_id,customer_id,customer_display_name,sum(orders_received)::bigint orders_received,
    sum(successful_payments)::bigint successful_payments,sum(collected_revenue)::numeric(14,2) collected_revenue,
    max(last_activity_at) last_activity_at FROM public.vw_customer_activity
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,customer_id,customer_display_name) c JOIN public.branches b ON b.id=c.branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('date',d.day::date,
    'orders_received',COALESCE(s.orders_received,0),'successful_payments',COALESCE(s.successful_payments,0),
    'collected_revenue',COALESCE(s.collected_revenue,0)) ORDER BY d.day),'[]'::jsonb) INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp,p_end_date::timestamp,'1 day'::interval) d(day)
  LEFT JOIN (SELECT activity_date,sum(orders_received) orders_received,sum(successful_payments) successful_payments,
    sum(collected_revenue) collected_revenue FROM public.vw_daily_sales
    WHERE p_branch_id IS NULL OR branch_id=p_branch_id GROUP BY activity_date) s ON s.activity_date=d.day::date;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('service_code',z.service_code,
    'service_display_name',z.service_display_name,'orders_received',z.orders_received,
    'percentage_of_orders',CASE WHEN v_totals.orders_received=0 THEN 0 ELSE pg_catalog.round(z.orders_received*100.0/v_totals.orders_received,2) END,
    'completed_orders',z.completed_orders,'successful_payments',z.successful_payments,
    'collected_revenue',z.collected_revenue,'average_order_value',CASE WHEN z.successful_payments=0 THEN 0 ELSE pg_catalog.round(z.collected_revenue/z.successful_payments,2) END,
    'output_quantity',z.output_quantity,'output_unit',z.output_unit) ORDER BY z.sort_order),'[]'::jsonb) INTO v_services
  FROM (SELECT codes.service_code,codes.service_display_name,codes.sort_order,
    COALESCE(sum(s.orders_received),0)::bigint orders_received,COALESCE(sum(s.completed_orders),0)::bigint completed_orders,
    COALESCE(sum(s.successful_payments),0)::bigint successful_payments,COALESCE(sum(s.collected_revenue),0)::numeric(14,2) collected_revenue,
    CASE WHEN count(*) FILTER (WHERE s.orders_received>0 AND s.output_quantity IS NULL)>0 THEN NULL
      ELSE COALESCE(sum(s.output_quantity),0)::numeric(16,2) END output_quantity,codes.output_unit
    FROM (VALUES ('bw_print','B&W Print',1,'pages'),('colored_print','Colored Print',2,'pages'),
      ('book_binding','Book Binding',3,'binding jobs'),('photo_print','Photo Print',4,'pieces'),
      ('tarpaulin_printing','Tarpaulin Printing',5,'pieces')) codes(service_code,service_display_name,sort_order,output_unit)
    LEFT JOIN public.vw_service_performance s ON s.service_code=codes.service_code
      AND (p_branch_id IS NULL OR s.branch_id=p_branch_id) AND s.activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY codes.service_code,codes.service_display_name,codes.sort_order,codes.output_unit) z;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',i.branch_id,'branch_name',b.name,
    'item_code',i.item_code,'item_display_name',i.item_display_name,'category',i.category,'base_unit',i.base_unit,
    'reporting_unit',i.reporting_unit,'units_per_reporting_unit',i.units_per_reporting_unit,
    'quantity_on_hand',i.quantity_on_hand,'minimum_threshold',i.minimum_threshold,'stock_status',i.stock_status)
    ORDER BY pg_catalog.lower(b.name),i.item_display_name,i.item_code),'[]'::jsonb) INTO v_inventory
  FROM public.vw_inventory_status i JOIN public.branches b ON b.id=i.branch_id WHERE p_branch_id IS NULL OR i.branch_id=p_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',m.branch_id,'branch_name',b.name,
    'item_code',m.item_code,'item_display_name',m.item_display_name,'category',m.category,'base_unit',m.base_unit,
    'reporting_unit',m.reporting_unit,'units_per_reporting_unit',m.units_per_reporting_unit,
    'manual_restock',m.manual_restock,'manual_adjustment',m.manual_adjustment,'system_adjustment',m.system_adjustment,'automatic_consumption',m.automatic_consumption,
    'consumption_in_reporting_unit',CASE WHEN m.reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(m.automatic_consumption/m.units_per_reporting_unit,4) END,
    'net_movement',m.net_movement,'transaction_count',m.transaction_count)
    ORDER BY pg_catalog.lower(b.name),m.item_display_name,m.item_code),'[]'::jsonb) INTO v_movement
  FROM (SELECT branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit,
    sum(manual_restock)::numeric(14,4) manual_restock,sum(manual_adjustment)::numeric(14,4) manual_adjustment,sum(system_adjustment)::numeric(14,4) system_adjustment,
    sum(automatic_consumption)::numeric(14,4) automatic_consumption,sum(net_movement)::numeric(14,4) net_movement,
    sum(transaction_count)::bigint transaction_count FROM public.vw_inventory_movement
    WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY branch_id,item_code,item_display_name,category,base_unit,reporting_unit,units_per_reporting_unit) m
  JOIN public.branches b ON b.id=m.branch_id;

  SELECT pg_catalog.jsonb_build_object('queue_entries',COALESCE(sum(q.queue_entries),0),
    'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e WHERE e.queue_lane='standard'
      AND e.removed_at IS NULL AND (p_branch_id IS NULL OR e.branch_id=p_branch_id)),
    'average_queue_wait_seconds',CASE WHEN COALESCE(sum(q.queue_wait_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.queue_wait_total_seconds)/sum(q.queue_wait_sample_count),2) END,
    'longest_queue_wait_seconds',max(q.longest_queue_wait_seconds),
    'average_job_duration_seconds',CASE WHEN COALESCE(sum(q.job_duration_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.job_duration_total_seconds)/sum(q.job_duration_sample_count),2) END,
    'average_confirmation_to_ready_seconds',CASE WHEN COALESCE(sum(q.turnaround_sample_count),0)=0 THEN NULL ELSE pg_catalog.round(sum(q.turnaround_total_seconds)/sum(q.turnaround_sample_count),2) END,
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,'branch_name',b.name,
      'queue_entries',z.queue_entries,'current_standard_queue_count',(SELECT count(*) FROM public.queue_entries e
        WHERE e.branch_id=z.branch_id AND e.queue_lane='standard' AND e.removed_at IS NULL),
      'average_queue_wait_seconds',CASE WHEN z.wait_samples=0 THEN NULL ELSE pg_catalog.round(z.wait_total/z.wait_samples,2) END,
      'longest_queue_wait_seconds',z.longest_wait,
      'average_job_duration_seconds',CASE WHEN z.job_samples=0 THEN NULL ELSE pg_catalog.round(z.job_total/z.job_samples,2) END,
      'average_confirmation_to_ready_seconds',CASE WHEN z.turn_samples=0 THEN NULL ELSE pg_catalog.round(z.turn_total/z.turn_samples,2) END)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(queue_entries) queue_entries,
      sum(queue_wait_sample_count) wait_samples,sum(queue_wait_total_seconds) wait_total,max(longest_queue_wait_seconds) longest_wait,
      sum(job_duration_sample_count) job_samples,sum(job_duration_total_seconds) job_total,
      sum(turnaround_sample_count) turn_samples,sum(turnaround_total_seconds) turn_total FROM public.vw_queue_performance
      WHERE (p_branch_id IS NULL OR branch_id=p_branch_id) AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_queue
  FROM public.vw_queue_performance q WHERE (p_branch_id IS NULL OR q.branch_id=p_branch_id)
    AND q.activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object('orders_received',COALESCE(sum(t.orders_received),0),
    'completed_orders',COALESCE(sum(t.completed_orders),0),'pieces_received',COALESCE(sum(t.pieces_received),0),
    'square_feet_received',COALESCE(sum(t.square_feet_received),0),
    'branches',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',z.branch_id,
      'branch_name',b.name,'orders_received',z.orders_received,'completed_orders',z.completed_orders,
      'pieces_received',z.pieces_received,'square_feet_received',z.square_feet_received)
      ORDER BY pg_catalog.lower(b.name),z.branch_id) FROM (SELECT branch_id,sum(orders_received) orders_received,
      sum(completed_orders) completed_orders,sum(pieces_received) pieces_received,sum(square_feet_received) square_feet_received
      FROM public.vw_tarpaulin_production WHERE (p_branch_id IS NULL OR branch_id=p_branch_id)
      AND activity_date BETWEEN p_start_date AND p_end_date GROUP BY branch_id) z
      JOIN public.branches b ON b.id=z.branch_id),'[]'::jsonb)) INTO v_tarpaulin
  FROM public.vw_tarpaulin_production t WHERE (p_branch_id IS NULL OR t.branch_id=p_branch_id)
    AND t.activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'report',pg_catalog.jsonb_build_object('scope',v_scope,'selected_branch_id',p_branch_id,
      'selected_branch_name',v_name,'start_date',p_start_date,'end_date',p_end_date,
      'generated_at',pg_catalog.statement_timestamp(),'currency','PHP'),
    'branches',(SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',id,'name',name,
      'address',address,'is_active',is_active) ORDER BY pg_catalog.lower(name),id),'[]'::jsonb) FROM public.branches),
    'kpis',pg_catalog.jsonb_build_object('branch_count',v_branch_count,
      'active_branch_count',(SELECT count(*) FROM public.branches WHERE is_active AND (p_branch_id IS NULL OR id=p_branch_id)),
      'orders_received',v_totals.orders_received,'confirmed_orders',v_totals.confirmed_orders,
      'completed_orders',v_totals.completed_orders,'collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',CASE WHEN v_totals.successful_payments=0 THEN 0 ELSE pg_catalog.round(v_totals.collected_revenue/v_totals.successful_payments,2) END,
      'registered_orders',v_totals.registered_orders,'walk_in_orders',v_totals.walk_in_orders,
      'unique_registered_customers',v_unique,'walk_in_customer_visits',v_totals.walk_in_orders,
      'total_customers_served',v_unique+v_totals.walk_in_orders,'released_orders',v_totals.released_orders,
      'active_orders',v_active_branch_count,'current_standard_queue_count',v_queue->'current_standard_queue_count',
      'low_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='low_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id)),
      'out_of_stock_items',(SELECT count(*) FROM public.vw_inventory_status WHERE stock_status='out_of_stock' AND (p_branch_id IS NULL OR branch_id=p_branch_id))),
    'order_operations',pg_catalog.jsonb_build_object('current_status_counts',v_status,'peak_ordering_hour',v_peak),
    'customer_activity',pg_catalog.jsonb_build_object('unique_registered_customers',v_unique,
      'walk_in_customer_visits',v_totals.walk_in_orders,'total_customers_served',v_unique+v_totals.walk_in_orders,
      'registered_customers',v_customers),
    'revenue_payments',pg_catalog.jsonb_build_object('collected_revenue',v_totals.collected_revenue,
      'successful_payment_count',v_totals.successful_payments,
      'average_order_value',CASE WHEN v_totals.successful_payments=0 THEN 0 ELSE pg_catalog.round(v_totals.collected_revenue/v_totals.successful_payments,2) END,
      'by_payment_method',pg_catalog.jsonb_build_object('cash',v_totals.cash_revenue,'gcash_counter',v_totals.gcash_counter_revenue,
        'gcash_online',v_totals.gcash_online_revenue),
      'by_order_type',pg_catalog.jsonb_build_object('registered',v_totals.registered_revenue,'walk_in',v_totals.walk_in_revenue)),
    'daily_sales',v_daily,'service_performance',v_services,'branch_performance',v_branch_rows,
    'resource_utilization',v_movement,'inventory_status',v_inventory,
    'queue_performance',v_queue,'tarpaulin_production',v_tarpaulin);
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_minimum_threshold(p_branch_id uuid, p_inventory_item_id uuid, p_expected_minimum_threshold numeric, p_target_minimum_threshold numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_quantity numeric(14,4); v_old numeric(14,4);
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_expected_minimum_threshold IS NULL OR p_target_minimum_threshold IS NULL
    OR p_expected_minimum_threshold::text IN ('NaN','Infinity','-Infinity')
    OR p_target_minimum_threshold::text IN ('NaN','Infinity','-Infinity')
    OR p_expected_minimum_threshold<0 OR p_target_minimum_threshold<0
    OR p_expected_minimum_threshold>9999999999.9999 OR p_target_minimum_threshold>9999999999.9999
    OR p_expected_minimum_threshold<>pg_catalog.round(p_expected_minimum_threshold,4)
    OR p_target_minimum_threshold<>pg_catalog.round(p_target_minimum_threshold,0) THEN
    RAISE EXCEPTION 'Invalid threshold' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) OR
    NOT EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id AND is_active) THEN
    RAISE EXCEPTION 'Branch or active item unavailable' USING ERRCODE='P0002'; END IF;
  SELECT quantity_on_hand,minimum_threshold INTO v_quantity,v_old FROM public.branch_inventory
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Balance unavailable' USING ERRCODE='P0002'; END IF;
  IF v_old<>p_expected_minimum_threshold THEN
    RAISE EXCEPTION 'Inventory threshold changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.branch_inventory SET minimum_threshold=p_target_minimum_threshold
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
  RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
    'quantity_on_hand',v_quantity,'previous_minimum_threshold',v_old,'minimum_threshold',p_target_minimum_threshold,
    'is_low_stock',v_quantity<=p_target_minimum_threshold,
    'stock_status',CASE WHEN v_quantity=0 THEN 'out_of_stock'
      WHEN v_quantity<=p_target_minimum_threshold THEN 'low_stock' ELSE 'in_stock' END);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.restock_super_admin_branch_inventory(p_branch_id uuid, p_inventory_item_id uuid, p_quantity numeric, p_idempotency_key text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_actor uuid; v_before numeric(14,4); v_after numeric; v_reason text; v_old record;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  v_actor:=public.current_profile_id();
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0
    OR p_quantity<>pg_catalog.trunc(p_quantity) OR p_quantity>9999999999.9999 THEN
    RAISE EXCEPTION 'Invalid restock quantity' USING ERRCODE='22023'; END IF;
  IF p_idempotency_key IS NULL OR p_idempotency_key !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$' THEN
    RAISE EXCEPTION 'Invalid request identifier' USING ERRCODE='22023'; END IF;
  v_reason:=NULLIF(pg_catalog.btrim(p_reason),'');
  IF v_reason IS NOT NULL AND pg_catalog.char_length(v_reason)>200 THEN RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) OR
    NOT EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id AND is_active) THEN
    RAISE EXCEPTION 'Branch or active item unavailable' USING ERRCODE='P0002'; END IF;
  SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Balance unavailable' USING ERRCODE='P0002'; END IF;
  SELECT transaction_type,branch_id,inventory_item_id,performed_by,quantity_delta,reason,quantity_before,quantity_after
    INTO v_old FROM public.inventory_transactions WHERE idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF v_old.transaction_type='manual_restock'::public.inventory_transaction_type AND v_old.branch_id=p_branch_id
      AND v_old.inventory_item_id=p_inventory_item_id AND v_old.performed_by=v_actor AND v_old.quantity_delta=p_quantity
      AND v_old.reason IS NOT DISTINCT FROM v_reason THEN
      RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
        'quantity_before',v_old.quantity_before,'quantity_added',v_old.quantity_delta,
        'quantity_on_hand',v_old.quantity_after,'already_applied',true); END IF;
    RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
  v_after:=v_before+p_quantity;
  IF v_after>9999999999.9999 THEN RAISE EXCEPTION 'Balance exceeds supported range' USING ERRCODE='22003'; END IF;
  UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
    quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES(p_branch_id,p_inventory_item_id,'manual_restock',p_quantity,v_before,v_after,v_actor,p_idempotency_key,v_reason,
      pg_catalog.jsonb_build_object('source','super_admin_inventory_ui','operation','restock'));
  RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
    'quantity_before',v_before,'quantity_added',p_quantity,'quantity_on_hand',v_after,'already_applied',false);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.adjust_super_admin_branch_inventory(p_branch_id uuid, p_inventory_item_id uuid, p_quantity_delta numeric, p_idempotency_key text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_actor uuid; v_before numeric(14,4); v_after numeric; v_reason text; v_old record;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  v_actor:=public.current_profile_id();
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_quantity_delta IS NULL OR p_quantity_delta::text IN ('NaN','Infinity','-Infinity') OR p_quantity_delta=0
    OR p_quantity_delta<>pg_catalog.trunc(p_quantity_delta) OR pg_catalog.abs(p_quantity_delta)>9999999999.9999 THEN
    RAISE EXCEPTION 'Invalid adjustment quantity' USING ERRCODE='22023'; END IF;
  IF p_idempotency_key IS NULL OR p_idempotency_key !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$' THEN
    RAISE EXCEPTION 'Invalid request identifier' USING ERRCODE='22023'; END IF;
  v_reason:=pg_catalog.btrim(p_reason);
  IF v_reason IS NULL OR v_reason='' OR pg_catalog.char_length(v_reason)>200 THEN RAISE EXCEPTION 'Adjustment reason required' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) OR
    NOT EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id AND is_active) THEN
    RAISE EXCEPTION 'Branch or active item unavailable' USING ERRCODE='P0002'; END IF;
  SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Balance unavailable' USING ERRCODE='P0002'; END IF;
  SELECT transaction_type,branch_id,inventory_item_id,performed_by,quantity_delta,reason,quantity_before,quantity_after
    INTO v_old FROM public.inventory_transactions WHERE idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF v_old.transaction_type='manual_adjustment'::public.inventory_transaction_type AND v_old.branch_id=p_branch_id
      AND v_old.inventory_item_id=p_inventory_item_id AND v_old.performed_by=v_actor AND v_old.quantity_delta=p_quantity_delta
      AND v_old.reason=v_reason THEN
      RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
        'quantity_before',v_old.quantity_before,'quantity_adjusted',v_old.quantity_delta,
        'quantity_on_hand',v_old.quantity_after,'already_applied',true); END IF;
    RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
  v_after:=v_before+p_quantity_delta;
  IF v_after<0 OR v_after>9999999999.9999 THEN RAISE EXCEPTION 'Balance outside supported range' USING ERRCODE='22003'; END IF;
  UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
    quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES(p_branch_id,p_inventory_item_id,'manual_adjustment',p_quantity_delta,v_before,v_after,v_actor,p_idempotency_key,v_reason,
      pg_catalog.jsonb_build_object('source','super_admin_inventory_ui','operation','adjustment'));
  RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
    'quantity_before',v_before,'quantity_adjusted',p_quantity_delta,'quantity_on_hand',v_after,'already_applied',false);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.get_super_admin_inventory_transactions(p_branch_id uuid DEFAULT NULL::uuid, p_page integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_page integer; v_total bigint; v_items jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) THEN
    RAISE EXCEPTION 'Selected branch unavailable' USING ERRCODE='P0002'; END IF;
  v_page:=CASE WHEN COALESCE(p_page,1)<1 THEN 1 ELSE COALESCE(p_page,1) END;
  SELECT count(*) INTO v_total FROM public.inventory_transactions t WHERE p_branch_id IS NULL OR t.branch_id=p_branch_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',x.id,'branch_id',x.branch_id,
    'branch_name',x.branch_name,'inventory_item_id',x.inventory_item_id,'item_display_name',x.item_display_name,
    'item_code',x.item_code,'base_unit',x.base_unit,'transaction_type',x.transaction_type,
    'quantity_delta',x.quantity_delta,'quantity_before',x.quantity_before,'quantity_after',x.quantity_after,
    'performed_by',x.performed_by,'actor_display_name',x.actor_display_name,
    'actor_source',CASE WHEN x.transaction_type='automatic_deduction'::public.inventory_transaction_type THEN 'Release engine'
      WHEN x.transaction_type='system_adjustment'::public.inventory_transaction_type THEN 'System'
      WHEN x.actor_role='super_admin'::public.user_role THEN 'Super Admin'
      WHEN x.actor_role='branch_admin'::public.user_role THEN 'Branch Admin' ELSE 'Unknown actor' END,
    'order_id',x.order_id,'release_record_id',x.release_record_id,'reason',x.reason,'created_at',x.created_at)
    ORDER BY x.created_at DESC,x.id DESC),'[]'::jsonb) INTO v_items
    FROM (SELECT t.id,t.branch_id,b.name branch_name,t.inventory_item_id,i.display_name item_display_name,
      i.code item_code,i.base_unit,t.transaction_type,t.quantity_delta,t.quantity_before,t.quantity_after,
      t.performed_by,p.full_name actor_display_name,p.role actor_role,t.order_id,t.release_record_id,t.reason,t.created_at
      FROM public.inventory_transactions t JOIN public.branches b ON b.id=t.branch_id
      JOIN public.inventory_items i ON i.id=t.inventory_item_id LEFT JOIN public.profiles p ON p.id=t.performed_by
      WHERE p_branch_id IS NULL OR t.branch_id=p_branch_id
      ORDER BY t.created_at DESC,t.id DESC LIMIT 25 OFFSET ((v_page::bigint-1)*25)) x;
  RETURN pg_catalog.jsonb_build_object('items',v_items,'total_count',v_total,'current_page',v_page,'page_size',25,
    'total_pages',CASE WHEN v_total=0 THEN 0 ELSE pg_catalog.ceil(v_total/25.0)::integer END);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;


DO $owner$ BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_inventory_finishing_owner') THEN
CREATE ROLE swiftpress_inventory_finishing_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
END IF;
IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_inventory_finishing_owner' AND (rolcanlogin OR rolinherit OR rolsuper OR rolbypassrls OR rolcreatedb OR rolcreaterole OR rolreplication)) THEN RAISE EXCEPTION 'Unsafe inventory finishing owner'; END IF;
END $owner$;
GRANT USAGE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
GRANT SELECT (code,is_active) ON public.finishing_options TO swiftpress_inventory_finishing_owner;
GRANT SELECT (finishing_code,is_active) ON public.finishing_rates TO swiftpress_inventory_finishing_owner;
GRANT SELECT (id,code,base_unit,reporting_unit,units_per_reporting_unit,is_active,is_provisional) ON public.inventory_items TO swiftpress_inventory_finishing_owner;
GRANT SELECT (service_code,inventory_item_id,finishing_code,consumption_basis,quantity_per_unit,is_active,formula_parameters) ON public.inventory_usage_rules TO swiftpress_inventory_finishing_owner;
GRANT SELECT (branch_id,inventory_item_id,quantity_on_hand) ON public.branch_inventory TO swiftpress_inventory_finishing_owner;
GRANT SELECT (id,branch_id,service_code) ON public.order_submissions TO swiftpress_inventory_finishing_owner;
CREATE POLICY branch_inventory_finishing_internal_select ON public.branch_inventory FOR SELECT TO swiftpress_inventory_finishing_owner USING (true);
CREATE POLICY order_submissions_finishing_internal_select ON public.order_submissions FOR SELECT TO swiftpress_inventory_finishing_owner USING (true);
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET ROLE swiftpress_inventory_finishing_owner;
CREATE FUNCTION public.swiftpress_finishing_availability(p_submission_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
SELECT coalesce(jsonb_agg(jsonb_build_object('code',f.code,'is_active',f.is_active AND EXISTS(SELECT 1 FROM public.finishing_rates r WHERE r.finishing_code=f.code AND r.is_active),
'quantity_available',coalesce(b.quantity_on_hand,0),'status',CASE
WHEN NOT f.is_active OR NOT EXISTS(SELECT 1 FROM public.finishing_rates r WHERE r.finishing_code=f.code AND r.is_active)
OR NOT coalesce(i.is_active,false) OR NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r WHERE r.service_code=s.service_code AND r.finishing_code=f.code AND r.inventory_item_id=i.id AND r.is_active AND r.quantity_per_unit=1 AND r.consumption_basis='per_selected_item') THEN 'not_available'
WHEN coalesce(b.quantity_on_hand,0)<1 THEN 'out_of_stock' ELSE 'available' END) ORDER BY f.code),'[]'::jsonb)
FROM public.order_submissions s CROSS JOIN public.finishing_options f
LEFT JOIN public.inventory_items i ON i.code=f.code LEFT JOIN public.branch_inventory b ON b.branch_id=s.branch_id AND b.inventory_item_id=i.id
WHERE s.id=p_submission_id AND f.code IN ('folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short');
$f$;
CREATE FUNCTION public.swiftpress_validate_finishing_selection(p_submission_id uuid,p_code text,p_quantity integer) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE a jsonb;
BEGIN
IF p_code IS NULL THEN RAISE EXCEPTION 'Invalid finishing selection' USING ERRCODE='22023'; END IF;
IF p_code='none' THEN RETURN; END IF;
IF NOT EXISTS(SELECT 1 FROM public.finishing_options f JOIN public.finishing_rates r ON r.finishing_code=f.code AND r.is_active WHERE f.code=p_code AND f.is_active) THEN RAISE EXCEPTION 'Finishing is NOT AVAILABLE' USING ERRCODE='22023'; END IF;
IF p_code IN ('folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
SELECT value INTO a FROM jsonb_array_elements(public.swiftpress_finishing_availability(p_submission_id)) WHERE value->>'code'=p_code;
IF a IS NULL OR a->>'status'='not_available' THEN RAISE EXCEPTION 'Finishing is NOT AVAILABLE' USING ERRCODE='22023'; END IF;
IF p_quantity IS NULL OR p_quantity<1 THEN RAISE EXCEPTION 'Invalid finishing quantity' USING ERRCODE='22023'; END IF;
IF (a->>'quantity_available')::numeric<p_quantity THEN RAISE EXCEPTION 'Finishing is OUT OF STOCK' USING ERRCODE='23514'; END IF;
END IF;
END $f$;
CREATE FUNCTION public.swiftpress_require_finishing_inventory(p_service text,p_items jsonb) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_items) f WHERE f->>'finishing_code' IN ('folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND NOT EXISTS(
SELECT 1 FROM public.inventory_items i JOIN public.inventory_usage_rules r ON r.inventory_item_id=i.id
WHERE i.code=f->>'finishing_code' AND i.is_active AND i.base_unit='piece' AND r.service_code=p_service AND r.finishing_code=i.code AND r.is_active AND r.quantity_per_unit=1 AND r.consumption_basis='per_selected_item')) THEN RAISE EXCEPTION 'Physical finishing inventory configuration is unavailable' USING ERRCODE='55000'; END IF;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_finishing_availability(uuid),public.swiftpress_validate_finishing_selection(uuid,text,integer),public.swiftpress_require_finishing_inventory(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_finishing_availability(uuid),public.swiftpress_validate_finishing_selection(uuid,text,integer) TO swiftpress_customer_configuration_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_require_finishing_inventory(text,jsonb) TO swiftpress_registered_order_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_registered_customer_colored_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_paper_stock colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' OR (p_paper_stock IS NULL AND p_paper_size NOT IN('short','a4','long')) OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN('a4','a5')) THEN RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_registered_customer_colored_print_configuration(v_submission_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT(target.file_id,target.page_number)) INTO v_target_count,v_distinct_count FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer);
    IF v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct_count<>v_target_count OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer) LEFT JOIN public.order_files AS f ON f.id=target.file_id AND f.submission_id=v_submission_id AND f.deleted_at IS NULL LEFT JOIN public.file_analyses AS a ON a.file_id=f.id AND a.service_code='colored_print' AND a.status='completed' LEFT JOIN public.file_page_analyses AS p ON p.file_analysis_id=a.id AND p.page_number=target.page_number WHERE f.id IS NULL OR p.id IS NULL OR p.analysis_payload->>'is_blank'<>'false' OR target.quantity IS NULL OR target.quantity<1 OR target.quantity>p_quantity) THEN RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages' USING ERRCODE='22023'; END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer); END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,colored_paper_stock=p_paper_stock,quantity=p_quantity WHERE id=v_submission_id;
  RETURN public.get_registered_customer_colored_print_configuration(v_submission_id);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_bw_print_configuration(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'finishing_code', finishing_record.finishing_code,
        'quantity', finishing_record.quantity,
        'target_file_id', finishing_record.target_file_id,
        'target_page_number', finishing_record.target_page_number
      ) ORDER BY finishing_record.finishing_code, finishing_record.target_file_id, finishing_record.target_page_number)
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code = 'bw_print' AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'bw_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis results are inconsistent' USING ERRCODE='55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_file_result)) <> 5
       OR NOT (v_file_result ? 'file_id' AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name' AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis')
       OR v_file_result ->> 'validation_status' <> 'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <> 'object' THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_analysis_result)) <> 3
       OR NOT (v_analysis_result ? 'status' AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages')
       OR v_analysis_result ->> 'status' <> 'completed'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'total_pages') <> 'number'
       OR v_analysis_result ->> 'total_pages' !~ '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'pages') <> 'array'
       OR pg_catalog.jsonb_array_length(v_analysis_result -> 'pages') <>
         (v_analysis_result ->> 'total_pages')::integer
       OR NOT EXISTS (
         SELECT 1
         FROM public.order_files AS file_record
         WHERE file_record.id = (v_file_result ->> 'file_id')::uuid
           AND file_record.submission_id = p_submission_id
           AND file_record.deleted_at IS NULL
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
       ) THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  SELECT v_result || pg_catalog.jsonb_build_object(
    'files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', file_record.value -> 'file_id',
      'file_sequence', file_record.value -> 'file_sequence',
      'original_file_name', file_record.value -> 'original_file_name',
      'page_count', file_record.value -> 'analysis' -> 'total_pages'
    ) ORDER BY (file_record.value ->> 'file_sequence')::integer)
  )
  INTO v_result
  FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value);

  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_registered_customer_bw_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_target_distinct_count integer;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
     OR p_quantity IS NULL OR p_quantity <= 0
     OR p_finishing_code IS NULL
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
     OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
     OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;

  SELECT submission_record.id INTO v_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id
    AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.order_type='registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code='bw_print' AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'bw_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis results are inconsistent' USING ERRCODE='55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_file_result)) <> 5
       OR NOT (v_file_result ? 'file_id' AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name' AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis')
       OR v_file_result ->> 'validation_status' <> 'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <> 'object' THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_analysis_result)) <> 3
       OR NOT (v_analysis_result ? 'status' AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages')
       OR v_analysis_result ->> 'status' <> 'completed'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'total_pages') <> 'number'
       OR v_analysis_result ->> 'total_pages' !~ '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'pages') <> 'array'
       OR pg_catalog.jsonb_array_length(v_analysis_result -> 'pages') <>
         (v_analysis_result ->> 'total_pages')::integer
       OR NOT EXISTS (
         SELECT 1
         FROM public.order_files AS file_record
         WHERE file_record.id = (v_file_result ->> 'file_id')::uuid
           AND file_record.submission_id = v_submission_id
           AND file_record.deleted_at IS NULL
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
       ) THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_target_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
        AS target(file_id uuid, page_number integer, quantity integer)
      LEFT JOIN public.order_files AS file_record
        ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL
      WHERE file_record.id IS NULL OR target.page_number IS NULL OR target.page_number<1
        OR target.page_number>file_record.page_count OR target.quantity IS NULL
        OR target.quantity<1 OR target.quantity>p_quantity
    ) OR v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets)
      OR v_target_distinct_count<>v_target_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
    SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid,page_number integer,quantity integer);
  END IF;

  UPDATE public.order_submissions SET paper_size=p_paper_size, quantity=p_quantity
  WHERE id=v_submission_id;
  RETURN public.get_registered_customer_bw_print_configuration(v_submission_id);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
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
      )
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_paper_stock colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_distinct_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF p_paper_size IS NULL
     OR p_quantity IS NULL
     OR p_quantity <= 0
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
     OR p_lamination_targets IS NULL
     OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array'
     OR (p_paper_stock IS NULL AND p_paper_size NOT IN ('short', 'a4', 'long'))
     OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN ('a4', 'a5')) THEN
    RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code = 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) = 0)
     OR (p_finishing_code <> 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) <> 0) THEN
    RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT submission_record.id
  INTO v_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );

  IF p_finishing_code = 'lamination' THEN
    SELECT
      pg_catalog.count(*),
      pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);

    IF v_target_count <> pg_catalog.jsonb_array_length(p_lamination_targets)
       OR v_distinct_count <> v_target_count
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
           AS target(file_id uuid, page_number integer, quantity integer)
         LEFT JOIN public.order_files AS file_record
           ON file_record.id = target.file_id
          AND file_record.submission_id = v_submission_id
          AND file_record.deleted_at IS NULL
         LEFT JOIN public.file_analyses AS analysis_record
           ON analysis_record.file_id = file_record.id
          AND analysis_record.service_code = 'colored_print'
          AND analysis_record.status = 'completed'
          AND analysis_record.engine_version IS NOT NULL
          AND pg_catalog.btrim(analysis_record.engine_version) <> ''
          AND analysis_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
         LEFT JOIN public.file_page_analyses AS page_record
           ON page_record.file_analysis_id = analysis_record.id
          AND page_record.page_number = target.page_number
         WHERE file_record.id IS NULL
            OR page_record.id IS NULL
            OR page_record.analysis_payload ->> 'algorithm_version'
                IS DISTINCT FROM 'colored-printable-color-v5'
            OR page_record.analysis_payload ->> 'is_blank' <> 'false'
            OR target.quantity IS NULL
            OR target.quantity < 1
            OR target.quantity > p_quantity
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items
  WHERE submission_id = v_submission_id;

  IF p_finishing_code = 'staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES (v_submission_id, 'staple', p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code = 'lamination' THEN
    INSERT INTO public.submission_finishing_items(
      submission_id, finishing_code, quantity, target_file_id, target_page_number
    )
    SELECT v_submission_id, 'lamination', target.quantity, target.file_id, target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
  END IF;

  UPDATE public.order_submissions
  SET paper_size = p_paper_size,
      colored_paper_stock = p_paper_stock,
      quantity = p_quantity
  WHERE id = v_submission_id
    AND status = 'draft'
    AND configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_colored_print_configuration(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb; v_afa_results jsonb; v_file_result jsonb; v_analysis_result jsonb; v_file_count integer:=0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'paper_stock',s.colored_paper_stock,'quantity',s.quantity,'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.id) FROM public.submission_finishing_items AS i WHERE i.submission_id=s.id),'[]'::jsonb)) INTO v_result FROM public.order_submissions AS s WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL AND s.service_code='colored_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  v_afa_results:=public.get_registered_customer_file_analysis_results(p_submission_id);
  IF v_afa_results IS NULL OR pg_catalog.jsonb_typeof(v_afa_results)<>'object' OR v_afa_results->>'submission_id'<>p_submission_id::text OR v_afa_results->>'service_code'<>'colored_print' OR pg_catalog.jsonb_typeof(v_afa_results->'files')<>'array' THEN RAISE EXCEPTION 'SwiftPress Colored analysis results are inconsistent' USING ERRCODE='55000'; END IF;
  FOR v_file_result IN SELECT value FROM pg_catalog.jsonb_array_elements(v_afa_results->'files') LOOP
    v_file_count:=v_file_count+1; v_analysis_result:=v_file_result->'analysis';
    IF v_file_result->>'validation_status'<>'valid' OR pg_catalog.jsonb_typeof(v_analysis_result)<>'object' OR v_analysis_result->>'status'<>'completed' OR pg_catalog.jsonb_typeof(v_analysis_result->'pages')<>'array' OR pg_catalog.jsonb_array_length(v_analysis_result->'pages')<>(v_analysis_result->>'total_pages')::integer OR NOT EXISTS(SELECT 1 FROM public.order_files AS f WHERE f.id=(v_file_result->>'file_id')::uuid AND f.submission_id=p_submission_id AND f.deleted_at IS NULL AND f.validation_status='valid' AND f.page_count=(v_analysis_result->>'total_pages')::integer AND f.canonical_sha256_hex IS NOT NULL) THEN RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000'; END IF;
  END LOOP;
  IF v_file_count=0 THEN RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000'; END IF;
  SELECT v_result||pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',value->'file_id','file_sequence',value->'file_sequence','original_file_name',value->'original_file_name','page_count',value->'analysis'->'total_pages') ORDER BY (value->>'file_sequence')::integer)) INTO v_result FROM pg_catalog.jsonb_array_elements(v_afa_results->'files');
  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_registered_customer_colored_print_configuration(p_submission_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN('short','a4','long') OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN RAISE EXCEPTION 'SwiftPress Colored configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_registered_customer_colored_print_configuration(v_submission_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT(target.file_id,target.page_number)) INTO v_target_count,v_distinct_count FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer);
    IF v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct_count<>v_target_count OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer) LEFT JOIN public.order_files AS file_record ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='colored_print' AND analysis_record.status='completed' LEFT JOIN public.file_page_analyses AS page_record ON page_record.file_analysis_id=analysis_record.id AND page_record.page_number=target.page_number WHERE file_record.id IS NULL OR page_record.id IS NULL OR page_record.analysis_payload->>'is_blank'<>'false' OR target.quantity IS NULL OR target.quantity<1 OR target.quantity>p_quantity) THEN RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages' USING ERRCODE='22023'; END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer); END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity WHERE id=v_submission_id;
  RETURN public.get_registered_customer_colored_print_configuration(v_submission_id);
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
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
  v_has_paper boolean := false;
  v_has_black boolean := false;
  v_has_color boolean := false;
  v_has_finishing boolean := false;
  v_paper_code text;
  v_stock_code text;
BEGIN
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
        'usage_rule_id', v_rule.id,
        'is_provisional', v_rule.is_provisional,
        'source_pages', v_source,
        'printable_pages', v_printable,
        'blank_pages_skipped', v_blank,
        'paper_stock', v_stock_code
      )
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.get_bw_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;v_files integer;v_ready integer;
BEGIN
 IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT jsonb_build_object('submission_id',s.id,'service_code',s.service_code,'paper_size',s.paper_size,'quantity',s.quantity,
  'finishing_items',COALESCE((SELECT jsonb_agg(jsonb_build_object('finishing_code',i.finishing_code,'quantity',i.quantity,'target_file_id',i.target_file_id,'target_page_number',i.target_page_number) ORDER BY i.finishing_code,i.target_file_id,i.target_page_number) FROM public.submission_finishing_items i WHERE i.submission_id=s.id),'[]'::jsonb),
  'files',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'page_count',f.page_count) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
 INTO v_result FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id=p_guest_session_id AND s.expires_at>clock_timestamp()
 AND s.branch_id=p_guest_branch_id;
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002';END IF;
 SELECT count(*),count(*)FILTER(WHERE f.order_id IS NULL AND f.validation_status='valid' AND f.page_count>0 AND a.id IS NOT NULL AND a.status='completed' AND a.total_pages=f.page_count AND (SELECT count(*) FROM public.file_page_analyses p WHERE p.file_analysis_id=a.id)=f.page_count)
 INTO v_files,v_ready FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id AND a.service_code='bw_print' WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
 IF v_files=0 OR v_ready<>v_files THEN RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';END IF;
 RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.get_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
  v_file_count integer;
  v_ready_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'paper_stock', submission_record.colored_paper_stock,
    'quantity', submission_record.quantity,
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'finishing_code', item.finishing_code,
        'quantity', item.quantity,
        'target_file_id', item.target_file_id,
        'target_page_number', item.target_page_number
      ) ORDER BY item.finishing_code, item.target_file_id, item.target_page_number)
      FROM public.submission_finishing_items AS item
      WHERE item.submission_id = submission_record.id
    ), '[]'::jsonb),
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'page_count', file_record.page_count
      ) ORDER BY file_record.file_sequence)
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp();

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    pg_catalog.count(*),
    pg_catalog.count(*) FILTER (WHERE
      file_record.order_id IS NULL
      AND file_record.validation_status = 'valid'
      AND file_record.page_count > 0
      AND file_record.canonical_sha256_hex IS NOT NULL
      AND analysis_record.id IS NOT NULL
      AND analysis_record.status = 'completed'
      AND analysis_record.engine_version IS NOT NULL
      AND pg_catalog.btrim(analysis_record.engine_version) <> ''
      AND analysis_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
      AND analysis_record.total_pages = file_record.page_count
      AND (SELECT pg_catalog.count(*)
           FROM public.file_page_analyses AS page_record
           WHERE page_record.file_analysis_id = analysis_record.id) = file_record.page_count
      AND NOT EXISTS (
        SELECT 1
        FROM public.file_page_analyses AS page_record
        WHERE page_record.file_analysis_id = analysis_record.id
          AND page_record.analysis_payload ->> 'algorithm_version'
              IS DISTINCT FROM 'colored-printable-color-v5'
      )
    )
  INTO v_file_count, v_ready_count
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'colored_print'
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_ready_count <> v_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_result || pg_catalog.jsonb_build_object('finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
GRANT swiftpress_colored_cost_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
SET ROLE swiftpress_colored_cost_owner;
CREATE OR REPLACE FUNCTION public.calculate_colored_print_cost_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_base_tier text;
  v_visual_tier text;
  v_tier_label text;
  v_file_count integer;
  v_active_file_count integer;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_page_total numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files jsonb;
  v_page_work jsonb;
  v_pages jsonb;
  v_finishing jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_stock_name text;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.paper_size IS NULL
     OR v_submission.quantity <= 0
     OR (
       v_submission.colored_paper_stock IS NULL
       AND v_submission.paper_size NOT IN ('short', 'a4', 'long')
     )
     OR (
       v_submission.colored_paper_stock IS NOT NULL
       AND v_submission.paper_size NOT IN ('a4', 'a5')
     ) THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  v_stock_name := CASE v_submission.colored_paper_stock
    WHEN 'c2s_glossy_120' THEN 'C2S Glossy â€” 120 gsm'
    WHEN 'c2s_glossy_150' THEN 'C2S Glossy â€” 150 gsm'
    WHEN 'c2s_matte_150' THEN 'C2S Matte â€” 150 gsm'
    ELSE 'Standard Bond'
  END;

  SELECT
    counts.source_pages,
    counts.printable_pages,
    counts.blank_pages,
    counts.monochrome_pages,
    counts.actual_color_pages
  INTO v_source, v_printable, v_blank, v_mono, v_color
  FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;

  IF v_source IS NULL OR v_printable IS NULL OR v_printable = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'canonical_sha256_hex', file_record.canonical_sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )
  INTO v_file_count, v_active_file_count, v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_file_count <> v_active_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    COALESCE(
      pg_catalog.bool_or(
        page_record.analysis_payload->>'algorithm_version'
          IS DISTINCT FROM 'colored-printable-color-v5'
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
          page_record.analysis_payload->>'page_classification'
          WHEN 'BLANK' THEN 'blank'
          WHEN 'MONOCHROME' THEN 'bw'
          ELSE 'colored'
        END
        OR page_record.coverage_tier_id IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(
          page_record.analysis_payload->'commercial_coverage_pct'
        ) IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(
            page_record.analysis_payload->'colored_pricing_coverage_pct'
          ) IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR (
          page_record.analysis_payload->>'color_detection_state' = 'UNCERTAIN'
          AND page_record.analysis_payload->>'page_classification' <> 'ACTUAL_COLOR'
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'BLANK'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'true'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only'
              IS DISTINCT FROM 'false'
          )
        )
      ),
      false
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'page_number', page_record.page_number,
        'analysis_payload', page_record.analysis_payload,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence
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
        'colored_coverage_pct', page_record.colored_coverage_pct,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_invalid_evidence, v_page_work, v_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'colored_print'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      page_number integer,
      analysis_payload jsonb,
      colored_pricing_coverage_pct numeric,
      original_file_name text,
      file_sequence integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'page_classification' = 'BLANK' THEN
      v_base_tier := 'colored_blank';
      v_tier_label := 'Blank';
    ELSIF v_page.analysis_payload->>'page_classification' = 'MONOCHROME' THEN
      v_base_tier := CASE
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 25
          THEN 'bw_minimum'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 50
          THEN 'bw_quarter'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 75
          THEN 'bw_half'
        ELSE 'bw_whole'
      END;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND tier_record.tier_code = v_base_tier
        AND rate_record.is_active
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable'
          USING ERRCODE = '55000';
      END IF;

      IF v_page.analysis_payload->>'visual_only' <> 'true' THEN
        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - Monochrome â€” B&W Pricing',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'base',
            'classification', 'MONOCHROME',
            'pricing_family', 'bw',
            'bw_tier_code', v_base_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'visual_content_state' = 'DETECTED' THEN
        v_visual_tier := CASE
          WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50
            THEN 'bw_visual_high'
          ELSE 'bw_visual_low'
        END;

        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = v_visual_tier
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W visual surcharge',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'visual_content',
            'classification', 'MONOCHROME',
            'bw_tier_code', v_visual_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'logo_state' = 'DETECTED' THEN
        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = 'bw_logo'
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W logo',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'logo',
            'classification', 'MONOCHROME'
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      CONTINUE;
    ELSE
      v_base_tier := CASE
        WHEN v_page.colored_pricing_coverage_pct <= 17.29 THEN 'colored_minimum'
        WHEN v_page.colored_pricing_coverage_pct <= 26.73 THEN 'colored_quarter'
        WHEN v_page.colored_pricing_coverage_pct <= 40.97 THEN 'colored_medium'
        ELSE 'colored_whole'
      END;
      v_tier_label := CASE v_base_tier
        WHEN 'colored_minimum' THEN 'Minimum Color'
        WHEN 'colored_quarter' THEN 'Quarter Color'
        WHEN 'colored_medium' THEN 'Medium Color'
        ELSE 'Whole Color'
      END;
    END IF;

    SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
    INTO v_rate
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE rate_record.service_code = 'colored_print'
      AND rate_record.paper_size=v_submission.paper_size
      AND tier_record.tier_code = v_base_tier
      AND rate_record.is_active
      AND tier_record.is_active;

    IF NOT FOUND OR (v_base_tier = 'colored_blank' AND v_rate.amount<>0) THEN
      RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable'
        USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'colored_print', v_page.id,
      v_rate.id,
      pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,
        v_page.page_number,
        v_tier_label
      ),
      v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.analysis_payload->>'page_classification',
        'pricing_family', CASE
          WHEN v_base_tier = 'colored_blank' THEN 'blank'
          ELSE 'colored'
        END,
        'colored_tier_code', v_base_tier,
        'colored_pricing_coverage_pct', v_page.colored_pricing_coverage_pct,
        'bw_surcharges_applied', false,
        'production_skipped', v_base_tier = 'colored_blank'
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  FOR v_rate IN
    SELECT
      finishing_item.*,
      rate_record.id AS rate_id,
      rate_record.amount,
      rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_item
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_item.finishing_code
     AND rate_record.is_active
    WHERE finishing_item.submission_id = p_submission_id
    ORDER BY finishing_item.id
  LOOP
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'colored_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        WHEN 'folder_long' THEN 'Folder - Long'
        WHEN 'folder_short' THEN 'Folder - Short'
        WHEN 'expanding_envelope_long' THEN 'Expanding Envelope - Long'
        WHEN 'expanding_envelope_short' THEN 'Expanding Envelope - Short'
        WHEN 'brown_envelope_long' THEN 'Brown Envelope - Long'
        WHEN 'brown_envelope_short' THEN 'Brown Envelope - Short'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'finishing_code',v_rate.finishing_code, 'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'),
      0
    ),
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (
        WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
      ),
      0
    )
  INTO v_page_total, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_item) ORDER BY finishing_item.id),
    '[]'::jsonb
  )
  INTO v_finishing
  FROM public.submission_finishing_items AS finishing_item
  WHERE finishing_item.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_source,
      subtotal_amount = v_page_total,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_total + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version', 5,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', 'colored-printable-color-v5',
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'paper_stock', v_submission.colored_paper_stock,
        'paper_stock_display_name', v_stock_name,
        'copies', v_submission.quantity,
        'source_pages_per_copy', v_source,
        'printable_pages_per_copy', v_printable,
        'blank_pages_skipped_per_copy', v_blank,
        'monochrome_pages_per_copy', v_mono,
        'actual_color_pages_per_copy', v_color,
        'files', v_files,
        'page_analyses', v_pages,
        'finishing_items', v_finishing,
        'subtotal_amount', v_page_total,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_total + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_colored_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres;
GRANT swiftpress_colored_cost_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
SET ROLE swiftpress_colored_cost_owner;
CREATE OR REPLACE FUNCTION public.calculate_registered_customer_colored_print_cost_engine(p_customer_id uuid, p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_page record;
  v_rate record;
  v_base_tier text;
  v_visual_tier text;
  v_tier_label text;
  v_file_count integer;
  v_active_file_count integer;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_page_total numeric(12,2);
  v_finishing_total numeric(12,2);
  v_files jsonb;
  v_page_work jsonb;
  v_pages jsonb;
  v_finishing jsonb;
  v_invalid_evidence boolean;
  v_provisional boolean := false;
  v_stock_name text;
BEGIN
  IF p_customer_id IS NULL OR p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = p_customer_id
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND service_code = 'colored_print'
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.paper_size IS NULL
     OR v_submission.quantity <= 0
     OR (
       v_submission.colored_paper_stock IS NULL
       AND v_submission.paper_size NOT IN ('short', 'a4', 'long')
     )
     OR (
       v_submission.colored_paper_stock IS NOT NULL
       AND v_submission.paper_size NOT IN ('a4', 'a5')
     ) THEN
    RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  v_stock_name := CASE v_submission.colored_paper_stock
    WHEN 'c2s_glossy_120' THEN 'C2S Glossy â€” 120 gsm'
    WHEN 'c2s_glossy_150' THEN 'C2S Glossy â€” 150 gsm'
    WHEN 'c2s_matte_150' THEN 'C2S Matte â€” 150 gsm'
    ELSE 'Standard Bond'
  END;

  SELECT
    counts.source_pages,
    counts.printable_pages,
    counts.blank_pages,
    counts.monochrome_pages,
    counts.actual_color_pages
  INTO v_source, v_printable, v_blank, v_mono, v_color
  FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;

  IF v_source IS NULL OR v_printable IS NULL OR v_printable = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )::integer,
    pg_catalog.count(*)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'sha256_hex', file_record.sha256_hex,
        'canonical_sha256_hex', file_record.canonical_sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      ) ORDER BY file_record.file_sequence
    ) FILTER (
      WHERE file_record.order_id IS NULL
        AND file_record.validation_status = 'valid'
        AND file_record.canonical_sha256_hex IS NOT NULL
        AND analysis_record.id IS NOT NULL
        AND analysis_record.service_code = 'colored_print'
        AND analysis_record.status = 'completed'
        AND analysis_record.total_pages = file_record.page_count
    )
  INTO v_file_count, v_active_file_count, v_files
  FROM public.order_files AS file_record
  LEFT JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
  WHERE file_record.submission_id = p_submission_id
    AND file_record.deleted_at IS NULL;

  IF v_file_count = 0 OR v_file_count <> v_active_file_count THEN
    RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    COALESCE(
      pg_catalog.bool_or(
        page_record.analysis_payload->>'algorithm_version'
          IS DISTINCT FROM 'colored-printable-color-v5'
        OR page_record.analysis_payload->>'page_classification'
          NOT IN ('BLANK', 'MONOCHROME', 'ACTUAL_COLOR')
        OR page_record.analysis_payload->>'pricing_override' IS NOT NULL
        OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE
          page_record.analysis_payload->>'page_classification'
          WHEN 'BLANK' THEN 'blank'
          WHEN 'MONOCHROME' THEN 'bw'
          ELSE 'colored'
        END
        OR page_record.coverage_tier_id IS NULL
        OR page_record.colored_coverage_pct IS NULL
        OR page_record.colored_coverage_pct NOT BETWEEN 0 AND 100
        OR page_record.colored_pricing_coverage_pct IS NULL
        OR page_record.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100
        OR pg_catalog.jsonb_typeof(
          page_record.analysis_payload->'commercial_coverage_pct'
        ) IS DISTINCT FROM 'number'
        OR CASE
          WHEN pg_catalog.jsonb_typeof(
            page_record.analysis_payload->'colored_pricing_coverage_pct'
          ) IS DISTINCT FROM 'number' THEN true
          ELSE (page_record.analysis_payload->>'colored_pricing_coverage_pct')::numeric
            IS DISTINCT FROM page_record.colored_pricing_coverage_pct
        END
        OR page_record.analysis_payload->>'color_detection_state'
          NOT IN ('NOT_DETECTED', 'DETECTED', 'UNCERTAIN')
        OR (
          page_record.analysis_payload->>'color_detection_state' = 'UNCERTAIN'
          AND page_record.analysis_payload->>'page_classification' <> 'ACTUAL_COLOR'
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'BLANK'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'true'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.colored_pricing_coverage_pct <> 0
          )
        )
        OR (
          page_record.analysis_payload->>'page_classification' = 'ACTUAL_COLOR'
          AND (
            page_record.analysis_payload->>'is_blank' IS DISTINCT FROM 'false'
            OR page_record.analysis_payload->>'color_detection_state' = 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_surcharge_tier' IS NOT NULL
            OR page_record.analysis_payload->>'logo_state'
              IS DISTINCT FROM 'NOT_DETECTED'
            OR page_record.analysis_payload->>'visual_only'
              IS DISTINCT FROM 'false'
          )
        )
      ),
      false
    ),
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', page_record.id,
        'page_number', page_record.page_number,
        'analysis_payload', page_record.analysis_payload,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'original_file_name', file_record.original_file_name,
        'file_sequence', file_record.file_sequence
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
        'colored_coverage_pct', page_record.colored_coverage_pct,
        'colored_pricing_coverage_pct', page_record.colored_pricing_coverage_pct,
        'analysis_payload', page_record.analysis_payload
      ) ORDER BY file_record.file_sequence, page_record.page_number
    )
  INTO v_invalid_evidence, v_page_work, v_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id = page_record.file_analysis_id
   AND analysis_record.service_code = 'colored_print'
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  WHERE file_record.submission_id = p_submission_id;

  IF v_invalid_evidence THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  FOR v_page IN
    SELECT page_data.*
    FROM pg_catalog.jsonb_to_recordset(v_page_work) AS page_data(
      id bigint,
      page_number integer,
      analysis_payload jsonb,
      colored_pricing_coverage_pct numeric,
      original_file_name text,
      file_sequence integer
    )
    ORDER BY page_data.file_sequence, page_data.page_number
  LOOP
    IF v_page.analysis_payload->>'page_classification' = 'BLANK' THEN
      v_base_tier := 'colored_blank';
      v_tier_label := 'Blank';
    ELSIF v_page.analysis_payload->>'page_classification' = 'MONOCHROME' THEN
      v_base_tier := CASE
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 25
          THEN 'bw_minimum'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 50
          THEN 'bw_quarter'
        WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric <= 75
          THEN 'bw_half'
        ELSE 'bw_whole'
      END;

      SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
      INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record
        ON tier_record.id = rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print'
        AND rate_record.paper_size IS NULL
        AND tier_record.tier_code = v_base_tier
        AND rate_record.is_active
        AND tier_record.is_active;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable'
          USING ERRCODE = '55000';
      END IF;

      IF v_page.analysis_payload->>'visual_only' <> 'true' THEN
        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - Monochrome â€” B&W Pricing',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'base',
            'classification', 'MONOCHROME',
            'pricing_family', 'bw',
            'bw_tier_code', v_base_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'visual_content_state' = 'DETECTED' THEN
        v_visual_tier := CASE
          WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50
            THEN 'bw_visual_high'
          ELSE 'bw_visual_low'
        END;

        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = v_visual_tier
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W visual surcharge',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'visual_content',
            'classification', 'MONOCHROME',
            'bw_tier_code', v_visual_tier
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      IF v_page.analysis_payload->>'logo_state' = 'DETECTED' THEN
        SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
        INTO v_rate
        FROM public.document_print_rates AS rate_record
        JOIN public.coverage_tiers AS tier_record
          ON tier_record.id = rate_record.coverage_tier_id
        WHERE rate_record.service_code = 'bw_print'
          AND rate_record.paper_size IS NULL
          AND tier_record.tier_code = 'bw_logo'
          AND rate_record.is_active
          AND tier_record.is_active;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable'
            USING ERRCODE = '55000';
        END IF;

        INSERT INTO public.submission_cost_items (
          submission_id, item_type, service_code, file_page_analysis_id,
          document_print_rate_id, description, quantity, unit_amount,
          is_provisional_snapshot, metadata
        ) VALUES (
          p_submission_id, 'document_page', 'colored_print', v_page.id,
          v_rate.id,
          pg_catalog.format(
            '%s - Page %s - B&W logo',
            v_page.original_file_name,
            v_page.page_number
          ),
          v_submission.quantity, v_rate.amount, v_rate.is_provisional,
          pg_catalog.jsonb_build_object(
            'component', 'logo',
            'classification', 'MONOCHROME'
          )
        );
        v_provisional := v_provisional OR v_rate.is_provisional;
      END IF;

      CONTINUE;
    ELSE
      v_base_tier := CASE
        WHEN v_page.colored_pricing_coverage_pct <= 17.29 THEN 'colored_minimum'
        WHEN v_page.colored_pricing_coverage_pct <= 26.73 THEN 'colored_quarter'
        WHEN v_page.colored_pricing_coverage_pct <= 40.97 THEN 'colored_medium'
        ELSE 'colored_whole'
      END;
      v_tier_label := CASE v_base_tier
        WHEN 'colored_minimum' THEN 'Minimum Color'
        WHEN 'colored_quarter' THEN 'Quarter Color'
        WHEN 'colored_medium' THEN 'Medium Color'
        ELSE 'Whole Color'
      END;
    END IF;

    SELECT rate_record.id, rate_record.amount, rate_record.is_provisional
    INTO v_rate
    FROM public.document_print_rates AS rate_record
    JOIN public.coverage_tiers AS tier_record
      ON tier_record.id = rate_record.coverage_tier_id
    WHERE rate_record.service_code = 'colored_print'
      AND rate_record.paper_size=v_submission.paper_size
      AND tier_record.tier_code = v_base_tier
      AND rate_record.is_active
      AND tier_record.is_active;

    IF NOT FOUND OR (v_base_tier = 'colored_blank' AND v_rate.amount<>0) THEN
      RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable'
        USING ERRCODE = '55000';
    END IF;

    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, file_page_analysis_id,
      document_print_rate_id, description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'document_page', 'colored_print', v_page.id,
      v_rate.id,
      pg_catalog.format(
        '%s - Page %s - %s',
        v_page.original_file_name,
        v_page.page_number,
        v_tier_label
      ),
      v_submission.quantity, v_rate.amount, v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'component', 'base',
        'classification', v_page.analysis_payload->>'page_classification',
        'pricing_family', CASE
          WHEN v_base_tier = 'colored_blank' THEN 'blank'
          ELSE 'colored'
        END,
        'colored_tier_code', v_base_tier,
        'colored_pricing_coverage_pct', v_page.colored_pricing_coverage_pct,
        'bw_surcharges_applied', false,
        'production_skipped', v_base_tier = 'colored_blank'
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  FOR v_rate IN
    SELECT
      finishing_item.*,
      rate_record.id AS rate_id,
      rate_record.amount,
      rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_item
    JOIN public.finishing_rates AS rate_record
      ON rate_record.finishing_code = finishing_item.finishing_code
     AND rate_record.is_active
    WHERE finishing_item.submission_id = p_submission_id
    ORDER BY finishing_item.id
  LOOP
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, finishing_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id,
      v_rate.finishing_code::public.cost_item_type,
      'colored_print',
      v_rate.rate_id,
      CASE v_rate.finishing_code
        WHEN 'staple' THEN 'Staple'
        WHEN 'folder' THEN 'Folder'
        WHEN 'folder_long' THEN 'Folder - Long'
        WHEN 'folder_short' THEN 'Folder - Short'
        WHEN 'expanding_envelope_long' THEN 'Expanding Envelope - Long'
        WHEN 'expanding_envelope_short' THEN 'Expanding Envelope - Short'
        WHEN 'brown_envelope_long' THEN 'Brown Envelope - Long'
        WHEN 'brown_envelope_short' THEN 'Brown Envelope - Short'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'finishing_code',v_rate.finishing_code, 'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'),
      0
    ),
    COALESCE(
      pg_catalog.sum(line_amount) FILTER (
        WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
      ),
      0
    )
  INTO v_page_total, v_finishing_total
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_item) ORDER BY finishing_item.id),
    '[]'::jsonb
  )
  INTO v_finishing
  FROM public.submission_finishing_items AS finishing_item
  WHERE finishing_item.submission_id = p_submission_id;

  UPDATE public.order_submissions
  SET total_pages = v_source,
      subtotal_amount = v_page_total,
      finishing_amount = v_finishing_total,
      addon_amount = 0,
      total_amount = v_page_total + v_finishing_total,
      uses_provisional_configuration = v_provisional,
      calculation_snapshot = pg_catalog.jsonb_build_object(
        'version', 5,
        'calculated_at', pg_catalog.clock_timestamp(),
        'service_code', 'colored_print',
        'algorithm_version', 'colored-printable-color-v5',
        'branch_id', v_submission.branch_id,
        'paper_size', v_submission.paper_size,
        'paper_stock', v_submission.colored_paper_stock,
        'paper_stock_display_name', v_stock_name,
        'copies', v_submission.quantity,
        'source_pages_per_copy', v_source,
        'printable_pages_per_copy', v_printable,
        'blank_pages_skipped_per_copy', v_blank,
        'monochrome_pages_per_copy', v_mono,
        'actual_color_pages_per_copy', v_color,
        'files', v_files,
        'page_analyses', v_pages,
        'finishing_items', v_finishing,
        'subtotal_amount', v_page_total,
        'finishing_amount', v_finishing_total,
        'total_amount', v_page_total + v_finishing_total
      )
  WHERE id = p_submission_id;

  RETURN public.get_registered_customer_colored_print_cost_preview_engine(
    p_customer_id,
    p_submission_id
  );
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres;
GRANT swiftpress_bw_cost_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
SET ROLE swiftpress_bw_cost_owner;
CREATE OR REPLACE FUNCTION public.calculate_bw_print_cost_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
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
  IF p_submission_id IS NULL
     OR (
       p_customer_id IS NOT NULL
       AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL)
     )
     OR (
       p_customer_id IS NULL
       AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL)
     ) THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND customer_id = p_customer_id
        AND guest_session_id IS NULL
        AND order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND customer_id IS NULL
        AND order_type = 'walk_in'
        AND guest_session_id = p_guest_session_id
        AND branch_id = p_guest_branch_id
        AND expires_at > pg_catalog.clock_timestamp()
      )
    )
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

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,f.finishing_code,f.quantity) FROM public.submission_finishing_items f WHERE f.submission_id=p_submission_id;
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
        WHEN 'folder_long' THEN 'Folder - Long'
        WHEN 'folder_short' THEN 'Folder - Short'
        WHEN 'expanding_envelope_long' THEN 'Expanding Envelope - Long'
        WHEN 'expanding_envelope_short' THEN 'Expanding Envelope - Short'
        WHEN 'brown_envelope_long' THEN 'Brown Envelope - Long'
        WHEN 'brown_envelope_short' THEN 'Brown Envelope - Short'
        ELSE pg_catalog.format('Lamination - page %s', v_rate.target_page_number)
      END,
      v_rate.quantity,
      v_rate.amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'finishing_code',v_rate.finishing_code, 'target_file_id', v_rate.target_file_id,
        'target_page_number', v_rate.target_page_number
      )
    );
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT
    COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type = 'document_page'), 0),
    COALESCE(pg_catalog.sum(line_amount) FILTER (
      WHERE item_type IN ('staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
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

  RETURN public.get_bw_print_cost_preview_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM postgres;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_bw_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_id uuid; v_count integer; v_distinct integer;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL
    OR p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
    OR p_quantity IS NULL OR p_quantity<=0
    OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
    OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0))
    OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
    OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
    OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.id INTO v_id FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id=p_guest_session_id AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.branch_id=p_guest_branch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT (t.file_id,t.page_number))
    INTO v_count,v_distinct
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
    IF v_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct<>v_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer)
      WHERE t.quantity IS NULL OR t.quantity<1 OR t.quantity>p_quantity
    ) THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination quantity is invalid' USING ERRCODE='22023';
    END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
      SELECT v_id,'lamination',t.quantity,t.file_id,t.page_number
      FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
  END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration changed concurrently' USING ERRCODE='40001'; END IF;
  RETURN public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;

INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES('black_ink','Black Ink','ink_toner','milliliter',NULL,1,0,false,true);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional) SELECT 'bw_print',id,'per_printed_page',1,'{"model":"unconfigured_physical_ink"}',false,true FROM public.inventory_items WHERE code='black_ink';
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional) SELECT 'colored_print',id,'per_printed_page',1,'{"model":"unconfigured_physical_ink"}',false,true FROM public.inventory_items WHERE code='black_ink';
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES('cyan_ink','Cyan Ink','ink_toner','milliliter',NULL,1,0,false,true);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional) SELECT 'colored_print',id,'per_printed_page',1,'{"model":"unconfigured_physical_ink"}',false,true FROM public.inventory_items WHERE code='cyan_ink';
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES('magenta_ink','Magenta Ink','ink_toner','milliliter',NULL,1,0,false,true);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional) SELECT 'colored_print',id,'per_printed_page',1,'{"model":"unconfigured_physical_ink"}',false,true FROM public.inventory_items WHERE code='magenta_ink';
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES('yellow_ink','Yellow Ink','ink_toner','milliliter',NULL,1,0,false,true);
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional) SELECT 'colored_print',id,'per_printed_page',1,'{"model":"unconfigured_physical_ink"}',false,true FROM public.inventory_items WHERE code='yellow_ink';

GRANT SELECT (default_minimum_threshold) ON public.inventory_items TO swiftpress_inventory_finishing_owner;
GRANT UPDATE (reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active) ON public.inventory_items TO swiftpress_inventory_finishing_owner;
GRANT UPDATE (formula_parameters,is_active) ON public.inventory_usage_rules TO swiftpress_inventory_finishing_owner;
GRANT SELECT (id) ON public.branches TO swiftpress_inventory_finishing_owner;
GRANT SELECT (minimum_threshold), UPDATE (quantity_on_hand,minimum_threshold) ON public.branch_inventory TO swiftpress_inventory_finishing_owner;
GRANT SELECT (branch_id,inventory_item_id,quantity_after,created_at,id) ON public.inventory_transactions TO swiftpress_inventory_finishing_owner;
GRANT INSERT (branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata) ON public.inventory_transactions TO swiftpress_inventory_finishing_owner;
GRANT USAGE ON SEQUENCE public.inventory_transactions_id_seq TO swiftpress_inventory_finishing_owner;
CREATE POLICY branch_inventory_physical_cutover_update ON public.branch_inventory FOR UPDATE TO swiftpress_inventory_finishing_owner USING (public.is_super_admin()) WITH CHECK (public.is_super_admin());
CREATE POLICY inventory_transactions_physical_cutover_select ON public.inventory_transactions FOR SELECT TO swiftpress_inventory_finishing_owner USING (public.is_super_admin());
CREATE POLICY inventory_transactions_physical_cutover_insert ON public.inventory_transactions FOR INSERT TO swiftpress_inventory_finishing_owner WITH CHECK (public.is_super_admin() AND transaction_type='system_adjustment' AND performed_by IS NULL);
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_super_admin() TO swiftpress_inventory_finishing_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET ROLE swiftpress_inventory_finishing_owner;

-- Every release checks the entire model, so partial activation fails closed.
CREATE FUNCTION public.swiftpress_physical_ink_model() RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE item_count integer; rule_count integer; coefficient numeric;
BEGIN
PERFORM pg_advisory_xact_lock_shared(hashtextextended('swiftpress:physical-ink-cutover',0));
SELECT count(*) INTO item_count FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND is_active;
IF item_count=0 THEN
 IF EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active) THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
 RETURN false;
END IF;
IF item_count<>4 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield') AND is_active)
OR EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_toner_yield','colored_toner_yield') AND r.is_active)
OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND (base_unit<>'milliliter' OR reporting_unit IS DISTINCT FROM 'bottle'::public.inventory_unit OR units_per_reporting_unit<>trunc(units_per_reporting_unit) OR NOT is_provisional)) THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
SELECT count(*) INTO rule_count FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id
WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active;
IF rule_count<>5 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE r.is_active AND ((i.code='black_ink' AND r.service_code IN ('bw_print','colored_print')) OR (i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.service_code='colored_print')) AND r.finishing_code IS NULL AND r.consumption_basis='per_printed_page' AND r.formula_parameters->>'model'='physical_provisional' AND r.formula_parameters->>'coverage_divisor_pct'='5' AND r.formula_parameters->>'provisional'='true' AND ((i.code='black_ink' AND r.formula_parameters->>'estimation_policy'='black_coverage_provisional' AND NOT (r.formula_parameters ? 'color_policy')) OR (i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.formula_parameters->>'color_policy'='equal_cmy_per_channel')))<>5
OR (SELECT count(DISTINCT r.formula_parameters->>'ml_per_coverage_equivalent') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.is_active)<>1 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;

FOR coefficient IN SELECT (r.formula_parameters->>'ml_per_coverage_equivalent')::numeric FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active LOOP
 IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0 THEN RAISE EXCEPTION 'Incomplete physical ink calibration' USING ERRCODE='55000'; END IF;
END LOOP;
IF (SELECT count(DISTINCT r.formula_parameters->>'ml_per_coverage_equivalent') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.is_active)<>1 THEN RAISE EXCEPTION 'Incompatible equal C/M/Y calibration' USING ERRCODE='55000'; END IF;
RETURN true;
END $f$;

-- Explicit calibration and all existing branch openings form one atomic, one-time cutover.
-- No page-yield quantity is read or converted into milliliters.
CREATE FUNCTION public.configure_super_admin_physical_ink_cutover(p_configuration jsonb,p_branch_openings jsonb,p_request_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE ink record; branch_row record; capacity numeric; threshold numeric; opening numeric; coefficient numeric; current_balance numeric; latest numeric;
BEGIN
IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
IF p_request_id IS NULL OR jsonb_typeof(p_configuration) IS DISTINCT FROM 'object' OR jsonb_typeof(p_branch_openings) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Explicit physical ink configuration required' USING ERRCODE='22023'; END IF;
IF EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND is_active) THEN RAISE EXCEPTION 'Physical ink has already been activated' USING ERRCODE='55000'; END IF;
IF jsonb_array_length(p_branch_openings)<>(SELECT count(*) FROM public.branches)
OR (SELECT count(DISTINCT b.branch_id) FROM jsonb_to_recordset(p_branch_openings) b(branch_id uuid))<>jsonb_array_length(p_branch_openings)
OR EXISTS(SELECT 1 FROM public.branches b WHERE NOT EXISTS(SELECT 1 FROM jsonb_to_recordset(p_branch_openings) x(branch_id uuid) WHERE x.branch_id=b.id)) THEN RAISE EXCEPTION 'Explicit openings for every branch required' USING ERRCODE='22023'; END IF;
-- Validate the complete package before making any balance or lifecycle change.
FOR ink IN SELECT id,code FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') ORDER BY id FOR UPDATE LOOP
 capacity:=(p_configuration->ink.code->>'bottle_ml')::numeric;
 threshold:=(p_configuration->ink.code->>'minimum_threshold_ml')::numeric;
 coefficient:=(p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric;
 IF capacity IS NULL OR threshold IS NULL OR coefficient IS NULL OR capacity::text IN ('NaN','Infinity','-Infinity') OR threshold::text IN ('NaN','Infinity','-Infinity') OR coefficient::text IN ('NaN','Infinity','-Infinity') OR capacity<=0 OR capacity<>trunc(capacity) OR capacity>9999999999 OR threshold<0 OR threshold<>trunc(threshold) OR threshold>9999999999 OR coefficient<=0 OR coefficient>9999999999 OR coefficient<>round(coefficient,4) THEN RAISE EXCEPTION 'Invalid physical ink capacity, whole-mL threshold or calibration' USING ERRCODE='22023'; END IF;
 FOR branch_row IN SELECT value FROM jsonb_array_elements(p_branch_openings) LOOP
  opening:=(branch_row.value->>ink.code)::numeric;
  IF opening IS NULL OR opening::text IN ('NaN','Infinity','-Infinity') OR opening<0 OR opening<>trunc(opening) OR opening>9999999999 THEN RAISE EXCEPTION 'Explicit whole-mL physical opening required' USING ERRCODE='22023'; END IF;
  SELECT quantity_on_hand INTO current_balance FROM public.branch_inventory WHERE branch_id=(branch_row.value->>'branch_id')::uuid AND inventory_item_id=ink.id FOR UPDATE;
  IF NOT FOUND OR current_balance<>0 OR EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id=(branch_row.value->>'branch_id')::uuid AND inventory_item_id=ink.id) THEN RAISE EXCEPTION 'Physical opening requires untouched zero stock' USING ERRCODE='55000'; END IF;
 END LOOP;
END LOOP;
FOR ink IN SELECT id,code FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') ORDER BY id LOOP
 capacity:=(p_configuration->ink.code->>'bottle_ml')::numeric;
 threshold:=(p_configuration->ink.code->>'minimum_threshold_ml')::numeric;
 coefficient:=(p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric;
 UPDATE public.inventory_items SET reporting_unit='bottle',units_per_reporting_unit=capacity,default_minimum_threshold=threshold,is_active=true WHERE id=ink.id;
 UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=jsonb_build_object('model','physical_provisional','coverage_divisor_pct',5,'ml_per_coverage_equivalent',coefficient,'provisional',true,'cutover_request_id',p_request_id)||CASE WHEN ink.code='black_ink' THEN jsonb_build_object('estimation_policy','black_coverage_provisional') ELSE jsonb_build_object('color_policy','equal_cmy_per_channel') END WHERE inventory_item_id=ink.id;
 FOR branch_row IN SELECT value FROM jsonb_array_elements(p_branch_openings) LOOP
  opening:=(branch_row.value->>ink.code)::numeric;
  UPDATE public.branch_inventory SET quantity_on_hand=opening,minimum_threshold=threshold WHERE branch_id=(branch_row.value->>'branch_id')::uuid AND inventory_item_id=ink.id;
  IF opening>0 THEN
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES((branch_row.value->>'branch_id')::uuid,ink.id,'system_adjustment',0,opening,opening,NULL,'physical-ink-opening:'||p_request_id||':'||(branch_row.value->>'branch_id')||':'||ink.code,'Explicit physical ink cutover opening balance',jsonb_build_object('source','physical_ink_cutover','operation','physical_opening_balance','ink_code',ink.code,'provisional',true));
  END IF;
 END LOOP;
END LOOP;
UPDATE public.inventory_usage_rules SET is_active=false WHERE inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield'));
UPDATE public.inventory_items SET is_active=false WHERE code IN ('black_toner_yield','colored_toner_yield');
PERFORM public.swiftpress_physical_ink_model();
RETURN jsonb_build_object('activated',true,'provisional',true,'request_id',p_request_id);
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_physical_ink_model(),public.configure_super_admin_physical_ink_cutover(jsonb,jsonb,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_physical_ink_model() TO swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.configure_super_admin_physical_ink_cutover(jsonb,jsonb,uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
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
      v_required := pg_catalog.round(v_black / 5 * v_order.quantity * (v_rule.formula_parameters->>'ml_per_coverage_equivalent')::numeric,4);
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
          pg_catalog.jsonb_build_object('ink_model','physical_provisional','provisional',true)
          || CASE WHEN v_rule.code='black_ink' THEN
            pg_catalog.jsonb_build_object('estimation_policy','black_coverage_provisional')
          ELSE pg_catalog.jsonb_build_object('color_policy','equal_cmy_per_channel') END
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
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
      v_required := pg_catalog.round(coalesce(v_black_coverage_sum,0)/5 * v_order.quantity * (v_rule.formula_parameters->>'ml_per_coverage_equivalent')::numeric,4);
    ELSIF v_rule.code IN ('cyan_ink','magenta_ink','yellow_ink') AND v_physical THEN
      v_has_color := true;
      v_required := pg_catalog.round(coalesce(v_colored_coverage_sum,0)/5 * v_order.quantity * (v_rule.formula_parameters->>'ml_per_coverage_equivalent')::numeric,4);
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
          pg_catalog.jsonb_build_object('ink_model','physical_provisional','provisional',true)
          || CASE WHEN v_rule.code='black_ink' THEN
            pg_catalog.jsonb_build_object('estimation_policy','black_coverage_provisional')
          ELSE pg_catalog.jsonb_build_object('color_policy','equal_cmy_per_channel') END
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;


GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO swiftpress_inventory_finishing_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
DROP POLICY branch_inventory_physical_cutover_update ON public.branch_inventory;
CREATE POLICY branch_inventory_physical_cutover_update ON public.branch_inventory FOR UPDATE TO swiftpress_inventory_finishing_owner
USING (public.is_super_admin() OR inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('lamination_unit','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz','tarpaulin_eyelets','tarpaulin_hem_tape')))
WITH CHECK (public.is_super_admin() OR inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('lamination_unit','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz','tarpaulin_eyelets','tarpaulin_hem_tape')));
DROP POLICY inventory_transactions_physical_cutover_select ON public.inventory_transactions;
CREATE POLICY inventory_transactions_physical_cutover_select ON public.inventory_transactions FOR SELECT TO swiftpress_inventory_finishing_owner USING (public.is_super_admin() OR inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('lamination_unit','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz','tarpaulin_eyelets','tarpaulin_hem_tape')));
DROP POLICY inventory_transactions_physical_cutover_insert ON public.inventory_transactions;
CREATE POLICY inventory_transactions_physical_cutover_insert ON public.inventory_transactions FOR INSERT TO swiftpress_inventory_finishing_owner WITH CHECK (transaction_type='system_adjustment' AND performed_by IS NULL AND (public.is_super_admin() OR (metadata->>'source'='inventory_finishing_semantics_correction' AND inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('lamination_unit','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz','tarpaulin_eyelets','tarpaulin_hem_tape')))));
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET ROLE swiftpress_inventory_finishing_owner;
CREATE FUNCTION public.swiftpress_normalize_whole_stock() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $normalization$
DECLARE r record; latest numeric; normalized numeric;
BEGIN
FOR r IN SELECT bi.branch_id,bi.inventory_item_id,bi.quantity_on_hand,bi.minimum_threshold,i.code FROM public.branch_inventory bi JOIN public.inventory_items i ON i.id=bi.inventory_item_id
WHERE i.code IN ('lamination_unit','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz','tarpaulin_eyelets','tarpaulin_hem_tape')
ORDER BY bi.branch_id,bi.inventory_item_id FOR UPDATE OF bi LOOP
  IF r.quantity_on_hand<>floor(r.quantity_on_hand) THEN
    SELECT quantity_after INTO latest FROM public.inventory_transactions WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id ORDER BY created_at DESC,id DESC LIMIT 1;
    IF FOUND THEN
      IF latest<>r.quantity_on_hand THEN RAISE EXCEPTION 'Existing inventory ledger mismatch for % / %',r.branch_id,r.code; END IF;
    ELSIF r.quantity_on_hand<>0 THEN
      RAISE EXCEPTION 'Nonzero inventory balance without ledger for % / %',r.branch_id,r.code;
    END IF;
  END IF;
  IF r.quantity_on_hand<>floor(r.quantity_on_hand) THEN
    normalized:=floor(r.quantity_on_hand);
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES(r.branch_id,r.inventory_item_id,'system_adjustment',r.quantity_on_hand,normalized-r.quantity_on_hand,normalized,NULL,
    'inventory-finishing-normalization:'||r.branch_id||':'||r.inventory_item_id,
    'Inventory finishing semantics correction: discard fractional whole-stock residue',
    jsonb_build_object('source','inventory_finishing_semantics_correction','operation','fractional_normalization','prior_balance',r.quantity_on_hand,'normalized_balance',normalized,'discarded_fractional_residue',r.quantity_on_hand-normalized));
    UPDATE public.branch_inventory SET quantity_on_hand=normalized WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id;
  END IF;
  UPDATE public.branch_inventory SET minimum_threshold=ceil(r.minimum_threshold) WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id AND minimum_threshold<>ceil(minimum_threshold);
END LOOP;
END $normalization$;
REVOKE ALL ON FUNCTION public.swiftpress_normalize_whole_stock() FROM PUBLIC,anon,authenticated,service_role;
SELECT public.swiftpress_normalize_whole_stock();
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.initialize_branch_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:physical-ink-cutover',0));
  INSERT INTO public.branch_inventory (
    branch_id,
    inventory_item_id,
    minimum_threshold
  )
  SELECT
    NEW.id,
    inventory_item.id,
    inventory_item.default_minimum_threshold
  FROM public.inventory_items AS inventory_item;

  RETURN NEW;
END;
$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;



CREATE POLICY inventory_usage_rules_finishing_owner_select ON public.inventory_usage_rules FOR SELECT TO swiftpress_inventory_finishing_owner USING (true);

CREATE POLICY inventory_usage_rules_physical_cutover_update ON public.inventory_usage_rules FOR UPDATE TO swiftpress_inventory_finishing_owner USING (public.is_super_admin() AND inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','black_toner_yield','colored_toner_yield'))) WITH CHECK (public.is_super_admin() AND inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','black_toner_yield','colored_toner_yield')));
GRANT swiftpress_super_admin_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
SET ROLE swiftpress_super_admin_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_super_admin_finishing_active(p_code text, p_expected boolean, p_target boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('staple','folder','lamination','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid finishing activation' USING ERRCODE='22023'; END IF;
  IF p_code='folder' AND p_target THEN RAISE EXCEPTION 'Historical generic Folder cannot be activated for new selections' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.finishing_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing option missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Finishing option changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.finishing_rates WHERE finishing_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active finishing rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.finishing_options SET is_active=p_target WHERE code=p_code; END IF;
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres;

COMMIT;
