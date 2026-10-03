BEGIN;

DO $guard$
BEGIN
 IF (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE')<>40 THEN
  RAISE EXCEPTION 'SwiftPress requires exactly 40 public application tables';
 END IF;
END $guard$;

-- No supplier sizes or calibration coefficients are invented.
UPDATE public.inventory_items SET base_unit='sheet',reporting_unit='ream',units_per_reporting_unit=100 WHERE code='lamination_unit';
UPDATE public.inventory_items SET reporting_unit='piece',units_per_reporting_unit=1 WHERE code IN
 ('folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short');
UPDATE public.inventory_items SET reporting_unit='pack',units_per_reporting_unit=100 WHERE code='tarpaulin_eyelets';

UPDATE public.inventory_items SET display_name='Banner Hem Tape (Legacy linear feet)' WHERE code='tarpaulin_hem_tape';
INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional)
VALUES ('tarpaulin_hem_tape_meter','Banner Hem Tape','tarpaulin','meter',NULL,1,0,true,false),
 ('tarpaulin_black_ink','Tarpaulin Black Ink','tarpaulin','milliliter',NULL,1,0,false,true),
 ('tarpaulin_cyan_ink','Tarpaulin Cyan Ink','tarpaulin','milliliter',NULL,1,0,false,true),
 ('tarpaulin_magenta_ink','Tarpaulin Magenta Ink','tarpaulin','milliliter',NULL,1,0,false,true),
 ('tarpaulin_yellow_ink','Tarpaulin Yellow Ink','tarpaulin','milliliter',NULL,1,0,false,true);

-- Normalize only the explicit document-paper identities. Photo A4-equivalent
-- paper is deliberately excluded, despite sharing the sheet enum value.
-- A baseline is append-only evidence for Human-classified fabricated seed stock;
-- established ledger mismatches and chain breaks still fail the transaction.
CREATE ROLE swiftpress_physical_stock_correction_owner NOLOGIN NOSUPERUSER NOBYPASSRLS NOINHERIT;
GRANT USAGE ON SCHEMA public TO swiftpress_physical_stock_correction_owner;
GRANT SELECT(id,code) ON public.inventory_items TO swiftpress_physical_stock_correction_owner;
GRANT SELECT(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold),UPDATE(quantity_on_hand,minimum_threshold) ON public.branch_inventory TO swiftpress_physical_stock_correction_owner;
GRANT SELECT(id,branch_id,inventory_item_id,quantity_before,quantity_after,created_at),INSERT(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at) ON public.inventory_transactions TO swiftpress_physical_stock_correction_owner;
GRANT USAGE ON SEQUENCE public.inventory_transactions_id_seq TO swiftpress_physical_stock_correction_owner;
CREATE POLICY branch_inventory_document_correction_select ON public.branch_inventory FOR SELECT TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper')));
CREATE POLICY branch_inventory_document_correction_update ON public.branch_inventory FOR UPDATE TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper'))) WITH CHECK (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper')));
CREATE POLICY inventory_transactions_document_correction_select ON public.inventory_transactions FOR SELECT TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper')));
CREATE POLICY inventory_transactions_document_correction_insert ON public.inventory_transactions FOR INSERT TO swiftpress_physical_stock_correction_owner WITH CHECK (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper')));
GRANT swiftpress_physical_stock_correction_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_physical_stock_correction_owner;
SET ROLE swiftpress_physical_stock_correction_owner;
CREATE FUNCTION public.swiftpress_normalize_document_paper_stock() RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $normalization$
DECLARE r record; first_row record; last_balance numeric; target numeric; stamp timestamptz; last_stamp timestamptz; movement_stamp timestamptz;
BEGIN

 FOR r IN SELECT b.branch_id,b.inventory_item_id,b.quantity_on_hand,b.minimum_threshold,i.code FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
 WHERE i.code IN ('short_bond_paper','long_bond_paper','a4_bond_paper',
 'a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper',
 'a4_c2s_matte_150_paper','a5_c2s_matte_150_paper')
 ORDER BY b.branch_id,b.inventory_item_id FOR UPDATE OF b LOOP
  IF r.quantity_on_hand<>floor(r.quantity_on_hand) THEN
   SELECT quantity_before,created_at INTO first_row FROM public.inventory_transactions
    WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id ORDER BY created_at,id LIMIT 1;
   IF FOUND THEN
    SELECT quantity_after,created_at INTO last_balance,last_stamp FROM public.inventory_transactions
     WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id ORDER BY created_at DESC,id DESC LIMIT 1;
    IF last_balance<>r.quantity_on_hand OR EXISTS(SELECT 1 FROM (
     SELECT quantity_before,lag(quantity_after) OVER(ORDER BY created_at,id) prior
     FROM public.inventory_transactions WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id
    ) x WHERE prior IS NOT NULL AND prior<>quantity_before) THEN RAISE EXCEPTION 'Physical inventory ledger mismatch for %',r.code; END IF;
    target:=first_row.quantity_before; stamp:=first_row.created_at-interval '1 microsecond';
    movement_stamp:=greatest(clock_timestamp(),last_stamp+interval '1 microsecond');
   ELSE target:=r.quantity_on_hand; stamp:=clock_timestamp();
    movement_stamp:=stamp+interval '1 microsecond';
   END IF;
   IF target>0 THEN
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at)
    VALUES(r.branch_id,r.inventory_item_id,'system_adjustment',0,target,target,NULL,
     'physical-units-baseline:'||r.branch_id||':'||r.inventory_item_id,
     'Human-approved physical units correction: establish existing stock baseline',
     jsonb_build_object('source','physical_units_correction','operation','existing_stock_baseline','item_code',r.code,'recorded_existing_balance',target),stamp);
   END IF;
  END IF;
   target:=floor(r.quantity_on_hand);
   IF target<>r.quantity_on_hand THEN
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at)
    VALUES(r.branch_id,r.inventory_item_id,'system_adjustment',r.quantity_on_hand,target-r.quantity_on_hand,target,NULL,
     'document-paper-floor:'||r.branch_id||':'||r.inventory_item_id,
     'Human-approved document-paper whole-sheet normalization',
     jsonb_build_object('source','physical_units_correction','operation','document_paper_floor','before',r.quantity_on_hand,'after',target,'discarded_residue',r.quantity_on_hand-target),movement_stamp);
    UPDATE public.branch_inventory SET quantity_on_hand=target WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id;
   END IF;
   UPDATE public.branch_inventory SET minimum_threshold=ceil(minimum_threshold) WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id;
 END LOOP;
END $normalization$;
REVOKE ALL ON FUNCTION public.swiftpress_normalize_document_paper_stock() FROM PUBLIC,anon,authenticated,service_role;
SELECT public.swiftpress_normalize_document_paper_stock();
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_physical_stock_correction_owner;
REVOKE swiftpress_physical_stock_correction_owner FROM postgres;
CREATE POLICY branch_inventory_hem_transfer_select ON public.branch_inventory FOR SELECT TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter')));
CREATE POLICY branch_inventory_hem_transfer_update ON public.branch_inventory FOR UPDATE TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter'))) WITH CHECK (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter')));
CREATE POLICY inventory_transactions_hem_transfer_select ON public.inventory_transactions FOR SELECT TO swiftpress_physical_stock_correction_owner USING (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter')));
CREATE POLICY inventory_transactions_hem_transfer_insert ON public.inventory_transactions FOR INSERT TO swiftpress_physical_stock_correction_owner WITH CHECK (inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter')));
GRANT swiftpress_physical_stock_correction_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_physical_stock_correction_owner;
SET ROLE swiftpress_physical_stock_correction_owner;
CREATE FUNCTION public.swiftpress_transfer_hem_stock() RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $normalization$
DECLARE r record; first_row record; last_balance numeric; target numeric; new_id uuid; stamp timestamptz; last_stamp timestamptz; movement_stamp timestamptz;
BEGIN
 SELECT id INTO new_id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter';
 FOR r IN SELECT b.branch_id,b.inventory_item_id,b.quantity_on_hand,b.minimum_threshold,i.code FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
 WHERE i.code='tarpaulin_hem_tape'
 ORDER BY b.branch_id,b.inventory_item_id FOR UPDATE OF b LOOP
  IF r.quantity_on_hand=0 THEN
   UPDATE public.branch_inventory SET minimum_threshold=ceil(r.minimum_threshold*0.3048) WHERE branch_id=r.branch_id AND inventory_item_id=new_id;
   CONTINUE;
  END IF;
  IF r.code='tarpaulin_hem_tape' OR r.quantity_on_hand<>floor(r.quantity_on_hand) THEN
   SELECT quantity_before,created_at INTO first_row FROM public.inventory_transactions
    WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id ORDER BY created_at,id LIMIT 1;
   IF FOUND THEN
    SELECT quantity_after,created_at INTO last_balance,last_stamp FROM public.inventory_transactions
     WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id ORDER BY created_at DESC,id DESC LIMIT 1;
    IF last_balance<>r.quantity_on_hand OR EXISTS(SELECT 1 FROM (
     SELECT quantity_before,lag(quantity_after) OVER(ORDER BY created_at,id) prior
     FROM public.inventory_transactions WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id
    ) x WHERE prior IS NOT NULL AND prior<>quantity_before) THEN RAISE EXCEPTION 'Physical inventory ledger mismatch for %',r.code; END IF;
    target:=first_row.quantity_before; stamp:=first_row.created_at-interval '1 microsecond';
    movement_stamp:=greatest(clock_timestamp(),last_stamp+interval '1 microsecond');
   ELSE target:=r.quantity_on_hand; stamp:=clock_timestamp();
    movement_stamp:=stamp+interval '1 microsecond';
   END IF;
   IF target>0 THEN
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at)
    VALUES(r.branch_id,r.inventory_item_id,'system_adjustment',0,target,target,NULL,
     'physical-units-baseline:'||r.branch_id||':'||r.inventory_item_id,
     'Human-approved physical units correction: establish existing stock baseline',
     jsonb_build_object('source','physical_units_correction','operation','existing_stock_baseline','item_code',r.code,'recorded_existing_balance',target),stamp);
   END IF;
  END IF;
  IF r.code='tarpaulin_hem_tape' THEN
   IF EXISTS(SELECT 1 FROM public.branch_inventory WHERE branch_id=r.branch_id AND inventory_item_id=new_id AND quantity_on_hand<>0) OR EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id=r.branch_id AND inventory_item_id=new_id) THEN RAISE EXCEPTION 'Hem transfer requires untouched meter stock'; END IF;
   target:=r.quantity_on_hand*0.3048;
   IF target<>round(target,4) THEN RAISE EXCEPTION 'Hem transfer exceeds exact ledger precision'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=target,minimum_threshold=ceil(r.minimum_threshold*0.3048)
    WHERE branch_id=r.branch_id AND inventory_item_id=new_id;
   IF target>0 THEN
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at)
    VALUES(r.branch_id,r.inventory_item_id,'system_adjustment',r.quantity_on_hand,-r.quantity_on_hand,0,NULL,
     'hem-transfer-out:'||r.branch_id,'Physical Hem Tape transfer to meter inventory',
     jsonb_build_object('source','physical_units_correction','operation','hem_transfer_out','destination_item_id',new_id,'feet',r.quantity_on_hand,'meters',target,'meters_per_foot',0.3048),movement_stamp),
     (r.branch_id,new_id,'system_adjustment',0,target,target,NULL,
     'hem-transfer-in:'||r.branch_id,'Physical Hem Tape transfer from legacy feet inventory',
     jsonb_build_object('source','physical_units_correction','operation','hem_transfer_in','source_item_id',r.inventory_item_id,'feet',r.quantity_on_hand,'meters',target,'meters_per_foot',0.3048),movement_stamp);
   END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=0 WHERE branch_id=r.branch_id AND inventory_item_id=r.inventory_item_id;
  END IF;
 END LOOP;
END $normalization$;
REVOKE ALL ON FUNCTION public.swiftpress_transfer_hem_stock() FROM PUBLIC,anon,authenticated,service_role;
SELECT public.swiftpress_transfer_hem_stock();
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_physical_stock_correction_owner;
REVOKE swiftpress_physical_stock_correction_owner FROM postgres;

UPDATE public.inventory_items SET default_minimum_threshold=(SELECT ceil(default_minimum_threshold*0.3048) FROM public.inventory_items WHERE code='tarpaulin_hem_tape')
 WHERE code='tarpaulin_hem_tape_meter';
UPDATE public.inventory_usage_rules SET is_active=false WHERE inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape');
UPDATE public.inventory_items SET is_active=false WHERE code='tarpaulin_hem_tape';
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,tarpaulin_addon_code,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional)
SELECT 'tarpaulin_printing',id,'hemming_all_sides','per_linear_foot',0.3048,
 '{"model":"physical_hem_meter","meters_per_foot":0.3048}',true,false FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter';
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional)
SELECT 'tarpaulin_printing',id,'per_square_foot',1,'{"model":"unconfigured_tarpaulin_channel"}',false,true FROM public.inventory_items WHERE code IN
 ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink');
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional)
SELECT s.code,i.id,CASE WHEN s.code='book_binding' THEN 'per_printed_page' ELSE 'per_printed_piece' END::public.inventory_consumption_basis,
 1,'{"model":"unconfigured_standard_service_ink"}',false,true FROM public.inventory_items i
 CROSS JOIN (VALUES('book_binding'),('photo_print')) s(code) WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink');

-- Existing isolated owner; only the approved inventory metadata/configuration
-- columns are added. Browser table grants and existing policies are unchanged.
GRANT SELECT(id,branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at), INSERT(order_id,release_record_id,created_at) ON public.inventory_transactions TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,name) ON public.branches TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,is_active,is_provisional,default_minimum_threshold),
 UPDATE(reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active) ON public.inventory_items TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,service_code,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional),
 UPDATE(formula_parameters,is_active) ON public.inventory_usage_rules TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,code,category,configuration,is_active,is_orderable) ON public.photo_print_options TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,branch_id,service_code,quantity,total_pages,pricing_snapshot,status) ON public.orders TO swiftpress_inventory_finishing_owner;
GRANT SELECT(id,order_id,branch_id,performed_by,action_type) ON public.release_records TO swiftpress_inventory_finishing_owner;
CREATE POLICY orders_physical_units_owner_select ON public.orders FOR SELECT TO swiftpress_inventory_finishing_owner
 USING(public.is_branch_admin_for(branch_id));
CREATE POLICY releases_physical_units_owner_select ON public.release_records FOR SELECT TO swiftpress_inventory_finishing_owner
 USING(public.is_branch_admin_for(branch_id));
CREATE POLICY branch_inventory_physical_units_owner_select ON public.branch_inventory FOR SELECT TO swiftpress_inventory_finishing_owner
 USING(public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY branch_inventory_physical_units_owner_update ON public.branch_inventory FOR UPDATE TO swiftpress_inventory_finishing_owner
 USING(public.is_super_admin() OR public.is_branch_admin_for(branch_id)) WITH CHECK(public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY transactions_physical_units_owner_select ON public.inventory_transactions FOR SELECT TO swiftpress_inventory_finishing_owner
 USING(public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY transactions_physical_units_owner_insert ON public.inventory_transactions FOR INSERT TO swiftpress_inventory_finishing_owner
 WITH CHECK((public.is_super_admin() AND transaction_type='system_adjustment' AND performed_by IS NULL)
 OR ((public.is_super_admin() OR public.is_branch_admin_for(branch_id)) AND transaction_type IN ('manual_restock','manual_adjustment') AND performed_by=public.current_profile_id())
 OR (public.is_branch_admin_for(branch_id) AND transaction_type='automatic_deduction' AND performed_by=public.current_profile_id()));
CREATE POLICY rules_physical_units_owner_update ON public.inventory_usage_rules FOR UPDATE TO swiftpress_inventory_finishing_owner
 USING(public.is_super_admin() AND inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN
 ('black_ink','cyan_ink','magenta_ink','yellow_ink','black_toner_yield','colored_toner_yield','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink','tarpaulin_ink_allowance')))
 WITH CHECK(public.is_super_admin() AND inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN
 ('black_ink','cyan_ink','magenta_ink','yellow_ink','black_toner_yield','colored_toner_yield','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink','tarpaulin_ink_allowance')));
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_branch_admin_for(uuid),public.current_profile_id(),public.current_branch_id(),public.current_user_role() TO swiftpress_inventory_finishing_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET ROLE swiftpress_inventory_finishing_owner;

CREATE FUNCTION public.get_super_admin_physical_inventory_configuration() RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('version',1,
 'items',(SELECT jsonb_agg(jsonb_build_object('id',id,'code',code,'display_name',display_name,'category',category,'base_unit',base_unit,
 'reporting_unit',reporting_unit,'units_per_reporting_unit',units_per_reporting_unit,'is_active',is_active) ORDER BY display_name) FROM public.inventory_items),
 'branches',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',id,'name',name) ORDER BY name,id) FROM public.branches),'[]'::jsonb),
 'rules',(SELECT jsonb_agg(jsonb_build_object('item_code',i.code,'service_code',r.service_code,'active',r.is_active,'parameters',r.formula_parameters))
 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN
 ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')),
 'photo_sizes',(SELECT jsonb_agg(size_code ORDER BY size_code) FROM (
 SELECT DISTINCT c->>'size_code' size_code FROM public.photo_print_options o CROSS JOIN LATERAL jsonb_array_elements(o.configuration->'components') c
 WHERE o.is_active AND o.is_orderable AND o.category='package'
 UNION SELECT code FROM public.photo_print_options WHERE is_active AND is_orderable AND category='loose_print') sizes));
END $f$;

CREATE FUNCTION public.swiftpress_required_photo_ink_sizes() RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT array_agg(size_code ORDER BY size_code) FROM (
 SELECT DISTINCT c->>'size_code' size_code FROM public.photo_print_options o
 CROSS JOIN LATERAL jsonb_array_elements(o.configuration->'components') c
 WHERE o.is_active AND o.is_orderable AND o.category='package'
 UNION SELECT code FROM public.photo_print_options WHERE is_active AND is_orderable AND category='loose_print') sizes
$f$;

CREATE FUNCTION public.restock_physical_inventory_unit(p_branch_id uuid,p_item_id uuid,p_unit public.inventory_unit,p_quantity numeric,p_request_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; before_quantity numeric; delta numeric; old record; reason_text text;
BEGIN
 IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(p_branch_id) THEN RAISE EXCEPTION 'Authorized branch inventory operator required' USING ERRCODE='42501'; END IF;
 IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0 OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999
 OR p_request_id IS NULL THEN RAISE EXCEPTION 'Positive whole selected-unit quantity required' USING ERRCODE='22023'; END IF;
 reason_text:=nullif(btrim(p_reason),'');
 IF char_length(reason_text)>200 THEN RAISE EXCEPTION 'Invalid restock reason' USING ERRCODE='22023'; END IF;
 SELECT id,base_unit,reporting_unit,units_per_reporting_unit,is_active INTO i FROM public.inventory_items WHERE id=p_item_id FOR SHARE;
 IF NOT FOUND OR NOT i.is_active THEN RAISE EXCEPTION 'Active inventory unavailable' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id=p_branch_id AND inventory_item_id=p_item_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Branch balance unavailable' USING ERRCODE='P0002'; END IF;
 SELECT branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,reason,metadata INTO old
 FROM public.inventory_transactions WHERE idempotency_key=p_request_id::text;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch_id OR old.inventory_item_id IS DISTINCT FROM p_item_id OR old.transaction_type<>'manual_restock'
  OR old.performed_by IS DISTINCT FROM public.current_profile_id() OR old.reason IS DISTINCT FROM reason_text
  OR old.metadata->>'selected_unit' IS DISTINCT FROM p_unit::text OR (old.metadata->>'selected_quantity')::numeric IS DISTINCT FROM p_quantity THEN
  RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_item_id,'quantity_on_hand',old.quantity_after,'quantity_added',old.quantity_delta,'already_applied',true);
 END IF;
 IF p_unit=i.base_unit THEN delta:=p_quantity;
 ELSIF p_unit=i.reporting_unit THEN delta:=p_quantity*i.units_per_reporting_unit;
 ELSE RAISE EXCEPTION 'Invalid configured restock unit' USING ERRCODE='22023'; END IF;
 IF delta<=0 OR delta<>round(delta,4) OR delta>9999999999.9999 OR before_quantity+delta>9999999999.9999
 OR (i.base_unit NOT IN ('meter','milliliter') AND delta<>trunc(delta)) THEN
 RAISE EXCEPTION 'Exact physical conversion unavailable; no rounding applied' USING ERRCODE='22023'; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=before_quantity+delta WHERE branch_id=p_branch_id AND inventory_item_id=p_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(p_branch_id,p_item_id,'manual_restock',before_quantity,delta,before_quantity+delta,public.current_profile_id(),p_request_id::text,reason_text,
 jsonb_build_object('source','physical_inventory_restock','selected_unit',p_unit,'selected_quantity',p_quantity,'trusted_conversion',CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END));
 RETURN jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_item_id,'quantity_on_hand',before_quantity+delta,'quantity_added',delta,'already_applied',false);
END $f$;

CREATE FUNCTION public.adjust_physical_inventory_unit(p_branch_id uuid,p_item_id uuid,p_unit public.inventory_unit,p_quantity numeric,p_request_id uuid,p_reason text,p_direction text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; before_quantity numeric; delta numeric; old record; reason_text text;
BEGIN
 IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(p_branch_id) THEN RAISE EXCEPTION 'Authorized branch inventory operator required' USING ERRCODE='42501'; END IF;
 IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0 OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999
 OR p_request_id IS NULL THEN RAISE EXCEPTION 'Positive whole selected-unit quantity required' USING ERRCODE='22023'; END IF;
 reason_text:=nullif(btrim(p_reason),'');
 IF reason_text IS NULL OR p_direction IS NULL OR p_direction NOT IN ('increase','decrease') OR char_length(reason_text)>200 THEN RAISE EXCEPTION 'Invalid restock reason' USING ERRCODE='22023'; END IF;
 SELECT id,base_unit,reporting_unit,units_per_reporting_unit,is_active INTO i FROM public.inventory_items WHERE id=p_item_id FOR SHARE;
 IF NOT FOUND OR NOT i.is_active THEN RAISE EXCEPTION 'Active inventory unavailable' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id=p_branch_id AND inventory_item_id=p_item_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Branch balance unavailable' USING ERRCODE='P0002'; END IF;
 SELECT branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,reason,metadata INTO old
 FROM public.inventory_transactions WHERE idempotency_key=p_request_id::text;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch_id OR old.inventory_item_id IS DISTINCT FROM p_item_id OR old.transaction_type<>'manual_adjustment'
  OR old.performed_by IS DISTINCT FROM public.current_profile_id() OR old.reason IS DISTINCT FROM reason_text
  OR old.metadata->>'direction' IS DISTINCT FROM p_direction OR old.metadata->>'selected_unit' IS DISTINCT FROM p_unit::text OR (old.metadata->>'selected_quantity')::numeric IS DISTINCT FROM p_quantity THEN
  RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_item_id,'quantity_on_hand',old.quantity_after,'already_applied',true);
 END IF;
 IF p_unit=i.base_unit THEN delta:=p_quantity;
 ELSIF p_unit=i.reporting_unit THEN delta:=p_quantity*i.units_per_reporting_unit;
 ELSE RAISE EXCEPTION 'Invalid configured restock unit' USING ERRCODE='22023'; END IF;
 IF delta<=0 OR delta<>round(delta,4) OR delta>9999999999.9999 OR before_quantity+(CASE WHEN p_direction='decrease' THEN -delta ELSE delta END)>9999999999.9999 OR before_quantity+(CASE WHEN p_direction='decrease' THEN -delta ELSE delta END)<0
 OR (i.base_unit NOT IN ('meter','milliliter') AND delta<>trunc(delta)) THEN
 RAISE EXCEPTION 'Exact physical conversion unavailable; no rounding applied' USING ERRCODE='22023'; END IF;
 IF p_direction='decrease' THEN delta:=-delta; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=before_quantity+delta WHERE branch_id=p_branch_id AND inventory_item_id=p_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(p_branch_id,p_item_id,'manual_adjustment',before_quantity,delta,before_quantity+delta,public.current_profile_id(),p_request_id::text,reason_text,
 jsonb_build_object('source','physical_inventory_adjustment','direction',p_direction,'selected_unit',p_unit,'selected_quantity',p_quantity,'trusted_conversion',CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END));
 RETURN jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_item_id,'quantity_on_hand',before_quantity+delta,'already_applied',false);
END $f$;

CREATE FUNCTION public.swiftpress_validate_service_ink_calibration(p_configuration jsonb) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE coefficient numeric; size_code text; channel text;
BEGIN
 coefficient:=(p_configuration->>'book_binding_medium_ml_per_page')::numeric;
 IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0
 OR coefficient>9999999999 OR coefficient<>round(coefficient,4) THEN
 RAISE EXCEPTION 'Explicit Book Binding medium mL/page calibration required' USING ERRCODE='22023'; END IF;
 FOREACH size_code IN ARRAY public.swiftpress_required_photo_ink_sizes() LOOP
  FOREACH channel IN ARRAY ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'] LOOP
   coefficient:=(p_configuration->'photo_ml_per_piece'->size_code->>channel)::numeric;
   IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0
   OR coefficient>9999999999 OR coefficient<>round(coefficient,4) THEN
   RAISE EXCEPTION 'Explicit Photo per-size/channel calibration required for % / %',size_code,channel USING ERRCODE='22023'; END IF;
  END LOOP;
 END LOOP;
END $f$;

-- Both pools serialize with new-branch initialization and release inspection.
-- All values are validated before any stock or lifecycle mutation.
CREATE FUNCTION public.configure_super_admin_printer_ink_cutover(p_pool text,p_configuration jsonb,p_branch_openings jsonb,p_request_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE codes text[]; retired text[]; ink record; opening_row jsonb; capacity numeric; threshold numeric;
 coefficient numeric; opening numeric; current_balance numeric; container text; parameters jsonb; digest text;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 IF p_pool='standard' THEN codes:=ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']; retired:=ARRAY['black_toner_yield','colored_toner_yield'];
 ELSIF p_pool='tarpaulin' THEN codes:=ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink']; retired:=ARRAY['tarpaulin_ink_allowance'];
 ELSE RAISE EXCEPTION 'Invalid printer pool' USING ERRCODE='22023'; END IF;
 IF p_request_id IS NULL OR jsonb_typeof(p_configuration) IS DISTINCT FROM 'object' OR jsonb_typeof(p_branch_openings) IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'Explicit physical ink configuration required' USING ERRCODE='22023'; END IF;
 digest:=md5(p_configuration::text||p_branch_openings::text);
 IF EXISTS(SELECT 1 FROM public.inventory_items WHERE code=ANY(codes) AND is_active) THEN
  IF (SELECT count(*) FROM public.inventory_items WHERE code=ANY(codes) AND is_active)=4
  AND NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id
   WHERE i.code=ANY(codes) AND (NOT r.is_active OR r.formula_parameters->>'cutover_request_id' IS DISTINCT FROM p_request_id::text
   OR r.formula_parameters->>'configuration_digest' IS DISTINCT FROM digest)) THEN
   RETURN jsonb_build_object('activated',true,'already_applied',true,'request_id',p_request_id);
  END IF;
  RAISE EXCEPTION 'Physical ink has already been activated' USING ERRCODE='55000';
 END IF;
 IF (SELECT count(*) FROM public.inventory_items WHERE code=ANY(codes))<>4 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
 IF jsonb_array_length(p_branch_openings)<>(SELECT count(*) FROM public.branches)
 OR (SELECT count(DISTINCT (x->>'branch_id')::uuid) FROM jsonb_array_elements(p_branch_openings) x)<>jsonb_array_length(p_branch_openings)
 OR EXISTS(SELECT 1 FROM public.branches b WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_branch_openings) x WHERE (x->>'branch_id')::uuid=b.id))
 THEN RAISE EXCEPTION 'Explicit openings for every branch required' USING ERRCODE='22023'; END IF;
 IF p_pool='standard' THEN PERFORM public.swiftpress_validate_service_ink_calibration(p_configuration); END IF;
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id FOR UPDATE LOOP
  container:=p_configuration->ink.code->>'container_type'; capacity:=(p_configuration->ink.code->>'capacity_ml')::numeric;
  threshold:=(p_configuration->ink.code->>'minimum_threshold_ml')::numeric;
  coefficient:=CASE WHEN p_pool='tarpaulin' THEN (p_configuration->ink.code->>'ml_per_square_foot')::numeric
   ELSE (p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric END;
  IF container IS NULL OR container NOT IN ('bottle','pack','cartridge') OR capacity IS NULL OR threshold IS NULL OR coefficient IS NULL
  OR capacity::text IN ('NaN','Infinity','-Infinity') OR threshold::text IN ('NaN','Infinity','-Infinity') OR coefficient::text IN ('NaN','Infinity','-Infinity')
  OR capacity<=0 OR capacity<>trunc(capacity) OR capacity>9999999999 OR threshold<0 OR threshold<>trunc(threshold) OR threshold>9999999999
  OR coefficient<=0 OR coefficient>9999999999 OR coefficient<>round(coefficient,4) THEN
  RAISE EXCEPTION 'Invalid physical ink capacity, whole-mL threshold or calibration' USING ERRCODE='22023'; END IF;
  FOR opening_row IN SELECT value FROM jsonb_array_elements(p_branch_openings) LOOP
   opening:=(opening_row->>ink.code)::numeric;
   IF opening IS NULL OR opening::text IN ('NaN','Infinity','-Infinity') OR opening<0 OR opening<>trunc(opening) OR opening>9999999999 THEN
   RAISE EXCEPTION 'Explicit whole-mL physical opening required' USING ERRCODE='22023'; END IF;
   SELECT quantity_on_hand INTO current_balance FROM public.branch_inventory WHERE branch_id=(opening_row->>'branch_id')::uuid AND inventory_item_id=ink.id FOR UPDATE;
   IF NOT FOUND OR current_balance<>0 OR EXISTS(SELECT 1 FROM public.inventory_transactions WHERE branch_id=(opening_row->>'branch_id')::uuid AND inventory_item_id=ink.id)
   THEN RAISE EXCEPTION 'Physical opening requires untouched zero stock' USING ERRCODE='55000'; END IF;
  END LOOP;
 END LOOP;
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id LOOP
  capacity:=(p_configuration->ink.code->>'capacity_ml')::numeric; threshold:=(p_configuration->ink.code->>'minimum_threshold_ml')::numeric;
  UPDATE public.inventory_items SET reporting_unit=(p_configuration->ink.code->>'container_type')::public.inventory_unit,
   units_per_reporting_unit=capacity,default_minimum_threshold=threshold,is_active=true WHERE id=ink.id;
  parameters:=jsonb_build_object('provisional',true,'cutover_request_id',p_request_id,'configuration_digest',digest);
  IF p_pool='tarpaulin' THEN
   UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||jsonb_build_object('model','tarpaulin_physical_provisional',
    'ml_per_square_foot',(p_configuration->ink.code->>'ml_per_square_foot')::numeric) WHERE inventory_item_id=ink.id;
  ELSE
   coefficient:=(p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric;
   UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||jsonb_build_object('model','physical_provisional','coverage_divisor_pct',5,
    'ml_per_coverage_equivalent',coefficient)||CASE WHEN ink.code='black_ink' THEN jsonb_build_object('estimation_policy','black_coverage_provisional')
    ELSE jsonb_build_object('color_policy','equal_cmy_per_channel') END WHERE inventory_item_id=ink.id AND service_code IN ('bw_print','colored_print');
   UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||jsonb_build_object('model','book_binding_medium_physical',
    'total_ml_per_page',(p_configuration->>'book_binding_medium_ml_per_page')::numeric,'allocation','black_half_cmy_sixth') WHERE inventory_item_id=ink.id AND service_code='book_binding';
   UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||jsonb_build_object('model','photo_size_physical','ml_per_piece',
    (SELECT jsonb_object_agg(key,value->ink.code) FROM jsonb_each(p_configuration->'photo_ml_per_piece'))) WHERE inventory_item_id=ink.id AND service_code='photo_print';
  END IF;
  FOR opening_row IN SELECT value FROM jsonb_array_elements(p_branch_openings) LOOP
   opening:=(opening_row->>ink.code)::numeric;
   UPDATE public.branch_inventory SET quantity_on_hand=opening,minimum_threshold=threshold WHERE branch_id=(opening_row->>'branch_id')::uuid AND inventory_item_id=ink.id;
   IF opening>0 THEN
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES((opening_row->>'branch_id')::uuid,ink.id,'system_adjustment',0,opening,opening,NULL,
     p_pool||'-ink-opening:'||p_request_id||':'||(opening_row->>'branch_id')||':'||ink.code,'Explicit physical ink cutover opening balance',
     jsonb_build_object('source',CASE WHEN p_pool='standard' THEN 'physical_ink_cutover' ELSE 'tarpaulin_ink_cutover' END,'operation','physical_opening_balance','ink_code',ink.code,'provisional',true));
   END IF;
  END LOOP;
 END LOOP;
 UPDATE public.inventory_usage_rules SET is_active=false WHERE inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code=ANY(retired));
 UPDATE public.inventory_items SET is_active=false WHERE code=ANY(retired);
 RETURN jsonb_build_object('activated',true,'already_applied',false,'request_id',p_request_id);
END $f$;

CREATE FUNCTION public.set_super_admin_inventory_package(p_item_id uuid,p_reporting_unit public.inventory_unit,p_capacity numeric,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 SELECT id,code,category,base_unit,reporting_unit,units_per_reporting_unit,is_active INTO i FROM public.inventory_items WHERE id=p_item_id FOR UPDATE;
 IF NOT FOUND OR NOT i.is_active THEN RAISE EXCEPTION 'Active configurable inventory unavailable' USING ERRCODE='22023'; END IF;
 IF jsonb_build_object('reporting_unit',i.reporting_unit,'capacity',i.units_per_reporting_unit) IS DISTINCT FROM p_expected THEN
 RAISE EXCEPTION 'Inventory conversion changed concurrently' USING ERRCODE='40001'; END IF;
 IF NOT ((i.code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper',
 'a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper','lamination_unit') AND p_reporting_unit='ream')
 OR (i.code='tarpaulin_eyelets' AND p_reporting_unit='pack') OR (i.code='tarpaulin_hem_tape_meter' AND p_reporting_unit='roll')
 OR (i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
 AND p_reporting_unit IN ('bottle','pack','cartridge'))) OR p_reporting_unit IS NULL THEN
 RAISE EXCEPTION 'Unapproved inventory/package relationship' USING ERRCODE='22023'; END IF;
 IF p_capacity IS NULL OR p_capacity::text IN ('NaN','Infinity','-Infinity') OR p_capacity<=0 OR p_capacity>9999999999
 OR p_capacity<>round(p_capacity,4) OR (i.base_unit='sheet' OR i.base_unit='piece' OR i.base_unit='milliliter') AND p_capacity<>trunc(p_capacity) THEN
 RAISE EXCEPTION 'Invalid exact package capacity' USING ERRCODE='22023'; END IF;
 UPDATE public.inventory_items SET reporting_unit=p_reporting_unit,units_per_reporting_unit=p_capacity WHERE id=i.id;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_physical_ink_model() RETURNS boolean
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
OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND (base_unit<>'milliliter' OR (reporting_unit IS NULL OR reporting_unit NOT IN ('bottle','pack','cartridge')) OR units_per_reporting_unit<>trunc(units_per_reporting_unit) OR NOT is_provisional)) THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='book_binding' AND (r.formula_parameters->>'total_ml_per_page' IS NULL OR r.formula_parameters->>'allocation' IS DISTINCT FROM 'black_half_cmy_sixth')) THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF (SELECT count(DISTINCT r.formula_parameters->>'total_ml_per_page') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='book_binding')<>1 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
SELECT count(*) INTO rule_count FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id
WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active;
IF rule_count<>13 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE r.is_active AND ((i.code='black_ink' AND r.service_code IN ('bw_print','colored_print')) OR (i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.service_code='colored_print')) AND r.finishing_code IS NULL AND r.consumption_basis='per_printed_page' AND r.formula_parameters->>'model'='physical_provisional' AND r.formula_parameters->>'coverage_divisor_pct'='5' AND r.formula_parameters->>'provisional'='true' AND ((i.code='black_ink' AND r.formula_parameters->>'estimation_policy'='black_coverage_provisional' AND NOT (r.formula_parameters ? 'color_policy')) OR (i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.formula_parameters->>'color_policy'='equal_cmy_per_channel')))<>5
OR (SELECT count(DISTINCT r.formula_parameters->>'ml_per_coverage_equivalent') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.is_active AND r.service_code IN ('bw_print','colored_print'))<>1 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;

FOR coefficient IN SELECT (r.formula_parameters->>'ml_per_coverage_equivalent')::numeric FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code IN ('bw_print','colored_print') LOOP
 IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0 THEN RAISE EXCEPTION 'Incomplete physical ink calibration' USING ERRCODE='55000'; END IF;
END LOOP;
IF (SELECT count(DISTINCT r.formula_parameters->>'ml_per_coverage_equivalent') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.is_active)<>1 THEN RAISE EXCEPTION 'Incompatible equal C/M/Y calibration' USING ERRCODE='55000'; END IF;
IF (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='book_binding' AND r.formula_parameters->>'model'='book_binding_medium_physical')<>4
 OR (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='photo_print' AND r.formula_parameters->>'model'='photo_size_physical')<>4
 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_validate_service_ink_calibration(jsonb_build_object('book_binding_medium_ml_per_page',
 (SELECT r.formula_parameters->'total_ml_per_page' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='book_binding' AND r.is_active),
 'photo_ml_per_piece',(SELECT jsonb_object_agg(size_code,(SELECT jsonb_object_agg(i.code,r.formula_parameters->'ml_per_piece'->size_code)
 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='photo_print')) FROM unnest(public.swiftpress_required_photo_ink_sizes()) size_code)));
RETURN true;
END $f$;

CREATE FUNCTION public.update_super_admin_printer_ink_calibration(p_pool text,p_configuration jsonb,p_expected jsonb) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE codes text[]; current_parameters jsonb; ink record; coefficient numeric;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 IF p_pool='standard' THEN codes:=ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'];
 ELSIF p_pool='tarpaulin' THEN codes:=ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink'];
 ELSE RAISE EXCEPTION 'Invalid printer pool' USING ERRCODE='22023'; END IF;
 IF (SELECT count(*) FROM public.inventory_items WHERE code=ANY(codes) AND is_active)<>4 THEN
 RAISE EXCEPTION 'Complete active printer pool required' USING ERRCODE='55000'; END IF;
 SELECT jsonb_agg(jsonb_build_object('item_code',i.code,'service_code',r.service_code,'active',r.is_active,'parameters',r.formula_parameters) ORDER BY i.code,r.service_code)
 INTO current_parameters FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code=ANY(codes);
 IF current_parameters IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Ink calibration changed concurrently' USING ERRCODE='40001'; END IF;
 IF p_pool='standard' THEN PERFORM public.swiftpress_validate_service_ink_calibration(p_configuration); END IF;
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id FOR UPDATE LOOP
  coefficient:=CASE WHEN p_pool='tarpaulin' THEN (p_configuration->ink.code->>'ml_per_square_foot')::numeric
   ELSE (p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric END;
  IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0 OR coefficient>9999999999 OR coefficient<>round(coefficient,4)
  THEN RAISE EXCEPTION 'Explicit positive ink calibration required' USING ERRCODE='22023'; END IF;
 END LOOP;
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id LOOP
  IF p_pool='tarpaulin' THEN
   UPDATE public.inventory_usage_rules SET formula_parameters=formula_parameters||jsonb_build_object('ml_per_square_foot',(p_configuration->ink.code->>'ml_per_square_foot')::numeric)
   WHERE inventory_item_id=ink.id AND is_active;
  ELSE
   coefficient:=(p_configuration->>CASE WHEN ink.code='black_ink' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END)::numeric;
   UPDATE public.inventory_usage_rules SET formula_parameters=formula_parameters||jsonb_build_object('ml_per_coverage_equivalent',coefficient)
    WHERE inventory_item_id=ink.id AND service_code IN ('bw_print','colored_print') AND is_active;
   UPDATE public.inventory_usage_rules SET formula_parameters=formula_parameters||jsonb_build_object('total_ml_per_page',(p_configuration->>'book_binding_medium_ml_per_page')::numeric)
    WHERE inventory_item_id=ink.id AND service_code='book_binding' AND is_active;
   UPDATE public.inventory_usage_rules SET formula_parameters=formula_parameters||jsonb_build_object('ml_per_piece',
    (SELECT jsonb_object_agg(key,value->ink.code) FROM jsonb_each(p_configuration->'photo_ml_per_piece')))
    WHERE inventory_item_id=ink.id AND service_code='photo_print' AND is_active;
  END IF;
 END LOOP;
 IF p_pool='standard' THEN PERFORM public.swiftpress_physical_ink_model(); ELSE PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
 RETURN jsonb_build_object('configured',true);
END $f$;

CREATE FUNCTION public.swiftpress_tarpaulin_physical_ink_model() RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE channel record; n integer;
BEGIN
 PERFORM pg_advisory_xact_lock_shared(hashtextextended('swiftpress:physical-ink-cutover',0));
 SELECT count(*) INTO n FROM public.inventory_items WHERE code IN
 ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active;
 IF n=0 THEN
  IF EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN
  ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND r.is_active) THEN
  RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
  RETURN false;
 END IF;
 IF n<>4 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code='tarpaulin_ink_allowance' AND is_active)
 OR EXISTS(SELECT 1 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='tarpaulin_ink_allowance' AND r.is_active)
 THEN RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
 n:=0;
 FOR channel IN SELECT i.base_unit,i.reporting_unit,i.units_per_reporting_unit,r.formula_parameters,r.is_active,r.service_code,r.consumption_basis
 FROM public.inventory_items i JOIN public.inventory_usage_rules r ON r.inventory_item_id=i.id WHERE i.code IN
 ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') LOOP
  n:=n+1;
  IF NOT channel.is_active OR channel.service_code<>'tarpaulin_printing' OR channel.consumption_basis<>'per_square_foot'
  OR channel.base_unit<>'milliliter' OR channel.reporting_unit IS NULL OR channel.reporting_unit NOT IN ('bottle','pack','cartridge')
  OR channel.units_per_reporting_unit<=0 OR channel.units_per_reporting_unit<>trunc(channel.units_per_reporting_unit)
  OR channel.formula_parameters->>'model' IS DISTINCT FROM 'tarpaulin_physical_provisional'
  OR channel.formula_parameters->>'ml_per_square_foot' IS NULL
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric<=0
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric::text IN ('NaN','Infinity','-Infinity') THEN
  RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
 END LOOP;
 IF n<>4 THEN RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
 RETURN true;
END $f$;

-- Internal requirements use immutable production facts. No new ink fields are
-- written into customer pricing/configuration snapshots.
CREATE FUNCTION public.swiftpress_service_ink_requirements(p_order_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o record; r record; component jsonb; total numeric; required numeric; result jsonb:='[]'; physical boolean; size_code text;
BEGIN
 SELECT id,branch_id,service_code,quantity,total_pages,pricing_snapshot INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR NOT public.is_branch_admin_for(o.branch_id) THEN RAISE EXCEPTION 'Assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 IF o.service_code IN ('book_binding','photo_print') THEN physical:=public.swiftpress_physical_ink_model();
 ELSIF o.service_code='tarpaulin_printing' THEN physical:=public.swiftpress_tarpaulin_physical_ink_model();
 ELSE RAISE EXCEPTION 'Unsupported ink service' USING ERRCODE='22023'; END IF;
 IF NOT physical THEN RETURN result; END IF;
 FOR r IN SELECT i.id,i.code,u.formula_parameters FROM public.inventory_items i JOIN public.inventory_usage_rules u ON u.inventory_item_id=i.id
 WHERE i.is_active AND u.is_active AND u.service_code=o.service_code AND i.code IN
 ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') ORDER BY i.id LOOP
  IF o.service_code='book_binding' THEN
   IF o.total_pages IS NULL OR o.total_pages<=0 OR o.quantity<=0
   OR (o.pricing_snapshot->>'total_pages_per_copy')::integer IS DISTINCT FROM o.total_pages THEN
   RAISE EXCEPTION 'Locked Book Binding production pages unavailable' USING ERRCODE='55000'; END IF;
   total:=o.total_pages*o.quantity*(r.formula_parameters->>'total_ml_per_page')::numeric;
   required:=CASE WHEN r.code='black_ink' THEN total*0.5 ELSE total/6 END;
  ELSIF o.service_code='photo_print' THEN
   total:=0;
   IF o.pricing_snapshot->'photo_configuration'->>'mode'='package' THEN
    IF jsonb_typeof(o.pricing_snapshot->'photo_configuration'->'components') IS DISTINCT FROM 'array'
     OR jsonb_array_length(o.pricing_snapshot->'photo_configuration'->'components')=0 THEN
    RAISE EXCEPTION 'Locked Photo components unavailable' USING ERRCODE='55000'; END IF;
    FOR component IN SELECT value FROM jsonb_array_elements(o.pricing_snapshot->'photo_configuration'->'components') LOOP
     size_code:=component->>'size_code';
     required:=(component->>'total_quantity')::numeric*(r.formula_parameters->'ml_per_piece'->>size_code)::numeric;
     IF required IS NULL OR required<=0 THEN RAISE EXCEPTION 'Photo size ink calibration unavailable' USING ERRCODE='55000'; END IF;
     total:=total+required;
    END LOOP;
   ELSIF o.pricing_snapshot->'photo_configuration'->>'mode'='loose_print' THEN
    size_code:=o.pricing_snapshot->'photo_configuration'->>'option_code';
    total:=(o.pricing_snapshot->'photo_configuration'->>'total_physical_pieces')::numeric*(r.formula_parameters->'ml_per_piece'->>size_code)::numeric;
   ELSE RAISE EXCEPTION 'Locked Photo output unavailable' USING ERRCODE='55000'; END IF;
   required:=total;
  ELSE
   total:=(o.pricing_snapshot->'tarpaulin_configuration'->>'requested_width_ft')::numeric
    *(o.pricing_snapshot->'tarpaulin_configuration'->>'requested_height_ft')::numeric*o.quantity;
   required:=total*(r.formula_parameters->>'ml_per_square_foot')::numeric;
  END IF;
  IF required IS NULL OR required<=0 OR required::text IN ('NaN','Infinity','-Infinity') OR required>9999999999.9999 THEN
  RAISE EXCEPTION 'Physical ink requirement unavailable' USING ERRCODE='55000'; END IF;
  -- The existing physical ink ledger contract quantizes automatic estimates to
  -- four decimals once per item/order; Human unit conversion never rounds.
  result:=result||jsonb_build_array(jsonb_build_object('inventory_item_id',r.id,'code',r.code,'required',round(required,4),
   'metadata',jsonb_build_object('model',r.formula_parameters->>'model','provisional',true,'unquantized_estimate_ml',required,'ledger_scale',4)));
 END LOOP;
 IF jsonb_array_length(result)<>4 THEN RAISE EXCEPTION 'Incomplete service ink configuration' USING ERRCODE='55000'; END IF;
 RETURN result;
END $f$;

CREATE FUNCTION public.swiftpress_deduct_service_ink(p_order_id uuid,p_release_id bigint) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o record; x jsonb; before_quantity numeric; required numeric;
BEGIN
 SELECT id,branch_id INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR NOT public.is_branch_admin_for(o.branch_id) OR NOT EXISTS(SELECT 1 FROM public.release_records
 WHERE id=p_release_id AND order_id=p_order_id AND branch_id=o.branch_id AND performed_by=public.current_profile_id() AND action_type='order_released')
 THEN RAISE EXCEPTION 'Protected release required' USING ERRCODE='42501'; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(public.swiftpress_service_ink_requirements(p_order_id)) LOOP
  required:=(x->>'required')::numeric;
  SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id=o.branch_id AND inventory_item_id=(x->>'inventory_item_id')::uuid FOR UPDATE;
  IF NOT FOUND OR before_quantity<required THEN RAISE EXCEPTION 'Insufficient inventory for %',x->>'code' USING ERRCODE='23514'; END IF;
  IF required=0 THEN CONTINUE; END IF;
  UPDATE public.branch_inventory SET quantity_on_hand=before_quantity-required WHERE branch_id=o.branch_id AND inventory_item_id=(x->>'inventory_item_id')::uuid;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
  VALUES(o.branch_id,(x->>'inventory_item_id')::uuid,p_order_id,p_release_id,'automatic_deduction',before_quantity,-required,before_quantity-required,
   public.current_profile_id(),'release:'||p_order_id||':inventory:'||(x->>'inventory_item_id'),'Physical service ink release',x->'metadata');
 END LOOP;
END $f$;

CREATE OR REPLACE FUNCTION public.configure_super_admin_physical_ink_cutover(p_configuration jsonb,p_branch_openings jsonb,p_request_id uuid) RETURNS jsonb
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 SELECT public.configure_super_admin_printer_ink_cutover('standard',p_configuration,p_branch_openings,p_request_id)
$f$;

REVOKE ALL ON FUNCTION public.update_super_admin_printer_ink_calibration(text,jsonb,jsonb),public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text),public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text),public.get_super_admin_physical_inventory_configuration(),public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb),
 public.swiftpress_required_photo_ink_sizes(),public.swiftpress_validate_service_ink_calibration(jsonb),
 public.configure_super_admin_printer_ink_cutover(text,jsonb,jsonb,uuid),public.swiftpress_tarpaulin_physical_ink_model(),
 public.swiftpress_service_ink_requirements(uuid),public.swiftpress_deduct_service_ink(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.update_super_admin_printer_ink_calibration(text,jsonb,jsonb),public.adjust_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text,text),public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text),public.get_super_admin_physical_inventory_configuration(),public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb),
 public.configure_super_admin_printer_ink_cutover(text,jsonb,jsonb,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swiftpress_service_ink_requirements(uuid),public.swiftpress_deduct_service_ink(uuid,bigint),public.swiftpress_tarpaulin_physical_ink_model()
 TO swiftpress_registered_order_owner,swiftpress_function_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.release_book_binding_order(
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
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.release_photo_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_inventory_usage jsonb; v_inventory_item_id uuid; v_inventory_item_code text;
  v_coefficient numeric(14,4); v_quantity integer;
BEGIN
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
END;$function$;
CREATE OR REPLACE FUNCTION public.swiftpress_tarpaulin_inventory(p_order_id uuid,p_release_id bigint DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; item record; before_quantity numeric; after_quantity numeric; result jsonb:='[]'; physical boolean;
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND service_code='tarpaulin_printing';
 IF NOT FOUND OR jsonb_typeof(o.pricing_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
  OR jsonb_array_length(o.pricing_snapshot->'inventory_usage')=0 THEN RAISE EXCEPTION 'Locked Tarpaulin inventory unavailable' USING ERRCODE='55000'; END IF;
 physical:=public.swiftpress_tarpaulin_physical_ink_model();
 FOR item IN SELECT id,min(code) code,sum(required) required FROM (
 SELECT CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape' THEN (SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter') ELSE (x->>'inventory_item_id')::uuid END id,
 CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape' THEN 'tarpaulin_hem_tape_meter' ELSE x->>'inventory_item_code' END code,
 (x->>'required_units')::numeric*CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape' THEN 0.3048 ELSE 1 END required
 FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x
 WHERE NOT physical OR x->>'inventory_item_code'<>'tarpaulin_ink_allowance'
 UNION ALL SELECT (x->>'inventory_item_id')::uuid,x->>'code',(x->>'required')::numeric
 FROM jsonb_array_elements(public.swiftpress_service_ink_requirements(p_order_id)) x
 ) requirements GROUP BY id ORDER BY id LOOP
  IF item.required IS NULL OR item.required<=0 THEN RAISE EXCEPTION 'Invalid locked inventory quantity' USING ERRCODE='55000'; END IF;
  SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id=o.branch_id AND inventory_item_id=item.id FOR UPDATE;
  IF NOT FOUND OR before_quantity<item.required THEN RAISE EXCEPTION 'Insufficient inventory for %',item.code USING ERRCODE='23514'; END IF;
  result:=result||jsonb_build_array(jsonb_build_object('code',item.code,'required_units',item.required,'available_units',before_quantity));
  IF p_release_id IS NOT NULL THEN
   after_quantity:=before_quantity-item.required;
   UPDATE public.branch_inventory SET quantity_on_hand=after_quantity WHERE branch_id=o.branch_id AND inventory_item_id=item.id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,
    performed_by,idempotency_key,reason,metadata)
   VALUES(o.branch_id,item.id,o.id,p_release_id,'automatic_deduction',-item.required,before_quantity,after_quantity,
    public.current_profile_id(),'release:'||o.id::text||':inventory:'||item.id::text,'Tarpaulin order release',jsonb_build_object('locked_inventory_usage',o.pricing_snapshot->'inventory_usage'));
  END IF;
 END LOOP;
 RETURN result;
END;$fn$;
CREATE OR REPLACE FUNCTION public.calculate_registered_customer_tarpaulin_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE s public.order_submissions%ROWTYPE; d public.submission_tarpaulin_details%ROWTYPE;
 t public.tarpaulin_settings%ROWTYPE; r public.tarpaulin_rates%ROWTYPE; b public.etc_baselines%ROWTYPE;
 draft jsonb; artifact jsonb; a record; rule record; items jsonb:='[]'; units numeric; installed numeric;
 chargeable numeric; hem numeric; total numeric; extra_min integer:=0; extra_max integer:=0; provisional boolean;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id()
  AND order_type='registered' AND service_code='tarpaulin_printing' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin costing unavailable' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.services WHERE code=s.service_code AND is_active AND allows_registered_orders AND NOT requires_afa;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin service unavailable' USING ERRCODE='55000'; END IF;
 draft:=s.calculation_snapshot->'draft_tarpaulin_configuration';
 IF jsonb_typeof(draft) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Save Tarpaulin configuration first' USING ERRCODE='55000'; END IF;
 PERFORM public.set_registered_customer_tarpaulin_configuration(s.id,(draft->>'size_id')::uuid,(draft->>'material_id')::uuid,
  (draft->>'landscape')::boolean,(draft->>'quantity')::integer,draft->>'eyelets',(draft->>'hemming')::boolean,(draft->>'layout_design')::boolean);
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id;
 SELECT * INTO d FROM public.submission_tarpaulin_details WHERE submission_id=s.id;
 SELECT * INTO t FROM public.tarpaulin_settings WHERE id=1;
 SELECT * INTO r FROM public.tarpaulin_rates WHERE tarpaulin_size_id=d.tarpaulin_size_id AND tarpaulin_material_id=d.tarpaulin_material_id AND is_active;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin fixed rate unavailable' USING ERRCODE='55000'; END IF;
 SELECT * INTO b FROM public.etc_baselines WHERE service_code='tarpaulin_printing' AND is_active
  AND (branch_id=s.branch_id OR branch_id IS NULL) ORDER BY branch_id NULLS LAST LIMIT 1;
 IF NOT FOUND OR t.production_day_basis<>'calendar_days' THEN RAISE EXCEPTION 'Tarpaulin production window unavailable' USING ERRCODE='55000'; END IF;
 artifact:=public.swiftpress_tarpaulin_source(s.id);
 installed:=CASE WHEN draft->>'eyelets'='perimeter_eyelets' THEN greatest(4,ceil(d.perimeter_ft/2)) ELSE 4 END*s.quantity;
 chargeable:=greatest(installed-4*s.quantity,0);
 hem:=CASE WHEN (draft->>'hemming')::boolean THEN d.perimeter_ft*s.quantity ELSE 0 END;
 provisional:=t.is_provisional OR d.is_provisional_snapshot OR r.is_provisional OR b.is_provisional;
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,tarpaulin_rate_id,description,quantity,unit_amount,is_provisional_snapshot)
 VALUES(s.id,'tarpaulin_print','tarpaulin_printing',r.id,d.size_label_snapshot||' — '||d.material_name_snapshot,s.quantity,r.amount,r.is_provisional);
 FOR a IN SELECT o.code,o.display_name,o.is_provisional AS option_provisional,addon_rate.*
  FROM public.submission_tarpaulin_addons selected JOIN public.tarpaulin_addon_options o ON o.code=selected.addon_code
  JOIN public.tarpaulin_addon_rates addon_rate ON addon_rate.addon_code=o.code AND addon_rate.is_active WHERE selected.submission_id=s.id LOOP
  units:=CASE a.code WHEN 'perimeter_eyelets' THEN chargeable WHEN 'hemming_all_sides' THEN hem ELSE 1 END;
  extra_min:=extra_min+a.minimum_extra_seconds;extra_max:=extra_max+a.maximum_extra_seconds;
  provisional:=provisional OR a.is_provisional OR a.option_provisional;
  INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,tarpaulin_addon_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
  VALUES(s.id,(CASE a.code WHEN 'hemming_all_sides' THEN 'tarpaulin_hemming' WHEN 'layout_design' THEN 'tarpaulin_layout_design' ELSE 'tarpaulin_eyelets' END)::public.cost_item_type,
   'tarpaulin_printing',a.id,a.display_name,greatest(units,1),CASE WHEN units=0 THEN 0 ELSE a.amount END,a.is_provisional,
   jsonb_build_object('addon_code',a.code,'chargeable_units',units,'installed_eyelets',installed));
 END LOOP;
 FOR rule IN SELECT u.*,i.code AS item_code,i.base_unit FROM public.inventory_usage_rules u
  JOIN public.inventory_items i ON i.id=u.inventory_item_id AND i.is_active
  WHERE u.service_code='tarpaulin_printing' AND u.is_active
   AND i.code NOT IN ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
   AND (u.tarpaulin_material_id=d.tarpaulin_material_id OR u.tarpaulin_material_id IS NULL)
   AND (u.tarpaulin_addon_code IS NULL OR EXISTS(SELECT 1 FROM public.submission_tarpaulin_addons chosen_addon WHERE chosen_addon.submission_id=s.id AND chosen_addon.addon_code=u.tarpaulin_addon_code))
  ORDER BY u.inventory_item_id,u.id LOOP
  units:=CASE rule.consumption_basis WHEN 'per_square_foot' THEN d.area_sq_ft*s.quantity
   WHEN 'per_eyelet' THEN installed WHEN 'per_linear_foot' THEN hem ELSE NULL END;
  IF units IS NULL OR units<=0 THEN RAISE EXCEPTION 'Unsupported Tarpaulin inventory rule' USING ERRCODE='55000'; END IF;
  items:=items||jsonb_build_array(jsonb_build_object('usage_rule_id',rule.id,'inventory_item_id',rule.inventory_item_id,
   'inventory_item_code',rule.item_code,'base_unit',rule.base_unit,'consumption_basis',rule.consumption_basis,
   'quantity_per_unit',rule.quantity_per_unit,'required_units',round(units*rule.quantity_per_unit,4),
   'is_provisional',rule.is_provisional,'formula_parameters',rule.formula_parameters));
  provisional:=provisional OR rule.is_provisional;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(items) x WHERE (x->>'inventory_item_id')::uuid=
  (SELECT inventory_item_id FROM public.tarpaulin_materials WHERE id=d.tarpaulin_material_id)) THEN
  RAISE EXCEPTION 'Tarpaulin vinyl inventory rule unavailable' USING ERRCODE='55000'; END IF;
 SELECT sum(line_amount) INTO total FROM public.submission_cost_items WHERE submission_id=s.id;
 UPDATE public.order_submissions SET subtotal_amount=r.amount*s.quantity,addon_amount=total-r.amount*s.quantity,
  total_amount=total,uses_provisional_configuration=provisional,calculation_snapshot=jsonb_build_object(
   'version',1,'service_code','tarpaulin_printing','branch_id',s.branch_id,'draft_tarpaulin_configuration',draft,
   'files',jsonb_build_array(artifact),'inventory_usage',items,'total_amount',total,
   'tarpaulin_configuration',to_jsonb(d)||jsonb_build_object('quantity',s.quantity,'orientation',CASE WHEN (draft->>'landscape')::boolean THEN 'landscape' ELSE 'portrait' END,
    'normalized_short_side_ft',least(d.requested_width_ft,d.requested_height_ft),'normalized_long_side_ft',greatest(d.requested_width_ft,d.requested_height_ft),
    'eyelets',draft->>'eyelets','eyelet_installed_units',installed,'eyelet_chargeable_units',chargeable,'hemming_units',hem,
    'layout_design',(draft->>'layout_design')::boolean,'recommended_resolution_dpi',t.recommended_resolution_dpi,
    'selected_add_ons',(SELECT jsonb_agg(addon_code ORDER BY addon_code) FROM public.submission_tarpaulin_addons WHERE submission_id=s.id)),
   'production_window',jsonb_build_object('day_basis',t.production_day_basis,'minimum_seconds',b.minimum_duration_seconds+extra_min,
    'maximum_seconds',b.maximum_duration_seconds+extra_max,'approval_required',(draft->>'layout_design')::boolean,
    'status',CASE WHEN (draft->>'layout_design')::boolean THEN 'unavailable' ELSE 'available' END,
    'unavailable_reason',CASE WHEN (draft->>'layout_design')::boolean THEN 'Awaiting customer approval of revised artwork' END))
 WHERE id=s.id;
 RETURN public.get_registered_customer_tarpaulin_cost_preview(s.id);
END;$fn$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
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
        'unit_contract_version',1,'units_per_reporting_unit', item.units_per_reporting_unit,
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

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.get_super_admin_inventory(p_branch_id uuid DEFAULT NULL) RETURNS jsonb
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
    'base_unit',x.base_unit,'reporting_unit',x.reporting_unit,'unit_contract_version',1,'units_per_reporting_unit',x.units_per_reporting_unit,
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

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres;

COMMIT;
