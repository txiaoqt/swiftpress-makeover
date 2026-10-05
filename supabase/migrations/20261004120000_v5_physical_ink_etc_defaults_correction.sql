BEGIN;
-- V5 is additive. No stock, ledger, paid or locked snapshot is rewritten.
SELECT pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET ROLE swiftpress_inventory_finishing_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_v5_ink_defaults() RETURNS jsonb
LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT '{"black_ml_per_coverage_equivalent":0.0144,"equal_cmy_ml_per_channel_coverage_equivalent":0.0087,
 "book_binding_medium_ml_per_page":0.0288,"tarpaulin_ml_per_square_foot":0.1750,
 "photo":{"1x1":0.0021,"2x2":0.0083,"passport":0.0051,"loose_cute":0.0125,
 "loose_wallet":0.0182,"loose_3r":0.0365,"loose_4r":0.0500,"loose_5r":0.0729,"loose_8r":0.1667}}'::jsonb
$f$;

-- A tier's maximum must fit one whole configured channel container. Legacy
-- values without trustworthy physical capacity deterministically use defaults.
CREATE OR REPLACE FUNCTION public.swiftpress_v5_ink_value(p_raw jsonb,p_default numeric,p_capacity numeric,p_multiplier numeric,p_legacy boolean)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE n numeric; valid boolean:=false; absent boolean;
BEGIN
 absent:=p_raw IS NULL OR p_raw='null'::jsonb OR p_raw='""'::jsonb;
 IF NOT absent AND jsonb_typeof(p_raw) IN ('number','string') THEN
  BEGIN
   n:=(p_raw#>>'{}')::numeric;
   valid:=n::text NOT IN ('NaN','Infinity','-Infinity') AND n>0 AND n=round(n,4)
    AND p_capacity IS NOT NULL AND p_capacity>0 AND n*p_multiplier<=p_capacity;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN valid:=false;
  END;
 END IF;
 IF NOT absent AND NOT valid AND NOT p_legacy THEN
  RAISE EXCEPTION 'Invalid physical ink estimate: must fit a configured container at four decimals' USING ERRCODE='22023';
 END IF;
 IF valid THEN RETURN jsonb_build_object('value',n,'source','custom','provisional',true); END IF;
 IF NOT p_legacy AND (p_capacity IS NULL OR p_default*p_multiplier>p_capacity) THEN
  RAISE EXCEPTION 'System estimate exceeds configured container' USING ERRCODE='22023';
 END IF;
 RETURN jsonb_build_object('value',p_default,'source','system_default','default_version',1,'provisional',true);
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_v5_materialize_ink(p_pool text,p_input jsonb,p_legacy boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE result jsonb:=p_input; defaults jsonb:=public.swiftpress_v5_ink_defaults(); provenance jsonb:='{}';
 codes text[]; code text; size text; key text; capacity numeric; smallest numeric; chosen jsonb; photo jsonb:='{}'; capacities jsonb:='{}';
BEGIN
 IF p_pool NOT IN ('standard','tarpaulin') OR jsonb_typeof(p_input) IS DISTINCT FROM 'object' THEN
 RAISE EXCEPTION 'Invalid printer pool configuration' USING ERRCODE='22023'; END IF;
 codes:=ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'];
 IF p_pool='tarpaulin' THEN codes:=ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink']; END IF;
 FOREACH code IN ARRAY codes LOOP
  capacity:=NULL;
  BEGIN
   IF p_input->code->>'container_type' IN ('bottle','pack','cartridge') THEN
    capacity:=(p_input->code->>'capacity_ml')::numeric;
    IF capacity::text IN ('NaN','Infinity','-Infinity') OR capacity<=0 OR capacity<>trunc(capacity) OR capacity>9999999999 THEN capacity:=NULL; END IF;
   END IF;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN capacity:=NULL;
  END;
  IF NOT p_legacy AND capacity IS NULL THEN RAISE EXCEPTION 'Explicit physical container capacity required' USING ERRCODE='22023'; END IF;
  capacities:=capacities||jsonb_build_object(code,capacity);
  IF capacity IS NULL THEN smallest:=0; ELSE smallest:=least(coalesce(smallest,capacity),capacity); END IF;
  IF p_pool='tarpaulin' THEN
   chosen:=public.swiftpress_v5_ink_value(p_input->code->'ml_per_square_foot',0.1750,capacity,1,p_legacy);
   result:=jsonb_set(result,ARRAY[code],coalesce(result->code,'{}')||jsonb_build_object('ml_per_square_foot',chosen->'value'));
   provenance:=provenance||jsonb_build_object(code,chosen-'value');
  ELSE
   FOREACH size IN ARRAY public.swiftpress_required_photo_ink_sizes() LOOP
    chosen:=public.swiftpress_v5_ink_value(p_input->'photo_ml_per_piece'->size->code,(defaults->'photo'->>size)::numeric,capacity,1,p_legacy);
    photo:=jsonb_set(photo,ARRAY[size],coalesce(photo->size,'{}')||jsonb_build_object(code,chosen->'value'));
    provenance:=provenance||jsonb_build_object('photo_'||size||'_'||code,chosen-'value');
   END LOOP;
  END IF;
 END LOOP;
 IF p_pool='standard' THEN
  FOREACH key IN ARRAY ARRAY['black_ml_per_coverage_equivalent','equal_cmy_ml_per_channel_coverage_equivalent','book_binding_medium_ml_per_page'] LOOP
   capacity:=CASE WHEN key='black_ml_per_coverage_equivalent' THEN (capacities->>'black_ink')::numeric
    WHEN key='book_binding_medium_ml_per_page' AND smallest>0 THEN least((capacities->>'black_ink')::numeric*2,
     (capacities->>'cyan_ink')::numeric*6,(capacities->>'magenta_ink')::numeric*6,(capacities->>'yellow_ink')::numeric*6)
    ELSE nullif(smallest,0) END;
   chosen:=public.swiftpress_v5_ink_value(p_input->key,(defaults->>key)::numeric,capacity,
     CASE WHEN key='book_binding_medium_ml_per_page' THEN 1 ELSE 4 END,p_legacy);
   result:=result||jsonb_build_object(key,chosen->'value');
   provenance:=provenance||jsonb_build_object(key,chosen-'value');
  END LOOP;
  result:=result||jsonb_build_object('photo_ml_per_piece',photo);
 END IF;
 RETURN result||jsonb_build_object('v5_provenance',provenance);
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_v5_rule_parameters(p_configuration jsonb,p_service text,p_code text) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE n numeric; params jsonb; key text; size text; provenance jsonb:='{}';
BEGIN
 IF p_service IN ('bw_print','colored_print') THEN
  key:=CASE WHEN p_service='bw_print' THEN 'black_ml_per_coverage_equivalent' ELSE 'equal_cmy_ml_per_channel_coverage_equivalent' END;
  n:=(p_configuration->>key)::numeric;
  params:=jsonb_build_object('model','v5_tiered_physical','minimum_ml',n,'tier_multipliers',jsonb_build_array(1,2,3,4),
    'tier_upper_pct',jsonb_build_array(25,50,75,100),'allocation',CASE WHEN p_service='bw_print' THEN 'black_only' ELSE 'equal_cmyk_quarters' END);
  provenance:=p_configuration->'v5_provenance'->key;
  IF p_service='colored_print' AND p_code='black_ink' THEN
   params:=params||jsonb_build_object('monochrome_minimum_ml',p_configuration->'black_ml_per_coverage_equivalent',
    'monochrome_provenance',p_configuration->'v5_provenance'->'black_ml_per_coverage_equivalent');
  END IF;
 ELSIF p_service='book_binding' THEN
  params:=jsonb_build_object('model','book_binding_medium_physical','total_ml_per_page',p_configuration->'book_binding_medium_ml_per_page','allocation','black_half_cmy_sixth');
  provenance:=p_configuration->'v5_provenance'->'book_binding_medium_ml_per_page';
 ELSIF p_service='photo_print' THEN
  params:=jsonb_build_object('model','photo_size_physical','ml_per_piece',(SELECT jsonb_object_agg(k,v->p_code) FROM jsonb_each(p_configuration->'photo_ml_per_piece') e(k,v)));
  FOR size IN SELECT jsonb_object_keys(p_configuration->'photo_ml_per_piece') LOOP
   provenance:=provenance||jsonb_build_object(size,p_configuration->'v5_provenance'->('photo_'||size||'_'||p_code));
  END LOOP;
 ELSE
  params:=jsonb_build_object('model','tarpaulin_physical_provisional','ml_per_square_foot',p_configuration->p_code->'ml_per_square_foot');
  provenance:=p_configuration->'v5_provenance'->p_code;
 END IF;
 RETURN params||jsonb_build_object('physical_model_version',5,'provisional',true,'provenance',provenance);
END $f$;


CREATE OR REPLACE FUNCTION public.configure_super_admin_printer_ink_cutover(p_pool text,p_configuration jsonb,p_branch_openings jsonb,p_request_id uuid) RETURNS jsonb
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
   units_per_reporting_unit=capacity,default_minimum_threshold=threshold,is_active=true WHERE id=ink.id;
  parameters:=jsonb_build_object('provisional',true,'cutover_request_id',p_request_id,'configuration_digest',digest);
  UPDATE public.inventory_usage_rules SET is_active=true,formula_parameters=parameters||public.swiftpress_v5_rule_parameters(p_configuration,service_code,ink.code) WHERE inventory_item_id=ink.id;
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

CREATE OR REPLACE FUNCTION public.update_super_admin_printer_ink_calibration(p_pool text,p_configuration jsonb,p_expected jsonb) RETURNS jsonb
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
 -- Current physical metadata bounds the estimates; browser capacity is not authority.
 FOR ink IN SELECT id,code,reporting_unit,units_per_reporting_unit FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id FOR UPDATE LOOP
  p_configuration:=jsonb_set(p_configuration,ARRAY[ink.code],coalesce(p_configuration->ink.code,'{}')||jsonb_build_object('container_type',ink.reporting_unit,'capacity_ml',ink.units_per_reporting_unit));
 END LOOP;
 p_configuration:=public.swiftpress_v5_materialize_ink(p_pool,p_configuration);
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) LOOP
  UPDATE public.inventory_usage_rules SET formula_parameters=(formula_parameters-'coverage_divisor_pct'-'ml_per_coverage_equivalent'-'estimation_policy'-'color_policy')||public.swiftpress_v5_rule_parameters(p_configuration,service_code,ink.code)
   WHERE inventory_item_id=ink.id AND is_active;
 END LOOP;
 IF p_pool='standard' THEN PERFORM public.swiftpress_physical_ink_model(); ELSE PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
 RETURN jsonb_build_object('configured',true);
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_physical_ink_model() RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE item_count integer; rule_count integer; coefficient numeric; capacity numeric;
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
IF (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code IN ('bw_print','colored_print') AND r.formula_parameters->>'model'='v5_tiered_physical' AND r.formula_parameters->>'physical_model_version'='5' AND r.formula_parameters->'tier_multipliers'='[1,2,3,4]'::jsonb AND r.formula_parameters->'tier_upper_pct'='[25,50,75,100]'::jsonb AND r.formula_parameters->>'allocation'=CASE WHEN r.service_code='bw_print' THEN 'black_only' ELSE 'equal_cmyk_quarters' END)<>5 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF (SELECT count(DISTINCT r.formula_parameters->>'minimum_ml') FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='colored_print')<>1 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
IF (SELECT r.formula_parameters->'minimum_ml' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='bw_print' AND r.is_active) IS DISTINCT FROM (SELECT r.formula_parameters->'monochrome_minimum_ml' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='colored_print' AND r.is_active) THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
FOR coefficient,capacity IN SELECT (r.formula_parameters->>'minimum_ml')::numeric,i.units_per_reporting_unit FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code IN ('bw_print','colored_print') LOOP
 IF coefficient IS NULL OR coefficient<=0 OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<>round(coefficient,4) OR coefficient*4>capacity THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
END LOOP;
IF (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='book_binding' AND r.formula_parameters->>'model'='book_binding_medium_physical')<>4
 OR (SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='photo_print' AND r.formula_parameters->>'model'='photo_size_physical')<>4
 THEN RAISE EXCEPTION 'Incomplete physical ink configuration' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_validate_service_ink_calibration(jsonb_build_object('book_binding_medium_ml_per_page',
 (SELECT r.formula_parameters->'total_ml_per_page' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='book_binding' AND r.is_active),
 'photo_ml_per_piece',(SELECT jsonb_object_agg(size_code,(SELECT jsonb_object_agg(i.code,r.formula_parameters->'ml_per_piece'->size_code)
 FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND r.is_active AND r.service_code='photo_print')) FROM unnest(public.swiftpress_required_photo_ink_sizes()) size_code)));
RETURN true;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_validate_service_ink_calibration(p_configuration jsonb) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE coefficient numeric; size_code text; channel text;
BEGIN
 coefficient:=(p_configuration->>'book_binding_medium_ml_per_page')::numeric;
 IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0
 OR coefficient*0.5>coalesce((p_configuration->'black_ink'->>'capacity_ml')::numeric,(SELECT units_per_reporting_unit FROM public.inventory_items WHERE code='black_ink')) OR coefficient/6>(SELECT min(coalesce((p_configuration->code->>'capacity_ml')::numeric,units_per_reporting_unit)) FROM public.inventory_items WHERE code IN ('cyan_ink','magenta_ink','yellow_ink')) OR coefficient<>round(coefficient,4) THEN
 RAISE EXCEPTION 'Explicit Book Binding medium mL/page calibration required' USING ERRCODE='22023'; END IF;
 FOREACH size_code IN ARRAY public.swiftpress_required_photo_ink_sizes() LOOP
  FOREACH channel IN ARRAY ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'] LOOP
   coefficient:=(p_configuration->'photo_ml_per_piece'->size_code->>channel)::numeric;
   IF coefficient IS NULL OR coefficient::text IN ('NaN','Infinity','-Infinity') OR coefficient<=0
   OR coefficient>coalesce((p_configuration->channel->>'capacity_ml')::numeric,(SELECT units_per_reporting_unit FROM public.inventory_items WHERE code=channel)) OR coefficient<>round(coefficient,4) THEN
   RAISE EXCEPTION 'Explicit Photo per-size/channel calibration required for % / %',size_code,channel USING ERRCODE='22023'; END IF;
  END LOOP;
 END LOOP;
END $f$;

CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_package(p_item_id uuid,p_reporting_unit public.inventory_unit,p_capacity numeric,p_expected jsonb) RETURNS void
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
 IF i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') THEN PERFORM public.swiftpress_physical_ink_model();
 ELSIF i.code IN ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') THEN PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_tarpaulin_physical_ink_model() RETURNS boolean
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
  OR channel.formula_parameters->>'physical_model_version' IS DISTINCT FROM '5'
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric>channel.units_per_reporting_unit
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric<>round((channel.formula_parameters->>'ml_per_square_foot')::numeric,4)
  OR channel.formula_parameters->>'ml_per_square_foot' IS NULL
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric<=0
  OR (channel.formula_parameters->>'ml_per_square_foot')::numeric::text IN ('NaN','Infinity','-Infinity') THEN
  RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
 END LOOP;
 IF n<>4 THEN RAISE EXCEPTION 'Incomplete Tarpaulin physical ink configuration' USING ERRCODE='55000'; END IF;
 RETURN true;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_service_ink_requirements(p_order_id uuid) RETURNS jsonb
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
   'metadata',jsonb_build_object('model',r.formula_parameters->>'model','physical_model_version',5,'provenance',r.formula_parameters->'provenance','provisional',true,'unquantized_estimate_ml',required,'ledger_scale',4)));
 END LOOP;
 IF jsonb_array_length(result)<>4 THEN RAISE EXCEPTION 'Incomplete service ink configuration' USING ERRCODE='55000'; END IF;
 RETURN result;
END $f$;


GRANT EXECUTE ON FUNCTION public.swiftpress_v5_materialize_ink(text,jsonb,boolean),public.swiftpress_v5_rule_parameters(jsonb,text,text),public.swiftpress_required_photo_ink_sizes() TO postgres;
RESET ROLE;
DO $migration$
DECLARE pool text; codes text[]; configuration jsonb; ink record; effective jsonb;
BEGIN
 FOREACH pool IN ARRAY ARRAY['standard','tarpaulin'] LOOP
  codes:=CASE WHEN pool='standard' THEN ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'] ELSE ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink'] END;
  SELECT jsonb_object_agg(code,jsonb_build_object('container_type',reporting_unit,'capacity_ml',CASE WHEN reporting_unit IN ('bottle','pack','cartridge') THEN units_per_reporting_unit END)) INTO configuration FROM public.inventory_items WHERE code=ANY(codes);
  IF pool='standard' THEN
   configuration:=configuration||jsonb_build_object(
    'black_ml_per_coverage_equivalent',(SELECT r.formula_parameters->'ml_per_coverage_equivalent' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='bw_print'),
    'equal_cmy_ml_per_channel_coverage_equivalent',(SELECT CASE WHEN count(r.formula_parameters->'ml_per_coverage_equivalent')=3 AND count(DISTINCT r.formula_parameters->>'ml_per_coverage_equivalent')=1 THEN to_jsonb(min(r.formula_parameters->>'ml_per_coverage_equivalent')) END FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code IN ('cyan_ink','magenta_ink','yellow_ink') AND r.service_code='colored_print'),
    'book_binding_medium_ml_per_page',(SELECT r.formula_parameters->'total_ml_per_page' FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code='black_ink' AND r.service_code='book_binding'),
    'photo_ml_per_piece',(SELECT jsonb_object_agg(size,(SELECT jsonb_object_agg(i.code,r.formula_parameters->'ml_per_piece'->size) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code=ANY(codes) AND r.service_code='photo_print')) FROM unnest(public.swiftpress_required_photo_ink_sizes()) size));
  ELSE
   FOR ink IN SELECT i.code,r.formula_parameters FROM public.inventory_items i JOIN public.inventory_usage_rules r ON r.inventory_item_id=i.id WHERE i.code=ANY(codes) LOOP
    configuration:=jsonb_set(configuration,ARRAY[ink.code],configuration->ink.code||jsonb_build_object('ml_per_square_foot',ink.formula_parameters->'ml_per_square_foot'));
   END LOOP;
  END IF;
  effective:=public.swiftpress_v5_materialize_ink(pool,configuration,true);
  FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) LOOP
   UPDATE public.inventory_usage_rules SET formula_parameters=(formula_parameters-'coverage_divisor_pct'-'ml_per_coverage_equivalent'-'estimation_policy'-'color_policy')||public.swiftpress_v5_rule_parameters(effective,service_code,ink.code) WHERE inventory_item_id=ink.id AND formula_parameters->>'physical_model_version' IS DISTINCT FROM '5';
  END LOOP;
 END LOOP;
END $migration$;
SET ROLE swiftpress_inventory_finishing_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_v5_materialize_ink(text,jsonb,boolean),public.swiftpress_v5_rule_parameters(jsonb,text,text),public.swiftpress_required_photo_ink_sizes() FROM postgres;


CREATE OR REPLACE FUNCTION public.get_super_admin_physical_inventory_configuration() RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('version',1,'physical_model_version',5,'defaults',public.swiftpress_v5_ink_defaults(),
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

CREATE OR REPLACE FUNCTION public.swiftpress_v5_page_ink(p_snapshot jsonb,p_service text,p_code text,p_parameters jsonb,p_copies integer)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE page jsonb; coverage numeric; coefficient numeric; classification text; total numeric:=0;
BEGIN
 IF jsonb_typeof(p_snapshot->'page_analyses') IS DISTINCT FROM 'array' OR p_copies IS NULL OR p_copies<1 THEN RAISE EXCEPTION 'Locked page ink evidence unavailable' USING ERRCODE='55000'; END IF;
 FOR page IN SELECT value FROM jsonb_array_elements(p_snapshot->'page_analyses') LOOP
  IF page->'analysis_payload'->>'is_blank'='true' THEN CONTINUE; END IF;
  IF page->'analysis_payload'->>'is_blank' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Locked page blank state unavailable' USING ERRCODE='55000'; END IF;
  classification:=page->'analysis_payload'->>'page_classification';
  IF p_service='bw_print' OR (p_service='colored_print' AND classification='MONOCHROME') THEN
   IF p_code<>'black_ink' THEN CONTINUE; END IF;
   coverage:=(page->>'black_coverage_pct')::numeric;
   coefficient:=(p_parameters->>CASE WHEN p_service='bw_print' THEN 'minimum_ml' ELSE 'monochrome_minimum_ml' END)::numeric;
  ELSIF p_service='colored_print' AND classification IN ('ACTUAL_COLOR','SCANNED') THEN
   coverage:=(page->>'colored_coverage_pct')::numeric;
   coefficient:=(p_parameters->>'minimum_ml')::numeric;
  ELSE RAISE EXCEPTION 'Locked page classification unavailable' USING ERRCODE='55000'; END IF;
  IF coverage IS NULL OR coverage::text IN ('NaN','Infinity','-Infinity') OR coverage<0 OR coverage>100 OR coefficient IS NULL OR coefficient<=0 THEN
   RAISE EXCEPTION 'Locked page ink evidence unavailable' USING ERRCODE='55000'; END IF;
  total:=total+coefficient*CASE WHEN coverage<=25 THEN 1 WHEN coverage<=50 THEN 2 WHEN coverage<=75 THEN 3 ELSE 4 END;
 END LOOP;
 RETURN round(total*p_copies,4);
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_v5_ink_defaults(),public.swiftpress_v5_ink_value(jsonb,numeric,numeric,numeric,boolean),public.swiftpress_v5_materialize_ink(text,jsonb,boolean),public.swiftpress_v5_rule_parameters(jsonb,text,text),public.swiftpress_v5_page_ink(jsonb,text,text,jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_v5_page_ink(jsonb,text,text,jsonb,integer) TO swiftpress_registered_order_owner;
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
$function$;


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
$function$;


RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
-- Only the print component changes. Existing setup/binding and finishing remain.
UPDATE public.etc_baselines SET minimum_duration_seconds=CASE service_code WHEN 'bw_print' THEN 6 ELSE 12 END,
 maximum_duration_seconds=CASE service_code WHEN 'bw_print' THEN 6 ELSE 12 END,is_provisional=true
 WHERE is_active AND baseline_type='service_per_page' AND service_code IN ('bw_print','colored_print','book_binding') AND calculation_basis='per_page';
-- Photo option JSON is the single authority for future, unlocked Photo ETC.
-- Retired baselines remain historical evidence and cannot be edited as active.
UPDATE public.etc_baselines SET is_active=false WHERE service_code='photo_print' AND baseline_code IN ('photo_print_package_preparation','photo_print_per_piece') AND is_active;


CREATE OR REPLACE FUNCTION public.validate_photo_option_configuration()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_component jsonb;
  v_component_total integer := 0;
  v_expected record;
BEGIN
  IF NEW.category='package' THEN
    NEW.configuration:=(NEW.configuration-'per_set_seconds')||jsonb_build_object('per_piece_seconds',NEW.configuration->'per_set_seconds');
  END IF;
  IF pg_catalog.jsonb_typeof(NEW.configuration) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Photo Print option configuration must be a JSON object' USING ERRCODE = '23514';
  END IF;

  IF NEW.category = 'package' AND (
    NEW.code IN ('package_1x1','package_2x2','package_passport','package_combination')
    OR NEW.configuration <> '{}'::jsonb
  ) THEN
    IF pg_catalog.jsonb_typeof(NEW.configuration->'components') IS DISTINCT FROM 'array'
       OR pg_catalog.jsonb_array_length(NEW.configuration->'components') = 0 THEN
      RAISE EXCEPTION 'Photo Package configuration requires components' USING ERRCODE = '23514';
    END IF;
    FOR v_component IN SELECT value FROM pg_catalog.jsonb_array_elements(NEW.configuration->'components') LOOP
      IF pg_catalog.jsonb_typeof(v_component) IS DISTINCT FROM 'object'
         OR NOT (v_component ? 'size_code' AND v_component ? 'quantity')
         OR v_component->>'size_code' !~ '^[a-z0-9]+$'
         OR v_component->>'quantity' !~ '^[1-9][0-9]*$' THEN
        RAISE EXCEPTION 'Photo Package component configuration is invalid' USING ERRCODE = '23514';
      END IF;
      v_component_total := v_component_total + (v_component->>'quantity')::integer;
    END LOOP;
    IF v_component_total IS DISTINCT FROM NEW.included_quantity THEN
      RAISE EXCEPTION 'Photo Package components must match included quantity' USING ERRCODE = '23514';
    END IF;
  END IF;

  SELECT * INTO v_expected FROM (VALUES
    ('package_1x1', 'package', 7, 'matte', 420, 45),
    ('package_2x2', 'package', 4, 'matte', 420, 45),
    ('package_passport', 'package', 5, 'matte', 420, 45),
    ('package_combination', 'package', 8, 'matte', 420, 45),
    ('loose_cute', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_wallet', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_3r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_4r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_5r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_8r', 'loose_print', NULL, NULL, NULL, 45),
    ('studio_display', 'studio_display_only', NULL, NULL, NULL, NULL)
  ) AS expected(code, category, included_quantity, material, preparation_seconds, per_piece_seconds)
  WHERE expected.code = NEW.code;

  IF FOUND THEN
    IF NEW.category::text IS DISTINCT FROM v_expected.category
       OR NEW.included_quantity IS DISTINCT FROM v_expected.included_quantity
       OR NEW.default_material::text IS DISTINCT FROM v_expected.material
       OR (NEW.code = 'studio_display' AND NEW.is_orderable)
       OR (NEW.code = 'studio_display' AND NEW.configuration IS DISTINCT FROM '{}'::jsonb)
       OR (NEW.code <> 'studio_display' AND (NOT NEW.is_orderable OR NOT NEW.is_active))
       OR (v_expected.preparation_seconds IS NOT NULL AND (NEW.configuration->>'preparation_seconds' IS NULL OR NEW.configuration->>'preparation_seconds' !~ '^[1-9][0-9]*$'))
       OR (v_expected.per_piece_seconds IS NOT NULL AND (NEW.configuration->>'per_piece_seconds' IS NULL OR NEW.configuration->>'per_piece_seconds' !~ '^[1-9][0-9]*$'))
       OR NEW.configuration->>'dimensions' IS DISTINCT FROM (CASE NEW.code
         WHEN 'package_1x1' THEN '1 × 1 in' WHEN 'package_2x2' THEN '2 × 2 in'
         WHEN 'package_passport' THEN '35 × 45 mm' WHEN 'package_combination' THEN 'Combination'
         WHEN 'loose_cute' THEN '2 × 3 in' WHEN 'loose_wallet' THEN '2.5 × 3.5 in'
         WHEN 'loose_3r' THEN '3.5 × 5 in' WHEN 'loose_4r' THEN '4 × 6 in'
         WHEN 'loose_5r' THEN '5 × 7 in' WHEN 'loose_8r' THEN '8 × 10 in'
         ELSE NULL END)
       OR (NEW.category = 'loose_print' AND NEW.configuration IS DISTINCT FROM pg_catalog.jsonb_build_object(
         'dimensions', CASE NEW.code
           WHEN 'loose_cute' THEN '2 × 3 in' WHEN 'loose_wallet' THEN '2.5 × 3.5 in'
           WHEN 'loose_3r' THEN '3.5 × 5 in' WHEN 'loose_4r' THEN '4 × 6 in'
           WHEN 'loose_5r' THEN '5 × 7 in' WHEN 'loose_8r' THEN '8 × 10 in' END,
         'per_piece_seconds', (NEW.configuration->>'per_piece_seconds')::integer))
       OR (NEW.category = 'package' AND (
         (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(NEW.configuration)) <> 7
         OR NEW.configuration->'add_ons' IS DISTINCT FROM '{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}'::jsonb
         OR
         NEW.configuration->'components' IS DISTINCT FROM (CASE NEW.code
           WHEN 'package_1x1' THEN '[{"size_code":"1x1","display_name":"1×1","quantity":7}]'::jsonb
           WHEN 'package_2x2' THEN '[{"size_code":"2x2","display_name":"2×2","quantity":4}]'::jsonb
           WHEN 'package_passport' THEN '[{"size_code":"passport","display_name":"Passport (35 × 45 mm)","quantity":5}]'::jsonb
           WHEN 'package_combination' THEN '[{"size_code":"2x2","display_name":"2×2","quantity":2},{"size_code":"1x1","display_name":"1×1","quantity":6}]'::jsonb
         END)
         OR
         NEW.configuration->>'white_background_required' IS DISTINCT FROM 'true'
         OR NEW.configuration->>'material_display_name' IS DISTINCT FROM 'Matte Photo Paper'
         OR pg_catalog.jsonb_typeof(NEW.configuration->'add_ons') IS DISTINCT FROM 'object'
         OR NEW.configuration->'add_ons'->'with_name'->>'amount' IS DISTINCT FROM '10.00'
         OR NEW.configuration->'add_ons'->'formal_attire'->>'amount' IS DISTINCT FROM '20.00'
         OR NEW.configuration->'add_ons'->'toga'->>'amount' IS DISTINCT FROM '70.00'
         OR NEW.configuration->'add_ons'->'with_name'->>'etc_seconds' IS DISTINCT FROM '240'
         OR NEW.configuration->'add_ons'->'formal_attire'->>'etc_seconds' IS DISTINCT FROM '240'
         OR NEW.configuration->'add_ons'->'toga'->>'etc_seconds' IS DISTINCT FROM '240'
       )) THEN
      RAISE EXCEPTION 'Protected Photo Print option configuration is invalid' USING ERRCODE = '23514';
    END IF;
  END IF;
  IF NEW.category='package' THEN NEW.configuration:=(NEW.configuration-'per_piece_seconds')||jsonb_build_object('per_set_seconds',NEW.configuration->'per_piece_seconds'); END IF;
  RETURN NEW;
END;
$function$;

UPDATE public.photo_print_options SET configuration=CASE WHEN category='package' THEN
 (configuration-'per_piece_seconds')||jsonb_build_object('per_set_seconds',90)
 ELSE configuration||jsonb_build_object('per_piece_seconds',CASE code WHEN 'loose_cute' THEN 45 WHEN 'loose_wallet' THEN 45 WHEN 'loose_3r' THEN 60 WHEN 'loose_4r' THEN 90 WHEN 'loose_5r' THEN 120 WHEN 'loose_8r' THEN 180 END) END
 WHERE code IN ('package_1x1','package_2x2','package_passport','package_combination','loose_cute','loose_wallet','loose_3r','loose_4r','loose_5r','loose_8r');
GRANT CREATE ON SCHEMA public TO swiftpress_photo_cost_owner;
GRANT swiftpress_photo_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_photo_cost_owner;


CREATE OR REPLACE FUNCTION public.calculate_photo_print_cost_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE s record;o public.photo_print_options%ROWTYPE;r public.photo_print_rates%ROWTYPE;d jsonb;a text;a_amount numeric(12,2);addon numeric(12,2):=0;a_seconds integer:=0;pieces integer;etc integer;a_count integer;components jsonb;file_snapshot jsonb;inventory jsonb;rate_material public.photo_material;
BEGIN
 IF p_submission_id IS NULL
    OR (p_customer_id IS NOT NULL AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL))
    OR (p_customer_id IS NULL AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL))
 THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 SELECT x.branch_id,x.calculation_snapshot,x.quantity,x.photo_option_id,x.photo_material INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND x.status='draft' AND x.configuration_locked_at IS NULL
 AND ((p_customer_id IS NOT NULL AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL AND x.order_type='registered') OR (p_customer_id IS NULL AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp())) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002'; END IF;
 d:=s.calculation_snapshot->'draft_photo_configuration';IF pg_catalog.jsonb_typeof(d)<>'object' OR d->>'quantity' IS DISTINCT FROM s.quantity::text THEN RAISE EXCEPTION 'SwiftPress Photo configuration is incomplete' USING ERRCODE='55000';END IF;
 SELECT * INTO o FROM public.photo_print_options WHERE id=s.photo_option_id AND code=d->>'option_code' AND category::text=d->>'mode' AND is_active AND is_orderable;
 IF NOT FOUND OR o.category='studio_display_only' THEN RAISE EXCEPTION 'SwiftPress Photo option is unavailable' USING ERRCODE='55000';END IF;
 IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL AND validation_status='valid' AND mime_type IN('image/jpeg','image/png') AND extension IN('jpg','jpeg','png'))<>1 OR EXISTS(SELECT 1 FROM public.file_analyses fa JOIN public.order_files f ON f.id=fa.file_id WHERE f.submission_id=p_submission_id) THEN RAISE EXCEPTION 'Exactly one validated Photo image without AFA is required' USING ERRCODE='55000';END IF;
 rate_material:=CASE WHEN o.category='loose_print' THEN s.photo_material ELSE NULL END;
 IF (o.category='package' AND (s.photo_material IS NOT NULL OR o.default_material<>'matte')) OR (o.category='loose_print' AND s.photo_material IS NULL) THEN RAISE EXCEPTION 'SwiftPress Photo material selection is invalid' USING ERRCODE='55000';END IF;
 SELECT * INTO r FROM public.photo_print_rates WHERE photo_option_id=o.id AND material IS NOT DISTINCT FROM rate_material AND is_active;IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo rate is unavailable' USING ERRCODE='55000';END IF;
 IF pg_catalog.jsonb_typeof(d->'selected_add_ons')<>'array' THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_array_length(d->'selected_add_ons') INTO a_count;
 IF d->'selected_add_ons'?'formal_attire' AND d->'selected_add_ons'?'toga' THEN RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE='22023';END IF;
 IF o.category='loose_print' AND a_count<>0 THEN RAISE EXCEPTION 'Loose Photo Print cannot use Package add-ons' USING ERRCODE='55000';END IF;
 IF d->'selected_add_ons'?'with_name' AND (d->>'name_to_display' IS NULL OR pg_catalog.btrim(d->>'name_to_display')='') THEN RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE='22023';END IF;
 DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,(CASE WHEN o.category='package' THEN 'photo_package' ELSE 'photo_loose_print' END)::public.cost_item_type,'photo_print',r.id,CASE WHEN o.category='package' THEN o.display_name||' base' ELSE o.display_name||' - '||CASE s.photo_material WHEN 'glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END END,s.quantity,r.amount,r.is_provisional,pg_catalog.jsonb_build_object('charge_basis',CASE WHEN o.category='package' THEN 'complete_set' ELSE 'physical_piece' END));
 FOR a IN SELECT value FROM pg_catalog.jsonb_array_elements_text(d->'selected_add_ons') LOOP
  IF a NOT IN('with_name','formal_attire','toga') OR NOT(o.configuration->'add_ons'?a) THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
  a_amount:=(o.configuration->'add_ons'->a->>'amount')::numeric;addon:=addon+a_amount;a_seconds:=a_seconds+(o.configuration->'add_ons'->a->>'etc_seconds')::integer;
  INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'photo_package','photo_print',r.id,o.configuration->'add_ons'->a->>'display_name',1,a_amount,false,pg_catalog.jsonb_build_object('charge_basis','once_per_order','add_on_code',a));
 END LOOP;
 pieces:=CASE WHEN o.category='package' THEN o.included_quantity*s.quantity ELSE s.quantity END;
 components:=CASE WHEN o.category='package' THEN (SELECT pg_catalog.jsonb_agg(c.value||pg_catalog.jsonb_build_object('total_quantity',(c.value->>'quantity')::integer*s.quantity)) FROM pg_catalog.jsonb_array_elements(o.configuration->'components') c(value)) ELSE '[]'::jsonb END;
 IF (SELECT pg_catalog.count(*) FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active)<>1 THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_build_object('usage_rule_id',u.id,'inventory_item_id',i.id,'inventory_item_code',i.code,'consumption_basis',u.consumption_basis,'quantity_per_unit',u.quantity_per_unit,'is_provisional',u.is_provisional,'formula_parameters',u.formula_parameters) INTO inventory FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active;
 IF inventory IS NULL OR inventory->>'is_provisional' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 etc:=CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer+a_seconds+s.quantity*(o.configuration->>'per_set_seconds')::integer ELSE pieces*(o.configuration->>'per_piece_seconds')::integer END;
 SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'extension',f.extension,'sha256_hex',f.sha256_hex) INTO file_snapshot FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
 UPDATE public.order_submissions SET subtotal_amount=r.amount*quantity,finishing_amount=0,addon_amount=addon,total_amount=r.amount*quantity+addon,total_pages=NULL,uses_provisional_configuration=true,calculation_snapshot=pg_catalog.jsonb_build_object('version',1,'service_code','photo_print','branch_id',branch_id,'draft_photo_configuration',d,'photo_configuration',pg_catalog.jsonb_build_object('mode',o.category,'option_id',o.id,'option_code',o.code,'option_name',o.display_name,'dimensions',o.configuration->>'dimensions','sets_or_pieces',quantity,'quantity_label',CASE WHEN o.category='package' THEN 'Sets' ELSE 'Pieces' END,'included_quantity_per_set',o.included_quantity,'components',components,'total_physical_pieces',pieces,'material',CASE WHEN o.category='package' THEN 'matte' ELSE photo_material::text END,'material_display_name',CASE WHEN o.category='package' THEN 'Matte Photo Paper' WHEN photo_material='glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END,'white_background_required',o.category='package','selected_add_ons',d->'selected_add_ons','name_to_display',d->>'name_to_display','base_rate_id',r.id,'base_unit_amount',r.amount,'preparation_seconds',CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer ELSE 0 END,'add_on_seconds',a_seconds,'per_piece_seconds',CASE WHEN o.category='loose_print' THEN (o.configuration->>'per_piece_seconds')::integer ELSE NULL END,'per_set_seconds',CASE WHEN o.category='package' THEN (o.configuration->>'per_set_seconds')::integer ELSE NULL END,'etc_seconds',etc),'file',file_snapshot,'inventory_usage',inventory,'subtotal_amount',r.amount*quantity,'addon_amount',addon,'total_amount',r.amount*quantity+addon) WHERE id=p_submission_id;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_photo_cost_owner;
REVOKE swiftpress_photo_cost_owner FROM postgres;
GRANT UPDATE(configuration) ON public.photo_print_options TO swiftpress_super_admin_configuration_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
GRANT swiftpress_super_admin_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_super_admin_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_super_admin_photo_etc(p_id uuid,p_print_seconds integer,p_preparation_seconds integer,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:super-admin:global-configuration',0));
 SELECT category,configuration INTO o FROM public.photo_print_options WHERE id=p_id AND is_orderable AND is_active FOR UPDATE;
 IF NOT FOUND OR o.configuration IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Photo ETC changed; refresh and retry' USING ERRCODE='40001'; END IF;
 IF p_print_seconds IS NULL OR p_print_seconds<=0 OR
 (o.category='package' AND (p_preparation_seconds IS NULL OR p_preparation_seconds<=0)) OR
 (o.category='loose_print' AND p_preparation_seconds IS NOT NULL) THEN RAISE EXCEPTION 'Invalid Photo ETC' USING ERRCODE='22023'; END IF;
 UPDATE public.photo_print_options SET configuration=configuration||CASE WHEN o.category='package' THEN jsonb_build_object('per_set_seconds',p_print_seconds,'preparation_seconds',p_preparation_seconds) ELSE jsonb_build_object('per_piece_seconds',p_print_seconds) END WHERE id=p_id;
END $f$;
REVOKE ALL ON FUNCTION public.set_super_admin_photo_etc(uuid,integer,integer,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.set_super_admin_photo_etc(uuid,integer,integer,jsonb) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres;
DO $guard$ BEGIN IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>40 THEN RAISE EXCEPTION 'V5 requires exactly 40 public base tables'; END IF; END $guard$;
COMMIT;

