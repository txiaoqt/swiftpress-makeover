BEGIN;

DO $guard$
DECLARE r pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT * INTO r FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_super_admin_inventory_owner';
  IF NOT FOUND THEN
    CREATE ROLE swiftpress_super_admin_inventory_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  ELSIF r.rolcanlogin OR r.rolinherit OR r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolbypassrls THEN
    RAISE EXCEPTION 'Unsafe SA-4 owner' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m WHERE m.member = 'swiftpress_super_admin_inventory_owner'::pg_catalog.regrole
    OR (m.roleid = 'swiftpress_super_admin_inventory_owner'::pg_catalog.regrole AND
      (m.member <> 'postgres'::pg_catalog.regrole OR m.inherit_option OR m.set_option))) THEN
    RAISE EXCEPTION 'Unexpected SA-4 owner membership' USING ERRCODE = '55000';
  END IF;
  IF (SELECT count(*) FROM pg_catalog.pg_class WHERE relnamespace = 'public'::pg_catalog.regnamespace AND relkind = 'r') <> 40 THEN
    RAISE EXCEPTION 'Unexpected application table count' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES ('branch_inventory'),('inventory_transactions'),('inventory_items'),('branches'),('profiles')) t(name)
    WHERE pg_catalog.to_regclass('public.' || t.name) IS NULL) THEN
    RAISE EXCEPTION 'SA-4 prerequisite table missing' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES ('branch_inventory'),('inventory_transactions')) t(name)
    JOIN pg_catalog.pg_class c ON c.oid = pg_catalog.to_regclass('public.' || t.name) WHERE NOT c.relrowsecurity)
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_trigger WHERE tgrelid = 'public.inventory_transactions'::pg_catalog.regclass
      AND tgname = 'prevent_append_only_mutation' AND NOT tgisinternal AND tgenabled <> 'D') THEN
    RAISE EXCEPTION 'SA-4 RLS or append-only prerequisite changed' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM (VALUES
    ('public.get_branch_inventory()'),
    ('public.restock_branch_inventory(uuid,numeric,text,text)'),
    ('public.adjust_branch_inventory(uuid,numeric,text,text)'),
    ('public.get_branch_inventory_transactions(integer)')) t(signature)
    LEFT JOIN pg_catalog.pg_proc p ON p.oid = pg_catalog.to_regprocedure(t.signature)
    WHERE p.oid IS NULL OR pg_catalog.pg_get_userbyid(p.proowner) <> 'swiftpress_function_owner') THEN
    RAISE EXCEPTION 'Branch Admin inventory RPC ownership changed' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid IN ('public.branches'::pg_catalog.regclass,
    'public.profiles'::pg_catalog.regclass,'public.inventory_items'::pg_catalog.regclass) AND relrowsecurity) THEN
    RAISE EXCEPTION 'SA-4 supporting read table RLS changed; review narrow policies' USING ERRCODE = '55000';
  END IF;
END;
$guard$;

COMMENT ON ROLE swiftpress_super_admin_inventory_owner IS 'Dedicated non-login owner exclusively for protected SA-4 Inventory Administration functions.';
GRANT USAGE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
GRANT USAGE ON TYPE public.inventory_unit, public.inventory_transaction_type, public.user_role TO swiftpress_super_admin_inventory_owner;
GRANT SELECT (id,name,address,is_active) ON public.branches TO swiftpress_super_admin_inventory_owner;
GRANT SELECT (id,full_name,role,is_active) ON public.profiles TO swiftpress_super_admin_inventory_owner;
GRANT SELECT (id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,is_active,is_provisional)
  ON public.inventory_items TO swiftpress_super_admin_inventory_owner;
GRANT SELECT (branch_id,inventory_item_id,quantity_on_hand,minimum_threshold,created_at,updated_at),
  UPDATE (quantity_on_hand,minimum_threshold) ON public.branch_inventory TO swiftpress_super_admin_inventory_owner;
GRANT SELECT (id,branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,
  quantity_after,performed_by,idempotency_key,reason,created_at),
  INSERT (branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,
    idempotency_key,reason,metadata) ON public.inventory_transactions TO swiftpress_super_admin_inventory_owner;
GRANT USAGE, SELECT ON SEQUENCE public.inventory_transactions_id_seq TO swiftpress_super_admin_inventory_owner;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_user_role(),public.is_super_admin()
  TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

CREATE POLICY branch_inventory_sa4_owner_select ON public.branch_inventory FOR SELECT
  TO swiftpress_super_admin_inventory_owner USING (public.is_super_admin());
CREATE POLICY branch_inventory_sa4_owner_update ON public.branch_inventory FOR UPDATE
  TO swiftpress_super_admin_inventory_owner USING (public.is_super_admin()) WITH CHECK (public.is_super_admin());
CREATE POLICY inventory_transactions_sa4_owner_select ON public.inventory_transactions FOR SELECT
  TO swiftpress_super_admin_inventory_owner USING (public.is_super_admin());
CREATE POLICY inventory_transactions_sa4_owner_insert ON public.inventory_transactions FOR INSERT
  TO swiftpress_super_admin_inventory_owner WITH CHECK (public.is_super_admin());

CREATE FUNCTION public.get_super_admin_inventory(p_branch_id uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE v_branches jsonb; v_items jsonb; v_summary jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) THEN
    RAISE EXCEPTION 'Selected branch unavailable' USING ERRCODE='P0002'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',b.id,'name',b.name,'address',b.address,
    'is_active',b.is_active) ORDER BY pg_catalog.lower(b.name),b.id),'[]'::jsonb) INTO v_branches FROM public.branches b;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'branch_id',x.branch_id,'branch_name',x.branch_name,'branch_is_active',x.branch_is_active,
    'inventory_item_id',x.inventory_item_id,'code',x.code,'display_name',x.display_name,'category',x.category,
    'base_unit',x.base_unit,'reporting_unit',x.reporting_unit,'units_per_reporting_unit',x.units_per_reporting_unit,
    'item_is_active',x.item_is_active,'item_is_provisional',x.item_is_provisional,
    'quantity_on_hand',x.quantity_on_hand,'minimum_threshold',x.minimum_threshold,
    'is_low_stock',x.quantity_on_hand<=x.minimum_threshold,
    'stock_status',CASE WHEN x.quantity_on_hand=0 THEN 'out_of_stock'
      WHEN x.quantity_on_hand<=x.minimum_threshold THEN 'low_stock' ELSE 'in_stock' END)
    ORDER BY pg_catalog.lower(x.branch_name),x.branch_id,x.category,pg_catalog.lower(x.display_name),x.inventory_item_id),'[]'::jsonb)
    INTO v_items FROM (SELECT bi.branch_id,b.name branch_name,b.is_active branch_is_active,
      i.id inventory_item_id,i.code,i.display_name,i.category,i.base_unit,i.reporting_unit,i.units_per_reporting_unit,
      i.is_active item_is_active,i.is_provisional item_is_provisional,bi.quantity_on_hand,bi.minimum_threshold
      FROM public.branch_inventory bi JOIN public.branches b ON b.id=bi.branch_id
      JOIN public.inventory_items i ON i.id=bi.inventory_item_id
      WHERE p_branch_id IS NULL OR bi.branch_id=p_branch_id) x;
  SELECT pg_catalog.jsonb_build_object('branch_count',count(DISTINCT b.id),'balance_row_count',count(bi.inventory_item_id),
    'active_item_balance_count',count(*) FILTER (WHERE i.is_active),
    'low_stock_count',count(*) FILTER (WHERE i.is_active AND bi.quantity_on_hand<=bi.minimum_threshold),
    'out_of_stock_count',count(*) FILTER (WHERE i.is_active AND bi.quantity_on_hand=0)) INTO v_summary
    FROM public.branches b LEFT JOIN public.branch_inventory bi ON bi.branch_id=b.id
    LEFT JOIN public.inventory_items i ON i.id=bi.inventory_item_id
    WHERE p_branch_id IS NULL OR b.id=p_branch_id;
  RETURN pg_catalog.jsonb_build_object('selected_branch_id',p_branch_id,'branches',v_branches,'items',v_items,'summary',v_summary);
END;$f$;

CREATE FUNCTION public.restock_super_admin_branch_inventory(p_branch_id uuid,p_inventory_item_id uuid,p_quantity numeric,
  p_idempotency_key text,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE v_actor uuid; v_before numeric(14,4); v_after numeric; v_reason text; v_old record;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  v_actor:=public.current_profile_id();
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0
    OR p_quantity<>pg_catalog.round(p_quantity,4) OR p_quantity>9999999999.9999 THEN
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
END;$f$;

CREATE FUNCTION public.adjust_super_admin_branch_inventory(p_branch_id uuid,p_inventory_item_id uuid,p_quantity_delta numeric,
  p_idempotency_key text,p_reason text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE v_actor uuid; v_before numeric(14,4); v_after numeric; v_reason text; v_old record;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  v_actor:=public.current_profile_id();
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_quantity_delta IS NULL OR p_quantity_delta::text IN ('NaN','Infinity','-Infinity') OR p_quantity_delta=0
    OR p_quantity_delta<>pg_catalog.round(p_quantity_delta,4) OR pg_catalog.abs(p_quantity_delta)>9999999999.9999 THEN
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
END;$f$;

CREATE FUNCTION public.set_super_admin_inventory_minimum_threshold(p_branch_id uuid,p_inventory_item_id uuid,
  p_expected_minimum_threshold numeric,p_target_minimum_threshold numeric) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $f$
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
    OR p_target_minimum_threshold<>pg_catalog.round(p_target_minimum_threshold,4) THEN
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
END;$f$;

CREATE FUNCTION public.get_super_admin_inventory_transactions(p_branch_id uuid DEFAULT NULL,p_page integer DEFAULT 1) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $f$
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
END;$f$;

CREATE FUNCTION public.get_super_admin_inventory_reconciliation(p_branch_id uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $f$
DECLARE v_items jsonb; v_total bigint; v_consistent bigint;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) THEN
    RAISE EXCEPTION 'Selected branch unavailable' USING ERRCODE='P0002'; END IF;
  WITH rows AS (
    SELECT bi.branch_id,b.name branch_name,bi.inventory_item_id,i.display_name item_display_name,i.code item_code,
      i.base_unit,i.is_active item_is_active,bi.quantity_on_hand,t.id,t.quantity_before,t.quantity_after,t.created_at,
      pg_catalog.row_number() OVER (PARTITION BY bi.branch_id,bi.inventory_item_id ORDER BY t.created_at,t.id) rn,
      pg_catalog.lag(t.quantity_after) OVER (PARTITION BY bi.branch_id,bi.inventory_item_id ORDER BY t.created_at,t.id) prior_after
    FROM public.branch_inventory bi JOIN public.branches b ON b.id=bi.branch_id
      JOIN public.inventory_items i ON i.id=bi.inventory_item_id
      LEFT JOIN public.inventory_transactions t ON t.branch_id=bi.branch_id AND t.inventory_item_id=bi.inventory_item_id
    WHERE p_branch_id IS NULL OR bi.branch_id=p_branch_id
  ), checked AS (
    SELECT branch_id,branch_name,inventory_item_id,item_display_name,item_code,base_unit,item_is_active,quantity_on_hand,
      count(id) transaction_count,
      (array_agg(quantity_before ORDER BY created_at,id))[1] first_quantity_before,
      (array_agg(quantity_after ORDER BY created_at DESC,id DESC))[1] latest_quantity_after,
      count(*) FILTER (WHERE rn>1 AND id IS NOT NULL AND quantity_before IS DISTINCT FROM prior_after) chain_break_count
    FROM rows GROUP BY branch_id,branch_name,inventory_item_id,item_display_name,item_code,base_unit,item_is_active,quantity_on_hand
  ), assessed AS (
    SELECT *, array_remove(ARRAY[
      CASE WHEN transaction_count=0 AND quantity_on_hand<>0 THEN 'nonzero_balance_without_ledger' END,
      CASE WHEN transaction_count>0 AND first_quantity_before<>0 THEN 'nonzero_ledger_start' END,
      CASE WHEN chain_break_count>0 THEN 'ledger_chain_break' END,
      CASE WHEN transaction_count>0 AND latest_quantity_after<>quantity_on_hand THEN 'current_balance_mismatch' END
    ],NULL) issues FROM checked
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('branch_id',branch_id,'branch_name',branch_name,
    'inventory_item_id',inventory_item_id,'item_display_name',item_display_name,'item_code',item_code,'base_unit',base_unit,
    'item_is_active',item_is_active,'quantity_on_hand',quantity_on_hand,'transaction_count',transaction_count,
    'first_quantity_before',first_quantity_before,'latest_quantity_after',latest_quantity_after,
    'chain_break_count',chain_break_count,'status',CASE WHEN cardinality(issues)=0 THEN 'consistent' ELSE 'discrepancy' END,
    'issues',issues) ORDER BY pg_catalog.lower(branch_name),branch_id,pg_catalog.lower(item_display_name),inventory_item_id),'[]'::jsonb),
    count(*),count(*) FILTER (WHERE cardinality(issues)=0) INTO v_items,v_total,v_consistent FROM assessed;
  RETURN pg_catalog.jsonb_build_object('selected_branch_id',p_branch_id,
    'summary',pg_catalog.jsonb_build_object('total_checked',v_total,'consistent_count',v_consistent,
      'discrepancy_count',v_total-v_consistent),'items',v_items);
END;$f$;

REVOKE ALL ON FUNCTION public.get_super_admin_inventory(uuid),
  public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text),
  public.adjust_super_admin_branch_inventory(uuid,uuid,numeric,text,text),
  public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric),
  public.get_super_admin_inventory_transactions(uuid,integer),
  public.get_super_admin_inventory_reconciliation(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_inventory(uuid),
  public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text),
  public.adjust_super_admin_branch_inventory(uuid,uuid,numeric,text,text),
  public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric),
  public.get_super_admin_inventory_transactions(uuid,integer),
  public.get_super_admin_inventory_reconciliation(uuid) TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_super_admin_inventory(uuid) OWNER TO swiftpress_super_admin_inventory_owner;
ALTER FUNCTION public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text) OWNER TO swiftpress_super_admin_inventory_owner;
ALTER FUNCTION public.adjust_super_admin_branch_inventory(uuid,uuid,numeric,text,text) OWNER TO swiftpress_super_admin_inventory_owner;
ALTER FUNCTION public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric) OWNER TO swiftpress_super_admin_inventory_owner;
ALTER FUNCTION public.get_super_admin_inventory_transactions(uuid,integer) OWNER TO swiftpress_super_admin_inventory_owner;
ALTER FUNCTION public.get_super_admin_inventory_reconciliation(uuid) OWNER TO swiftpress_super_admin_inventory_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
COMMIT;
