-- Follow-up authorization fix to four-correction QA migrations 181000/181100.
-- Original migrations were already applied to disposable QA and remain immutable.
-- This patch restores source-stock reads under the existing protected transfer owner,
-- without granting UPDATE or allowing direct browser queries.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='45s';

DO $preflight$
BEGIN
 IF current_user<>'postgres'
 OR to_regprocedure('swiftpress_transfer_batches.enforce_minimum()') IS NULL
 OR to_regprocedure('public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)') IS NULL
 OR to_regprocedure('public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)') IS NULL
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('swiftpress_transfer_batches.enforce_minimum()')) IS DISTINCT FROM 'swiftpress_transfer_owner'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)')) IS DISTINCT FROM 'swiftpress_inventory_finishing_owner'
 OR to_regrole('swiftpress_transfer_owner') IS NULL
 OR to_regrole('swiftpress_inventory_finishing_owner') IS NULL
 OR to_regrole('swiftpress_super_admin_inventory_owner') IS NULL
 THEN RAISE EXCEPTION 'Four-correction authorization patch prerequisite mismatch' USING ERRCODE='55000'; END IF;
END $preflight$;

-- The request-time trigger reads source/destination balances, never writes stock.
-- Its original FOR UPDATE required authority outside this protected role.
-- All actual transfers remain atomic in decide_interbranch_stock, with locked rows.
GRANT SELECT (minimum_threshold) ON TABLE public.branch_inventory TO swiftpress_transfer_owner;
CREATE POLICY branch_inventory_request_candidate_read
 ON public.branch_inventory
 FOR SELECT TO swiftpress_transfer_owner
 USING (public.is_branch_admin_for(public.current_branch_id()));

GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION swiftpress_transfer_batches.enforce_minimum()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $check$
DECLARE v_source numeric; v_source_threshold numeric; v_dest_threshold numeric;
  v_conversion numeric; v_min numeric; v_max numeric; v_item record;
BEGIN
  SELECT base_unit,reporting_unit,units_per_reporting_unit,is_active INTO v_item
    FROM public.inventory_items WHERE id=NEW.inventory_item_id;
  IF NOT FOUND OR NOT v_item.is_active
    OR (NEW.selected_unit IS DISTINCT FROM v_item.base_unit AND
        NEW.selected_unit IS DISTINCT FROM v_item.reporting_unit)
  THEN RAISE EXCEPTION 'Active request item or unit unavailable' USING ERRCODE='P0002'; END IF;
  v_conversion:=CASE WHEN NEW.selected_unit=v_item.base_unit THEN 1 ELSE v_item.units_per_reporting_unit END;
  IF v_conversion IS NULL OR v_conversion<=0 THEN RAISE EXCEPTION 'Invalid request conversion' USING ERRCODE='22023'; END IF;
  SELECT quantity_on_hand,minimum_threshold INTO v_source,v_source_threshold
    FROM public.branch_inventory
    WHERE branch_id=NEW.source_branch_id AND inventory_item_id=NEW.inventory_item_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Source branch inventory unavailable' USING ERRCODE='P0002'; END IF;
  SELECT minimum_threshold INTO v_dest_threshold FROM public.branch_inventory
    WHERE branch_id=NEW.destination_branch_id AND inventory_item_id=NEW.inventory_item_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Requesting branch inventory unavailable' USING ERRCODE='P0002'; END IF;
  v_min:=greatest(1,ceil(v_dest_threshold/v_conversion));
  v_max:=greatest(0,floor((v_source-v_source_threshold-v_conversion)/v_conversion));
  IF v_source<=v_source_threshold THEN
    RAISE EXCEPTION 'Source item is already low or out of stock' USING ERRCODE='22023'; END IF;
  IF NEW.selected_quantity<v_min OR NEW.requested_base<v_min*v_conversion THEN
    RAISE EXCEPTION 'Requested quantity is below requesting branch minimum' USING ERRCODE='22023'; END IF;
  IF v_max<v_min OR NEW.selected_quantity>v_max OR NEW.requested_base>v_max*v_conversion THEN
    RAISE EXCEPTION 'Requested quantity exceeds safely transferable stock' USING ERRCODE='22023'; END IF;
  RETURN NEW;
END $check$;
RESET ROLE;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

-- The prior GRANT was issued by postgres, not the physical function's owner,
-- and PostgreSQL warned that no privileges were granted. Issue owner-authorized
-- EXECUTE only to the existing internal package reconciliation function owner.
GRANT swiftpress_inventory_finishing_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
GRANT EXECUTE ON FUNCTION public.adjust_physical_inventory_unit(
 uuid,uuid,public.inventory_unit,numeric,uuid,text,text)
 TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF NOT has_column_privilege('swiftpress_transfer_owner','public.branch_inventory','minimum_threshold','SELECT')
 OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public'
   AND tablename='branch_inventory' AND policyname='branch_inventory_request_candidate_read')
 OR NOT has_function_privilege('swiftpress_super_admin_inventory_owner',
   'public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text)','EXECUTE')
 OR has_function_privilege('anon',
   'public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('swiftpress_transfer_batches.enforce_minimum()')) IS DISTINCT FROM 'swiftpress_transfer_owner'
 THEN RAISE EXCEPTION 'Four-correction authorization patch postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
