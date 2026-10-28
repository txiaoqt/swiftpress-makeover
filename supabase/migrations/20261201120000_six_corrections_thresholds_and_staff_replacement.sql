-- LOCAL ONLY. Additive successor to the existing 20261201110000 lineage.
-- Explicit durable Base/package intent only; unresolved legacy intent rejects atomically.
-- Replacement evidence is recorded prospectively, never backfilled from inactivity.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE six_function_metadata ON COMMIT DROP AS
 SELECT p.oid, to_jsonb(p)-'prosrc' AS metadata
 FROM pg_catalog.pg_proc p WHERE p.oid IN (
 'public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)'::regprocedure,
 'public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure,
 'public.get_super_admin_staff_management()'::regprocedure,
 'public.configure_super_admin_printer_ink_cutover(text,jsonb,jsonb,uuid)'::regprocedure,
 'public.initialize_branch_inventory()'::regprocedure,
 'public.initialize_new_inventory_item_for_branches()'::regprocedure,
 'public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)'::regprocedure,
 'public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,inventory_unit,numeric,inventory_unit,inventory_unit,numeric)'::regprocedure,
 'public.swiftpress_transfer_hem_stock()'::regprocedure);
DO $guard$
DECLARE r record;
BEGIN
 IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.profiles'::regclass AND attname='staff_replaced_at' AND NOT attisdropped) THEN
  RAISE EXCEPTION 'Replacement marker already exists; reconcile migration lineage' USING ERRCODE='55000';
 END IF;
 FOR r IN SELECT * FROM (VALUES
 ('public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)','swiftpress_inventory_finishing_owner','bf84dd0a98c626e7ae9cb2bd29a8322b'),
 ('public.replace_branch_admin(uuid,uuid,uuid,text)','swiftpress_super_admin_staff_owner','3c5f16893e52947111939f18a506a583'),
 ('public.get_super_admin_staff_management()','swiftpress_super_admin_staff_owner','391e5496154acf67a7d2e08b7ad4c3e9'),
 ('public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,public.inventory_unit,numeric,public.inventory_unit,public.inventory_unit,numeric)','swiftpress_super_admin_inventory_owner','c3e2b02ae980b103f3685b39e4efefa3'),
 ('public.configure_super_admin_printer_ink_cutover(text,jsonb,jsonb,uuid)','swiftpress_inventory_finishing_owner','6096088711135dc3c6314ce64bf92ced'),
 ('public.initialize_branch_inventory()','swiftpress_function_owner','8d8637f586a5748cb24e22f07e184304'),
 ('public.initialize_new_inventory_item_for_branches()','swiftpress_function_owner','3c0b1386c61e61215e073273ee55fd3e'),
 ('public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)','swiftpress_super_admin_inventory_owner','cbaddf6cecd0187a792638b94aae7b50'),
 ('public.swiftpress_transfer_hem_stock()','swiftpress_physical_stock_correction_owner','66236ae141c203e04170c35091f67360')
 ) x(signature,owner_name,source_hash) LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(r.signature)
   AND pg_get_userbyid(p.proowner)=r.owner_name AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND md5(replace(p.prosrc,E'\r\n',E'\n'))=r.source_hash) THEN
   RAISE EXCEPTION 'Unexpected prerequisite: %',r.signature USING ERRCODE='55000';
  END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_inventory_finishing_owner','swiftpress_super_admin_staff_owner','swiftpress_super_admin_inventory_owner','swiftpress_function_owner','swiftpress_physical_stock_correction_owner')
  AND (rolcanlogin OR rolsuper OR rolinherit OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls)) THEN
  RAISE EXCEPTION 'Unsafe protected owner attributes' USING ERRCODE='55000';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_inventory_finishing_owner','swiftpress_super_admin_staff_owner','swiftpress_super_admin_inventory_owner','swiftpress_function_owner','swiftpress_physical_stock_correction_owner') AND has_schema_privilege(rolname,'public','CREATE')) THEN
  RAISE EXCEPTION 'Unexpected existing owner schema CREATE privilege' USING ERRCODE='55000';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole
  AND roleid IN ('swiftpress_inventory_finishing_owner'::regrole,'swiftpress_super_admin_staff_owner'::regrole,'swiftpress_super_admin_inventory_owner'::regrole,'swiftpress_function_owner'::regrole,'swiftpress_physical_stock_correction_owner'::regrole) AND inherit_option) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority' USING ERRCODE='55000';
 END IF;
END $guard$;
CREATE TEMP TABLE six_prior_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_inventory_finishing_owner','swiftpress_super_admin_staff_owner','swiftpress_super_admin_inventory_owner','swiftpress_function_owner','swiftpress_physical_stock_correction_owner');
CREATE TEMP TABLE six_all_memberships ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;

-- NULL is unresolved legacy intent. No existing default or branch is annotated.
ALTER TABLE public.inventory_items ADD COLUMN default_threshold_intent jsonb
 CHECK(default_threshold_intent IS NULL OR (jsonb_typeof(default_threshold_intent)='object'
 AND default_threshold_intent->>'basis' IN ('base','package','legacy')));
ALTER TABLE public.branch_inventory ADD COLUMN threshold_intent jsonb
 CHECK(threshold_intent IS NULL OR (jsonb_typeof(threshold_intent)='object'
 AND threshold_intent->>'basis' IN ('base','package','legacy')));
COMMENT ON COLUMN public.inventory_items.default_threshold_intent IS
 'Verified selected threshold evidence, inherited prospectively. NULL/legacy never implies a package count.';
COMMENT ON COLUMN public.branch_inventory.threshold_intent IS
 'Verified selected threshold evidence; original conversion is immutable across capacity changes. NULL/legacy requires reconciliation.';
GRANT SELECT(default_threshold_intent),UPDATE(default_threshold_intent) ON public.inventory_items TO swiftpress_inventory_finishing_owner;
GRANT SELECT(threshold_intent),UPDATE(threshold_intent) ON public.branch_inventory
 TO swiftpress_inventory_finishing_owner,swiftpress_super_admin_inventory_owner,swiftpress_physical_stock_correction_owner;
GRANT SELECT(default_threshold_intent) ON public.inventory_items TO swiftpress_function_owner;
GRANT INSERT(threshold_intent) ON public.branch_inventory TO swiftpress_function_owner;

ALTER TABLE public.profiles ADD COLUMN staff_replaced_at timestamptz;
COMMENT ON COLUMN public.profiles.staff_replaced_at IS
 'Time of an actual protected replacement recorded prospectively; NULL does not establish historical replacement or its absence.';
-- Column-only authority for the existing NOLOGIN staff owner, never browser roles.
GRANT SELECT(staff_replaced_at),UPDATE(staff_replaced_at) ON public.profiles TO swiftpress_super_admin_staff_owner;
GRANT swiftpress_inventory_finishing_owner,swiftpress_super_admin_staff_owner,swiftpress_super_admin_inventory_owner,swiftpress_function_owner,swiftpress_physical_stock_correction_owner TO postgres
 WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner,swiftpress_super_admin_staff_owner,swiftpress_super_admin_inventory_owner,swiftpress_function_owner,swiftpress_physical_stock_correction_owner;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;

-- Pure, protected evidence construction/validation: no balance, ledger or role writes.
CREATE FUNCTION public.swiftpress_make_threshold_intent(p_basis text,p_quantity numeric,
 p_unit public.inventory_unit,p_conversion numeric,p_base numeric,p_source text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $intent$
BEGIN
 IF p_basis IS NULL OR p_basis NOT IN ('base','package') OR p_unit IS NULL
 OR p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity')
 OR p_quantity<0 OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999.9999
 OR p_conversion IS NULL OR p_conversion::text IN ('NaN','Infinity','-Infinity')
 OR p_conversion<=0 OR p_conversion<>round(p_conversion,4)
 OR p_base IS NULL OR p_base::text IN ('NaN','Infinity','-Infinity')
 OR p_base<0 OR p_base<>trunc(p_base) OR p_base>9999999999.9999
 OR p_base<>p_quantity*p_conversion OR (p_basis='base' AND p_conversion<>1)
 OR p_source IS NULL OR btrim(p_source)='' THEN
  RAISE EXCEPTION 'Invalid exact threshold intent' USING ERRCODE='22023';
 END IF;
 RETURN jsonb_build_object('basis',p_basis,'quantity',p_quantity,'selected_unit',p_unit,
  'original_conversion',p_conversion,'original_base',p_base,'current_base',p_base,
  'source',p_source,'recorded_at',transaction_timestamp());
END $intent$;
CREATE FUNCTION public.swiftpress_threshold_intent_target(p_intent jsonb,p_current numeric,
 p_base public.inventory_unit,p_old_capacity numeric,p_capacity numeric) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $intent$
DECLARE q numeric; original numeric; target numeric;
BEGIN
 IF p_intent IS NULL OR p_intent->>'basis' IS NULL OR p_intent->>'basis' NOT IN ('base','package')
 OR jsonb_typeof(p_intent->'quantity') IS DISTINCT FROM 'number'
 OR jsonb_typeof(p_intent->'original_conversion') IS DISTINCT FROM 'number'
 OR jsonb_typeof(p_intent->'original_base') IS DISTINCT FROM 'number'
 OR jsonb_typeof(p_intent->'current_base') IS DISTINCT FROM 'number'
 OR nullif(p_intent->>'source','') IS NULL OR nullif(p_intent->>'recorded_at','') IS NULL
 OR (p_intent->>'current_base')::numeric IS DISTINCT FROM p_current THEN
  RAISE EXCEPTION 'Verified threshold intent required; legacy reconciliation is unresolved' USING ERRCODE='22023';
 END IF;
 q:=(p_intent->>'quantity')::numeric; original:=(p_intent->>'original_conversion')::numeric;
 IF q<0 OR q<>trunc(q) OR original<=0 OR original<>round(original,4)
 OR (p_intent->>'original_base')::numeric<>q*original
 OR (p_intent->>'original_base')::numeric<>trunc((p_intent->>'original_base')::numeric)
 OR (p_intent->>'selected_unit') IS NULL THEN
  RAISE EXCEPTION 'Invalid retained threshold evidence' USING ERRCODE='22023'; END IF;
 IF p_intent->>'basis'='base' THEN
  IF p_intent->>'selected_unit' IS DISTINCT FROM p_base::text OR original<>1 OR q<>p_current THEN
   RAISE EXCEPTION 'Stale Base threshold intent' USING ERRCODE='22023'; END IF;
  target:=q;
 ELSE
  IF p_intent->>'selected_unit'=p_base::text OR q*p_old_capacity<>p_current THEN
   RAISE EXCEPTION 'Stale package threshold intent' USING ERRCODE='22023'; END IF;
  target:=q*p_capacity;
 END IF;
 IF target::text IN ('NaN','Infinity','-Infinity') OR target<0 OR target<>trunc(target) OR target>9999999999.9999 THEN
  RAISE EXCEPTION 'Exact whole Base threshold required; no rounding' USING ERRCODE='22023'; END IF;
 RETURN target;
END $intent$;
REVOKE ALL ON FUNCTION public.swiftpress_make_threshold_intent(text,numeric,public.inventory_unit,numeric,numeric,text),
 public.swiftpress_threshold_intent_target(jsonb,numeric,public.inventory_unit,numeric,numeric)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_make_threshold_intent(text,numeric,public.inventory_unit,numeric,numeric,text)
 TO swiftpress_super_admin_inventory_owner,swiftpress_physical_stock_correction_owner;

CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_package(p_item_id uuid,p_reporting_unit public.inventory_unit,p_capacity numeric,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; v_default numeric; v_target numeric; b record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 SELECT id,code,category,base_unit,reporting_unit,units_per_reporting_unit,is_active,default_minimum_threshold,default_threshold_intent INTO i FROM public.inventory_items WHERE id=p_item_id FOR UPDATE;
 IF NOT FOUND OR NOT i.is_active THEN RAISE EXCEPTION 'Active configurable inventory unavailable' USING ERRCODE='22023'; END IF;
 IF jsonb_build_object('reporting_unit',i.reporting_unit,'capacity',i.units_per_reporting_unit) IS DISTINCT FROM p_expected THEN
 RAISE EXCEPTION 'Inventory conversion changed concurrently' USING ERRCODE='PT409'; END IF;
 IF NOT ((i.code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper',
 'a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper','lamination_unit') AND p_reporting_unit='ream')
 OR (i.code='tarpaulin_eyelets' AND p_reporting_unit='pack') OR (i.code='tarpaulin_hem_tape_meter' AND p_reporting_unit='roll')
 OR (i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
 AND p_reporting_unit IN ('bottle','pack','cartridge'))) OR p_reporting_unit IS NULL THEN
 RAISE EXCEPTION 'Unapproved inventory/package relationship' USING ERRCODE='22023'; END IF;
 IF p_capacity IS NULL OR p_capacity::text IN ('NaN','Infinity','-Infinity') OR p_capacity<=0 OR p_capacity>9999999999
 OR p_capacity<>round(p_capacity,4) OR (i.base_unit='sheet' OR i.base_unit='piece' OR i.base_unit='milliliter') AND p_capacity<>trunc(p_capacity) THEN
 RAISE EXCEPTION 'Invalid exact package capacity' USING ERRCODE='22023'; END IF;

 -- The cutover advisory lock and item UPDATE lock above serialize release,
 -- selected-unit edits and future branch initialization. Lock balances in order.
 IF p_capacity IS DISTINCT FROM i.units_per_reporting_unit THEN
  PERFORM 1 FROM public.branch_inventory bi WHERE bi.inventory_item_id=i.id ORDER BY bi.branch_id FOR UPDATE;
  v_default:=public.swiftpress_threshold_intent_target(i.default_threshold_intent,i.default_minimum_threshold,i.base_unit,i.units_per_reporting_unit,p_capacity);
  FOR b IN SELECT bi.branch_id,bi.minimum_threshold,bi.threshold_intent FROM public.branch_inventory bi
    WHERE bi.inventory_item_id=i.id ORDER BY bi.branch_id LOOP
   v_target:=public.swiftpress_threshold_intent_target(b.threshold_intent,b.minimum_threshold,i.base_unit,i.units_per_reporting_unit,p_capacity);
   IF v_target IS DISTINCT FROM b.minimum_threshold THEN
    UPDATE public.branch_inventory SET minimum_threshold=v_target,threshold_intent=b.threshold_intent||jsonb_build_object('current_base',v_target)
     WHERE inventory_item_id=i.id AND branch_id=b.branch_id;
   END IF;
  END LOOP;
 ELSE
  v_default:=i.default_minimum_threshold;
 END IF;
 -- Only configuration and thresholds change. No on-hand or ledger write.
 UPDATE public.inventory_items SET reporting_unit=p_reporting_unit,units_per_reporting_unit=p_capacity,
  default_minimum_threshold=v_default,default_threshold_intent=CASE WHEN p_capacity IS DISTINCT FROM i.units_per_reporting_unit
 THEN i.default_threshold_intent||jsonb_build_object('current_base',v_default) ELSE i.default_threshold_intent END WHERE id=i.id;
 IF i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') THEN PERFORM public.swiftpress_physical_ink_model();
 ELSIF i.code IN ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') THEN PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
END $f$;
RESET ROLE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
CREATE OR REPLACE FUNCTION public.configure_super_admin_printer_ink_cutover(p_pool text, p_configuration jsonb, p_branch_openings jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 p_configuration:=public.swiftpress_v5_materialize_ink(p_pool,p_configuration);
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
   units_per_reporting_unit=capacity,default_minimum_threshold=threshold,
   default_threshold_intent=public.swiftpress_make_threshold_intent('base',threshold,'milliliter',1,threshold,'explicit physical ink cutover threshold'),is_active=true WHERE id=ink.id;
  parameters:=jsonb_build_object('provisional',true,'cutover_request_id',p_request_id,'configuration_digest',digest);
  UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||public.swiftpress_v5_rule_parameters(p_configuration,service_code,ink.code) WHERE inventory_item_id=ink.id;
  FOR opening_row IN SELECT value FROM jsonb_array_elements(p_branch_openings) LOOP
   opening:=(opening_row->>ink.code)::numeric;
   UPDATE public.branch_inventory SET quantity_on_hand=opening,minimum_threshold=threshold,
    threshold_intent=public.swiftpress_make_threshold_intent('base',threshold,'milliliter',1,threshold,'explicit physical ink cutover threshold') WHERE branch_id=(opening_row->>'branch_id')::uuid AND inventory_item_id=ink.id;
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
END $function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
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
    minimum_threshold,
    threshold_intent
  )
  SELECT
    NEW.id,
    inventory_item.id,
    inventory_item.default_minimum_threshold,
    inventory_item.default_threshold_intent
  FROM public.inventory_items AS inventory_item;

  RETURN NEW;
END;
$function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.initialize_new_inventory_item_for_branches()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  INSERT INTO public.branch_inventory (
    branch_id,
    inventory_item_id,
    minimum_threshold,
    threshold_intent
  )
  SELECT
    branch_record.id,
    NEW.id,
    NEW.default_minimum_threshold,
    NEW.default_threshold_intent
  FROM public.branches AS branch_record;

  RETURN NEW;
END;
$function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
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
  PERFORM 1 FROM public.swiftpress_mr03_lock_threshold_item(p_inventory_item_id);
  SELECT quantity_on_hand,minimum_threshold INTO v_quantity,v_old FROM public.branch_inventory
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Balance unavailable' USING ERRCODE='P0002'; END IF;
  IF v_old<>p_expected_minimum_threshold THEN
    RAISE EXCEPTION 'Inventory threshold changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.branch_inventory SET minimum_threshold=p_target_minimum_threshold,
    threshold_intent=public.swiftpress_make_threshold_intent('base',p_target_minimum_threshold,
      (SELECT base_unit FROM public.inventory_items WHERE id=p_inventory_item_id),1,p_target_minimum_threshold,'protected Base threshold setter')
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
  RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
    'quantity_on_hand',v_quantity,'previous_minimum_threshold',v_old,'minimum_threshold',p_target_minimum_threshold,
    'is_low_stock',v_quantity<=p_target_minimum_threshold,
    'stock_status',CASE WHEN v_quantity=0 THEN 'out_of_stock'
      WHEN v_quantity<=p_target_minimum_threshold THEN 'low_stock' ELSE 'in_stock' END);
END;$function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_threshold_unit(p_branch_id uuid, p_inventory_item_id uuid, p_expected_minimum_threshold numeric, p_unit inventory_unit, p_quantity numeric, p_expected_base_unit inventory_unit, p_expected_reporting_unit inventory_unit, p_expected_conversion numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE i record; v_target numeric; v_result jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN
  RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_branch_id IS NULL OR p_inventory_item_id IS NULL OR p_unit IS NULL OR p_quantity IS NULL
  OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<0
  OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999.9999 THEN
  RAISE EXCEPTION 'Invalid selected threshold' USING ERRCODE='22023'; END IF;
 SELECT * INTO i FROM public.swiftpress_mr03_lock_threshold_item(p_inventory_item_id);
 IF NOT FOUND OR NOT i.is_active THEN
  RAISE EXCEPTION 'Active item unavailable' USING ERRCODE='P0002'; END IF;
 IF i.base_unit IS DISTINCT FROM p_expected_base_unit
  OR i.reporting_unit IS DISTINCT FROM p_expected_reporting_unit
  OR i.units_per_reporting_unit IS DISTINCT FROM p_expected_conversion THEN
  RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
 IF p_unit IS DISTINCT FROM coalesce(i.reporting_unit,i.base_unit) THEN
  RAISE EXCEPTION 'Configured Reporting/Package unit required' USING ERRCODE='22023'; END IF;
 IF i.units_per_reporting_unit IS NULL OR i.units_per_reporting_unit<=0
  OR i.units_per_reporting_unit::text IN ('NaN','Infinity','-Infinity') THEN
  RAISE EXCEPTION 'Invalid authoritative conversion' USING ERRCODE='22023'; END IF;
 v_target:=p_quantity*CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END;
 IF v_target>9999999999.9999 OR v_target<>trunc(v_target) THEN
  RAISE EXCEPTION 'Exact whole Base threshold required; no rounding' USING ERRCODE='22023'; END IF;
 -- The item SHARE lock remains held while the existing authority locks the balance,
 -- checks expected threshold, mutates and emits the existing transactional events.
 v_result:=public.set_super_admin_inventory_minimum_threshold(p_branch_id,p_inventory_item_id,
  p_expected_minimum_threshold,v_target);
 UPDATE public.branch_inventory SET threshold_intent=public.swiftpress_make_threshold_intent(
  CASE WHEN p_unit=i.base_unit THEN 'base' ELSE 'package' END,p_quantity,p_unit,
  CASE WHEN p_unit=i.base_unit THEN 1 ELSE i.units_per_reporting_unit END,v_target,'protected selected-unit threshold setter')
 WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
 RETURN v_result;
END $function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_physical_stock_correction_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_transfer_hem_stock()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r record; first_row record; last_balance numeric; target numeric; new_id uuid; stamp timestamptz; last_stamp timestamptz; movement_stamp timestamptz;
BEGIN
 SELECT id INTO new_id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter';
 FOR r IN SELECT b.branch_id,b.inventory_item_id,b.quantity_on_hand,b.minimum_threshold,i.code FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
 WHERE i.code='tarpaulin_hem_tape'
 ORDER BY b.branch_id,b.inventory_item_id FOR UPDATE OF b LOOP
  IF r.quantity_on_hand=0 THEN
   UPDATE public.branch_inventory SET minimum_threshold=ceil(r.minimum_threshold*0.3048),
    threshold_intent=public.swiftpress_make_threshold_intent('base',ceil(r.minimum_threshold*0.3048),'meter',1,ceil(r.minimum_threshold*0.3048),'protected feet-to-meters threshold conversion') WHERE branch_id=r.branch_id AND inventory_item_id=new_id;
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
   UPDATE public.branch_inventory SET quantity_on_hand=target,minimum_threshold=ceil(r.minimum_threshold*0.3048),
    threshold_intent=public.swiftpress_make_threshold_intent('base',ceil(r.minimum_threshold*0.3048),'meter',1,ceil(r.minimum_threshold*0.3048),'protected feet-to-meters threshold conversion')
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
END $function$;
RESET ROLE;

SET LOCAL ROLE swiftpress_super_admin_staff_owner;
CREATE OR REPLACE FUNCTION public.replace_branch_admin(
  p_branch_id uuid, p_expected_current_admin_profile_id uuid,
  p_replacement_profile_id uuid, p_replacement_full_name text
) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_current uuid;
  v_replacement record;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_id IS NULL OR p_replacement_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch and replacement identity are required' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.branches WHERE id = p_branch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch not found' USING ERRCODE = '22023';
  END IF;
  SELECT id INTO v_current FROM public.profiles
    WHERE branch_id = p_branch_id AND role = 'branch_admin'::public.user_role AND is_active;
  IF v_current IS DISTINCT FROM p_expected_current_admin_profile_id THEN
    RAISE EXCEPTION 'Current administrator changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  SELECT id, role, branch_id, is_active INTO v_replacement FROM public.profiles
    WHERE id = p_replacement_profile_id FOR UPDATE;
  IF FOUND THEN
    IF v_replacement.role <> 'branch_admin'::public.user_role THEN
      RAISE EXCEPTION 'Replacement must already be a Branch Admin' USING ERRCODE = '22023';
    END IF;
    IF v_replacement.is_active AND
       (v_replacement.branch_id <> p_branch_id OR v_replacement.id IS DISTINCT FROM v_current) THEN
      RAISE EXCEPTION 'Active administrator cannot be moved' USING ERRCODE = '55000';
    END IF;
    IF v_replacement.id = v_current THEN
      RETURN p_replacement_profile_id;
    END IF;
  ELSIF p_replacement_full_name IS NULL OR pg_catalog.btrim(p_replacement_full_name) = '' THEN
    RAISE EXCEPTION 'Replacement name required' USING ERRCODE = '22023';
  END IF;
  IF v_current IS NOT NULL THEN
    UPDATE public.profiles SET is_active = false, staff_replaced_at = pg_catalog.transaction_timestamp() WHERE id = v_current;
  END IF;
  IF v_replacement.id IS NOT NULL THEN
    UPDATE public.profiles SET branch_id = p_branch_id, is_active = true, staff_replaced_at = NULL
      WHERE id = p_replacement_profile_id;
  ELSE
    INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
      VALUES (p_replacement_profile_id, pg_catalog.btrim(p_replacement_full_name),
        'branch_admin'::public.user_role, p_branch_id, true);
  END IF;
  RETURN p_replacement_profile_id;
END;
$function$;
CREATE OR REPLACE FUNCTION public.get_super_admin_staff_management() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'display_name', (SELECT p.full_name FROM public.profiles p WHERE p.id = public.current_profile_id()),
    'counts', pg_catalog.jsonb_build_object(
      'total', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role AND (is_active OR staff_replaced_at IS NULL)),
      'active', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role AND is_active),
      'inactive', (SELECT pg_catalog.count(*) FROM public.profiles WHERE role = 'branch_admin'::public.user_role AND NOT is_active AND staff_replaced_at IS NULL)
    ),
    'branches', COALESCE((SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('id', b.id, 'name', b.name, 'address', b.address,
        'is_active', b.is_active, 'current_branch_admin_profile_id', p.id)
      ORDER BY pg_catalog.lower(b.name), b.id)
      FROM public.branches b LEFT JOIN public.profiles p ON p.branch_id = b.id
        AND p.role = 'branch_admin'::public.user_role AND p.is_active), '[]'::jsonb),
    'staff', COALESCE((SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('profile_id', p.id, 'full_name', p.full_name,
        'branch_id', p.branch_id, 'branch_name', b.name, 'branch_is_active', b.is_active,
        'is_active', p.is_active, 'created_at', p.created_at, 'updated_at', p.updated_at)
      ORDER BY pg_catalog.lower(p.full_name), p.id)
      FROM public.profiles p JOIN public.branches b ON b.id = p.branch_id
      WHERE p.role = 'branch_admin'::public.user_role AND (p.is_active OR p.staff_replaced_at IS NULL)), '[]'::jsonb)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

RESET ROLE;

-- Invalidate stale evidence from other trusted threshold writers without touching stock.
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
CREATE FUNCTION public.swiftpress_invalidate_branch_threshold_intent() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $intent$
BEGIN
 IF NEW.minimum_threshold IS DISTINCT FROM OLD.minimum_threshold
 AND NEW.threshold_intent IS NOT DISTINCT FROM OLD.threshold_intent AND OLD.threshold_intent IS NOT NULL THEN
  NEW.threshold_intent:=OLD.threshold_intent||jsonb_build_object('basis','legacy');
 END IF;
 RETURN NEW;
END $intent$;
CREATE FUNCTION public.swiftpress_invalidate_default_threshold_intent() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $intent$
BEGIN
 IF NEW.default_minimum_threshold IS DISTINCT FROM OLD.default_minimum_threshold
 AND NEW.default_threshold_intent IS NOT DISTINCT FROM OLD.default_threshold_intent AND OLD.default_threshold_intent IS NOT NULL THEN
  NEW.default_threshold_intent:=OLD.default_threshold_intent||jsonb_build_object('basis','legacy');
 END IF;
 RETURN NEW;
END $intent$;
REVOKE ALL ON FUNCTION public.swiftpress_invalidate_branch_threshold_intent(),public.swiftpress_invalidate_default_threshold_intent()
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_invalidate_branch_threshold_intent(),public.swiftpress_invalidate_default_threshold_intent() TO postgres;
RESET ROLE;
CREATE TRIGGER six_branch_threshold_intent BEFORE UPDATE OF minimum_threshold ON public.branch_inventory
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_invalidate_branch_threshold_intent();
CREATE TRIGGER six_default_threshold_intent BEFORE UPDATE OF default_minimum_threshold ON public.inventory_items
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_invalidate_default_threshold_intent();
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_invalidate_branch_threshold_intent(),public.swiftpress_invalidate_default_threshold_intent() FROM postgres;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner,swiftpress_super_admin_staff_owner,swiftpress_super_admin_inventory_owner,swiftpress_function_owner,swiftpress_physical_stock_correction_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.six_prior_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_temp.six_function_metadata old JOIN pg_proc p ON p.oid=old.oid
  WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata) THEN
  RAISE EXCEPTION 'Protected function metadata drift' USING ERRCODE='55000';
 END IF;
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   EXCEPT SELECT * FROM pg_temp.six_all_memberships)
  UNION ALL (SELECT * FROM pg_temp.six_all_memberships
   EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)) THEN
  RAISE EXCEPTION 'Role membership drift' USING ERRCODE='55000';
 END IF;
END $restore$;
COMMIT;
