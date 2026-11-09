-- Controlled Corrections #1/#3. Additive compatibility package; never edit applied migrations.
-- Apply only after the matching application build has been reviewed. No hosted execution here.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '45s';

DO $preflight$
BEGIN
  IF CURRENT_USER <> 'postgres'
     OR to_regprocedure('public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text)') IS NULL
     OR to_regprocedure('public.get_branch_tarpaulin_queue()') IS NULL
     OR to_regprocedure('public.swiftpress_tarpaulin_inventory(uuid,bigint)') IS NULL
     OR to_regrole('swiftpress_transfer_owner') IS NULL
     OR to_regrole('swiftpress_registered_order_owner') IS NULL
     OR has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
     OR to_regnamespace('swiftpress_transfer_batches') IS NOT NULL
     OR (SELECT count(*) FROM pg_auth_members m
          WHERE m.member='postgres'::regrole AND m.grantor='supabase_admin'::regrole
            AND m.admin_option AND NOT m.inherit_option AND NOT m.set_option
            AND m.roleid IN ('swiftpress_transfer_owner'::regrole,
                             'swiftpress_registered_order_owner'::regrole))<>2
     OR EXISTS(SELECT 1 FROM pg_auth_members m
          WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole
            AND m.roleid IN ('swiftpress_transfer_owner'::regrole,
                             'swiftpress_registered_order_owner'::regrole))
  THEN RAISE EXCEPTION 'Three-correction prerequisite mismatch; stop for Architecture review' USING ERRCODE='55000';
  END IF;
END $preflight$;

-- The verified baseline gives postgres ADMIN-only membership in the two
-- protected owner roles. Self-granted SET membership is transaction-scoped:
-- the postgres-issued grants are explicitly revoked before commit, leaving
-- both original supabase_admin memberships untouched.
GRANT swiftpress_transfer_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;

-- PostgreSQL 17 requires reviewed SET privilege on the assigned schema owner.
-- All owner role switches below are transaction-scoped and reset explicitly.
CREATE SCHEMA swiftpress_transfer_batches AUTHORIZATION swiftpress_transfer_owner;
-- The private line mapping needs a foreign key to the existing postgres-owned
-- transfer table. The temporary REFERENCES grant is revoked after creation.
GRANT REFERENCES(id) ON public.interbranch_stock_requests TO swiftpress_transfer_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
REVOKE ALL ON SCHEMA swiftpress_transfer_batches FROM PUBLIC;
CREATE TABLE swiftpress_transfer_batches.requests (
  id uuid PRIMARY KEY,
  actor_id uuid NOT NULL,
  source_branch_id uuid NOT NULL,
  destination_branch_id uuid NOT NULL,
  items jsonb NOT NULL,
  reason text NOT NULL,
  result jsonb,
  created_at timestamptz NOT NULL DEFAULT statement_timestamp(),
  CONSTRAINT batch_items_array CHECK (jsonb_typeof(items)='array' AND jsonb_array_length(items) BETWEEN 1 AND 100),
  CONSTRAINT batch_reason_length CHECK (char_length(reason) BETWEEN 1 AND 200)
);
ALTER TABLE swiftpress_transfer_batches.requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swiftpress_transfer_batches.requests FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE swiftpress_transfer_batches.lines (
 transfer_id uuid PRIMARY KEY REFERENCES public.interbranch_stock_requests(id) ON DELETE RESTRICT,
 batch_id uuid NOT NULL REFERENCES swiftpress_transfer_batches.requests(id) ON DELETE RESTRICT,
 item_position smallint NOT NULL CHECK(item_position BETWEEN 1 AND 100),
 UNIQUE(batch_id,item_position)
);
ALTER TABLE swiftpress_transfer_batches.lines ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swiftpress_transfer_batches.lines FROM PUBLIC,anon,authenticated,service_role;
-- Global minimums must see every active branch, not the caller's RLS-limited
-- branch. Temporarily allow postgres to create a single fixed-path, narrowly
-- callable threshold reader. USAGE is needed to attach its INSERT trigger.
GRANT USAGE, CREATE ON SCHEMA swiftpress_transfer_batches TO postgres;
RESET ROLE;
REVOKE REFERENCES(id) ON public.interbranch_stock_requests FROM swiftpress_transfer_owner;

-- The authoritative request minimum is the maximum configured base-unit stock
-- threshold across active branches, converted exactly to the item's selected
-- reporting unit, rounded up to a whole request quantity. No branch stock or
-- existing threshold is rewritten.
CREATE FUNCTION swiftpress_transfer_batches.minimum_quantity(p_item_id uuid)
RETURNS numeric LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $min$
DECLARE v_min numeric; v_unit numeric;
BEGIN
  SELECT greatest(i.default_minimum_threshold,coalesce(max(b.minimum_threshold),0)),
    CASE WHEN i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit
      THEN 1 ELSE i.units_per_reporting_unit END
  INTO v_min,v_unit
  FROM public.inventory_items i
  LEFT JOIN public.branch_inventory b ON b.inventory_item_id=i.id
    AND EXISTS(SELECT 1 FROM public.branches a WHERE a.id=b.branch_id AND a.is_active)
  WHERE i.id=p_item_id AND i.is_active
  GROUP BY i.default_minimum_threshold,i.reporting_unit,i.base_unit,i.units_per_reporting_unit;
  IF NOT FOUND OR v_unit IS NULL OR v_unit<=0 OR v_min IS NULL
  THEN RAISE EXCEPTION 'Inventory request threshold unavailable' USING ERRCODE='P0002'; END IF;
  RETURN greatest(1,ceil(v_min/v_unit));
END $min$;
REVOKE ALL ON FUNCTION swiftpress_transfer_batches.minimum_quantity(uuid) FROM PUBLIC,anon,authenticated,service_role;
-- No direct customer, staff or service-role access to the privileged reader.
-- Only the two protected SECURITY DEFINER owners may resolve global thresholds.
GRANT EXECUTE ON FUNCTION swiftpress_transfer_batches.minimum_quantity(uuid)
  TO swiftpress_transfer_owner,swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
GRANT USAGE ON SCHEMA swiftpress_transfer_batches TO swiftpress_registered_order_owner;

-- Covers legacy single-item RPC callers as well as the new multi-item API;
-- only future inserts are checked. No historical request is modified.
CREATE FUNCTION swiftpress_transfer_batches.enforce_minimum()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $check$
DECLARE v_required numeric; v_reporting_conversion numeric;
BEGIN
  v_required:=swiftpress_transfer_batches.minimum_quantity(NEW.inventory_item_id);
  -- Requests can use either reporting units (ream) or base units (sheet).
  -- Compare normalized base quantities, never quantities in unlike units.
  SELECT CASE WHEN i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit
    THEN 1 ELSE i.units_per_reporting_unit END INTO v_reporting_conversion
  FROM public.inventory_items i WHERE i.id=NEW.inventory_item_id AND i.is_active;
  IF v_reporting_conversion IS NULL OR v_reporting_conversion<=0 THEN
    RAISE EXCEPTION 'Inventory request unit conversion unavailable' USING ERRCODE='22023';
  END IF;
  IF NEW.requested_base<v_required*v_reporting_conversion THEN
    RAISE EXCEPTION 'Requested quantity is below the globally consistent item minimum'
      USING ERRCODE='22023';
  END IF;
  RETURN NEW;
END $check$;
REVOKE ALL ON FUNCTION swiftpress_transfer_batches.enforce_minimum() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_transfer_batches.enforce_minimum() TO postgres;
RESET ROLE;
CREATE TRIGGER swiftpress_interbranch_minimum_insert
  BEFORE INSERT ON public.interbranch_stock_requests
  FOR EACH ROW EXECUTE FUNCTION swiftpress_transfer_batches.enforce_minimum();
-- Remove all temporary postgres grants on the private schema.
SET LOCAL ROLE swiftpress_transfer_owner;
REVOKE EXECUTE ON FUNCTION swiftpress_transfer_batches.enforce_minimum() FROM postgres;
REVOKE USAGE, CREATE ON SCHEMA swiftpress_transfer_batches FROM postgres;
RESET ROLE;

-- Branch-only catalog, retaining the legacy catalog contract for existing
-- Super Admin and other readers. This is a read-only additive RPC.
CREATE FUNCTION public.get_interbranch_stock_request_catalog()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $catalog$
BEGIN
  IF NOT public.is_branch_admin_for(public.current_branch_id()) THEN
    RAISE EXCEPTION 'Active receiving Branch Admin required' USING ERRCODE='42501';
  END IF;
  RETURN jsonb_build_object(
    'branches',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'name',name) ORDER BY name,id)
      FROM public.branches WHERE is_active),'[]'::jsonb),
    'items',coalesce((SELECT jsonb_agg(jsonb_build_object(
      'id',i.id,'name',i.display_name,'base_unit',i.base_unit,
      'reporting_unit',i.reporting_unit,'conversion',i.units_per_reporting_unit,
      'min_request_quantity',swiftpress_transfer_batches.minimum_quantity(i.id))
      ORDER BY i.display_name,i.id) FROM public.inventory_items i WHERE i.is_active),'[]'::jsonb));
END $catalog$;
REVOKE ALL ON FUNCTION public.get_interbranch_stock_request_catalog() FROM PUBLIC,anon,authenticated,service_role;
-- Authorize the public RPC while postgres still owns the function.
GRANT EXECUTE ON FUNCTION public.get_interbranch_stock_request_catalog() TO authenticated;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_interbranch_stock_request_catalog()
  OWNER TO swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

-- One atomic SQL transaction for all items. Every child uses the existing
-- protected single-item request RPC so per-item events, units and authority
-- remain unchanged. A private parent row makes uncertain-outcome replay safe.
CREATE FUNCTION public.request_interbranch_stock_batch(
  p_source_branch_id uuid,p_items jsonb,p_request_id uuid,p_reason text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $batch$
DECLARE
  v_destination uuid:=public.current_branch_id();
  v_actor uuid:=public.current_profile_id();
  v_input jsonb; v_normalized jsonb:='[]'::jsonb;
  v_seen uuid[]:='{}'::uuid[]; v_id uuid; v_item_id uuid;
  v_item_text text; v_unit text; v_qty text; v_reason text;
  v_row swiftpress_transfer_batches.requests%ROWTYPE;
  v_child_result jsonb; v_items jsonb:='[]'::jsonb; v_result jsonb; v_position integer:=0;
BEGIN
  IF p_request_id IS NULL OR p_source_branch_id IS NULL OR v_actor IS NULL
     OR NOT public.is_branch_admin_for(v_destination) THEN
    RAISE EXCEPTION 'Receiving Branch Admin required' USING ERRCODE='42501';
  END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_items) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'One or more request items required' USING ERRCODE='22023';
  END IF;
  v_reason:=nullif(btrim(p_reason,E' \t\n\r'||chr(11)||chr(12)||
    U&'\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'),'');
  IF v_reason IS NULL OR char_length(v_reason)>200 THEN
    RAISE EXCEPTION 'Request reason must be 1-200 characters' USING ERRCODE='22023';
  END IF;
  FOR v_input IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_input) IS DISTINCT FROM 'object'
       OR (SELECT count(*) FROM jsonb_object_keys(v_input))<>3
       OR jsonb_typeof(v_input->'item_id') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_input->'unit') IS DISTINCT FROM 'string'
       OR jsonb_typeof(v_input->'quantity') IS DISTINCT FROM 'string' THEN
      RAISE EXCEPTION 'Invalid request item fields' USING ERRCODE='22023'; END IF;
    v_item_text:=v_input->>'item_id';
    v_unit:=v_input->>'unit';v_qty:=v_input->>'quantity';
    IF v_item_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
       OR v_qty !~ '^[1-9][0-9]{0,9}$'
       OR v_unit !~ '^[a-z][a-z_]{0,30}$' THEN
      RAISE EXCEPTION 'Invalid request item selection or whole quantity' USING ERRCODE='22023';
    END IF;
    v_item_id:=v_item_text::uuid;
    IF v_item_id=ANY(v_seen) THEN
      RAISE EXCEPTION 'Duplicate inventory item in one request' USING ERRCODE='22023'; END IF;
    v_seen:=array_append(v_seen,v_item_id);
    v_normalized:=v_normalized||jsonb_build_array(jsonb_build_object(
      'item_id',v_item_id,'unit',v_unit,'quantity',v_qty));
  END LOOP;

  INSERT INTO swiftpress_transfer_batches.requests
    (id,actor_id,source_branch_id,destination_branch_id,items,reason)
  VALUES(p_request_id,v_actor,p_source_branch_id,v_destination,v_normalized,v_reason)
  ON CONFLICT(id) DO NOTHING;
  SELECT * INTO v_row FROM swiftpress_transfer_batches.requests WHERE id=p_request_id FOR UPDATE;
  IF NOT FOUND OR v_row.actor_id IS DISTINCT FROM v_actor
     OR v_row.source_branch_id IS DISTINCT FROM p_source_branch_id
     OR v_row.destination_branch_id IS DISTINCT FROM v_destination
     OR v_row.items IS DISTINCT FROM v_normalized
     OR v_row.reason IS DISTINCT FROM v_reason THEN
    RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505';
  END IF;
  IF v_row.result IS NOT NULL THEN RETURN v_row.result; END IF;

  FOR v_input IN SELECT value FROM jsonb_array_elements(v_normalized) LOOP
    v_item_id:=(v_input->>'item_id')::uuid;
    v_unit:=v_input->>'unit'; v_qty:=v_input->>'quantity';
    v_id:=extensions.uuid_generate_v5(p_request_id,v_item_id::text);
    v_child_result:=public.request_interbranch_stock(
      p_source_branch_id,v_item_id,v_unit::public.inventory_unit,v_qty::numeric,v_id,v_reason);
    IF v_child_result->>'id' IS DISTINCT FROM v_id::text
       OR v_child_result->>'status' IS DISTINCT FROM 'requested' THEN
      RAISE EXCEPTION 'Child stock request outcome not confirmed' USING ERRCODE='55000'; END IF;
    v_position:=v_position+1;
    INSERT INTO swiftpress_transfer_batches.lines(transfer_id,batch_id,item_position)
      VALUES(v_id,p_request_id,v_position);
    v_items:=v_items||jsonb_build_array(jsonb_build_object(
      'id',v_id,'inventory_item_id',v_item_id,'status','requested'));
  END LOOP;
  v_result:=jsonb_build_object('id',p_request_id,'status','requested',
    'contract_version','multi-item-v1','items',v_items);
  UPDATE swiftpress_transfer_batches.requests SET result=v_result WHERE id=p_request_id;
  RETURN v_result;
END $batch$;
REVOKE ALL ON FUNCTION public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_interbranch_stock_batch(uuid,jsonb,uuid,text) TO authenticated;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
ALTER FUNCTION public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)
  OWNER TO swiftpress_transfer_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;

-- Append nullable grouping metadata to the existing transfer history RPC.
-- Replace an existing protected function only as its original owner.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
DO $transfer_history$
DECLARE def text; before_text text; after_text text; occurrences integer;
BEGIN
  def:=replace(pg_get_functiondef('public.get_interbranch_stock_requests()'::regprocedure),chr(13),'');
  before_text:=$before$'id',r.id,'source_branch_id'$before$;
  after_text:=$after$'id',r.id,'batch_id',bl.batch_id,'source_branch_id'$after$;
  occurrences:=(length(def)-length(replace(def,before_text,'')))/length(before_text);
  IF occurrences<>1 THEN RAISE EXCEPTION 'Transfer history ID anchor mismatch' USING ERRCODE='55000'; END IF;
  def:=replace(def,before_text,after_text);
  -- Match the stable FROM relation, not editor-dependent JOIN whitespace.
  before_text:=$before$FROM public.interbranch_stock_requests r$before$;
  after_text:=$after$FROM public.interbranch_stock_requests r
 LEFT JOIN swiftpress_transfer_batches.lines bl ON bl.transfer_id=r.id$after$;
  occurrences:=(length(def)-length(replace(def,before_text,'')))/length(before_text);
  IF occurrences<>1 THEN RAISE EXCEPTION 'Transfer history FROM anchor mismatch' USING ERRCODE='55000'; END IF;
  EXECUTE replace(def,before_text,after_text);
END $transfer_history$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;

-- Correction #3: read-only projection matching the existing authoritative
-- release-time legacy Hem Tape conversion and physical-ink requirements.
-- No locked snapshot, pricing, stock movement, or order status is changed.
CREATE FUNCTION public.swiftpress_tarpaulin_inventory_preview(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $preview$
DECLARE o public.orders%ROWTYPE; v_physical boolean; v_incomplete boolean; v_count integer;
  v_good integer; v_result jsonb;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id AND service_code='tarpaulin_printing';
  IF NOT FOUND OR NOT public.is_branch_admin_for(o.branch_id) THEN
    RAISE EXCEPTION 'Tarpaulin inventory preview unavailable' USING ERRCODE='42501'; END IF;
  IF jsonb_typeof(o.pricing_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
     OR jsonb_array_length(o.pricing_snapshot->'inventory_usage')=0 THEN
    RETURN jsonb_build_array(jsonb_build_object('code','inventory_configuration_unavailable',
      'required_units',1,'available_units',0,'sufficient',false)); END IF;
  SELECT count(*),count(*) FILTER (WHERE i.is_active AND r.is_active
    AND r.service_code='tarpaulin_printing' AND r.consumption_basis='per_square_foot'
    AND i.base_unit='milliliter' AND i.reporting_unit IN ('bottle','pack','cartridge')
    AND i.units_per_reporting_unit>0
    AND i.units_per_reporting_unit=trunc(i.units_per_reporting_unit)
    AND r.formula_parameters->>'model'='tarpaulin_physical_provisional'
    AND r.formula_parameters->>'physical_model_version'='5'
    AND CASE WHEN (r.formula_parameters->>'ml_per_square_foot') ~ '^[0-9]+(\.[0-9]{1,4})?$'
      THEN (r.formula_parameters->>'ml_per_square_foot')::numeric>0
        AND (r.formula_parameters->>'ml_per_square_foot')::numeric<=i.units_per_reporting_unit
      ELSE false END)
  INTO v_count,v_good
  FROM public.inventory_items i LEFT JOIN public.inventory_usage_rules r
    ON r.inventory_item_id=i.id AND r.service_code='tarpaulin_printing'
  WHERE i.code IN ('tarpaulin_black_ink','tarpaulin_cyan_ink',
    'tarpaulin_magenta_ink','tarpaulin_yellow_ink');
  v_physical:=v_count=4 AND v_good=4 AND NOT EXISTS(
    SELECT 1 FROM public.inventory_items i WHERE i.code='tarpaulin_ink_allowance' AND i.is_active)
    AND NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules r
      JOIN public.inventory_items i ON i.id=r.inventory_item_id
      WHERE i.code='tarpaulin_ink_allowance' AND r.is_active);
  v_incomplete:=v_count>0 AND NOT v_physical;
  WITH requirements AS (
    SELECT CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape'
      THEN (SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')
      ELSE (x->>'inventory_item_id')::uuid END AS item_id,
      CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape'
        THEN 'tarpaulin_hem_tape_meter' ELSE x->>'inventory_item_code' END AS code,
      (x->>'required_units')::numeric *
        CASE WHEN x->>'inventory_item_code'='tarpaulin_hem_tape' THEN 0.3048 ELSE 1 END AS required
    FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x
    WHERE NOT v_physical OR x->>'inventory_item_code'<>'tarpaulin_ink_allowance'
    UNION ALL
    SELECT i.id,i.code,round(
      (o.pricing_snapshot->'tarpaulin_configuration'->>'requested_width_ft')::numeric *
      (o.pricing_snapshot->'tarpaulin_configuration'->>'requested_height_ft')::numeric *
      o.quantity * (r.formula_parameters->>'ml_per_square_foot')::numeric,4)
    FROM public.inventory_items i JOIN public.inventory_usage_rules r
      ON r.inventory_item_id=i.id AND r.service_code='tarpaulin_printing'
    WHERE v_physical AND i.is_active AND r.is_active AND i.code IN
      ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
    UNION ALL
    SELECT NULL::uuid,'tarpaulin_ink_configuration_unavailable',1::numeric WHERE v_incomplete
  ), grouped AS (
    SELECT item_id,min(code) AS code,sum(required) AS required FROM requirements GROUP BY item_id
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'code',g.code,'required_units',g.required,
    'available_units',coalesce(b.quantity_on_hand,0),
    'sufficient',g.required IS NOT NULL AND g.required>0
      AND g.required<=9999999999.9999 AND coalesce(i.is_active,false)
      AND coalesce(b.quantity_on_hand,0)>=g.required)
    ORDER BY g.code),'[]'::jsonb)
  INTO v_result FROM grouped g
    LEFT JOIN public.inventory_items i ON i.id=g.item_id
    LEFT JOIN public.branch_inventory b ON b.inventory_item_id=g.item_id AND b.branch_id=o.branch_id;
  RETURN v_result;
END $preview$;
REVOKE ALL ON FUNCTION public.swiftpress_tarpaulin_inventory_preview(uuid)
  FROM PUBLIC,anon,authenticated,service_role;
-- The function's new owner automatically retains EXECUTE after the transfer.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_tarpaulin_inventory_preview(uuid)
  OWNER TO swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

-- Replace only the obsolete queue inventory read. Preserve function owner,
-- security mode, search_path, return type, grants and every other body statement.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $queue_patch$
DECLARE
  def text; old_body text; new_body text; candidate text;
  start_marker text:=$start$'inventory',(SELECT$start$;
  end_marker text:=$end$ON i.branch_id=o.branch_id AND i.inventory_item_id=(x->>'inventory_item_id')::uuid)$end$;
  start_at integer; end_at integer; occurrences integer;
BEGIN
  def:=replace(pg_get_functiondef('public.get_branch_tarpaulin_queue()'::regprocedure),chr(13),'');
  old_body:=$old$'inventory',(SELECT coalesce(jsonb_agg(jsonb_build_object('code',x->>'inventory_item_code','required_units',x->'required_units',
   'available_units',coalesce(i.quantity_on_hand,0),'sufficient',coalesce(i.quantity_on_hand,0)>=(x->>'required_units')::numeric)),'[]')
   FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x LEFT JOIN public.branch_inventory i
    ON i.branch_id=o.branch_id AND i.inventory_item_id=(x->>'inventory_item_id')::uuid)$old$;
  new_body:=$new$'inventory',public.swiftpress_tarpaulin_inventory_preview(o.id)$new$;
  -- The queue reader must match the approved predecessor except for SQL
  -- whitespace; reject semantic drift and preserve all unrelated queue code.
  occurrences:=(length(def)-length(replace(def,start_marker,'')))/length(start_marker);
  IF occurrences<>1 THEN
    RAISE EXCEPTION 'Tarpaulin queue inventory start anchor mismatch' USING ERRCODE='55000';
  END IF;
  start_at:=strpos(def,start_marker);
  end_at:=strpos(substr(def,start_at),end_marker);
  IF end_at=0 THEN
    RAISE EXCEPTION 'Tarpaulin queue inventory end anchor mismatch' USING ERRCODE='55000';
  END IF;
  candidate:=substr(def,start_at,end_at-1+length(end_marker));
  IF regexp_replace(candidate,'[[:space:]]+','','g')
       IS DISTINCT FROM regexp_replace(old_body,'[[:space:]]+','','g') THEN
    RAISE EXCEPTION 'Tarpaulin queue predecessor differs semantically; Architecture review required'
      USING ERRCODE='55000';
  END IF;
  occurrences:=(length(def)-length(replace(def,candidate,'')))/length(candidate);
  IF occurrences<>1 THEN
    RAISE EXCEPTION 'Tarpaulin queue candidate not unique' USING ERRCODE='55000';
  END IF;
  EXECUTE replace(def,candidate,new_body);
END $queue_patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

-- Remove only temporary postgres-issued SET memberships. Original
-- supabase_admin-issued grants remain unchanged and never need repair.
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF (SELECT count(*) FROM pg_trigger WHERE tgrelid='public.interbranch_stock_requests'::regclass
     AND tgname='swiftpress_interbranch_minimum_insert' AND NOT tgisinternal)<>1
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
     WHERE oid='public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure)
     IS DISTINCT FROM 'swiftpress_transfer_owner'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
     WHERE oid='public.get_interbranch_stock_request_catalog()'::regprocedure)
     IS DISTINCT FROM 'swiftpress_registered_order_owner'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
     WHERE oid='public.swiftpress_tarpaulin_inventory_preview(uuid)'::regprocedure)
     IS DISTINCT FROM 'swiftpress_registered_order_owner'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
     WHERE oid='public.get_branch_tarpaulin_queue()'::regprocedure)
     IS DISTINCT FROM 'swiftpress_registered_order_owner'
 OR has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='postgres'::regrole
       AND m.grantor='postgres'::regrole
       AND m.roleid IN ('swiftpress_transfer_owner'::regrole,
                        'swiftpress_registered_order_owner'::regrole))
 OR (SELECT count(*) FROM pg_auth_members m WHERE m.member='postgres'::regrole
       AND m.grantor='supabase_admin'::regrole AND m.admin_option
       AND NOT m.inherit_option AND NOT m.set_option
       AND m.roleid IN ('swiftpress_transfer_owner'::regrole,
                        'swiftpress_registered_order_owner'::regrole))<>2
 OR has_function_privilege('authenticated',
      'public.swiftpress_tarpaulin_inventory_preview(uuid)','EXECUTE')
 OR NOT has_function_privilege('authenticated',
      'public.get_interbranch_stock_request_catalog()','EXECUTE')
 OR NOT has_function_privilege('authenticated',
      'public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)','EXECUTE')
 OR NOT has_function_privilege('swiftpress_registered_order_owner',
      'public.swiftpress_tarpaulin_inventory_preview(uuid)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
    WHERE oid='swiftpress_transfer_batches.minimum_quantity(uuid)'::regprocedure)
    IS DISTINCT FROM 'postgres'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
    WHERE oid='swiftpress_transfer_batches.enforce_minimum()'::regprocedure)
    IS DISTINCT FROM 'swiftpress_transfer_owner'
 OR has_function_privilege('authenticated',
      'swiftpress_transfer_batches.minimum_quantity(uuid)','EXECUTE')
 OR EXISTS(SELECT 1 FROM pg_namespace n CROSS JOIN LATERAL
      aclexplode(coalesce(n.nspacl,'{}'::aclitem[])) a
      WHERE n.nspname='swiftpress_transfer_batches'
        AND a.grantee='postgres'::regrole AND a.privilege_type IN ('CREATE','USAGE'))
 THEN RAISE EXCEPTION 'Correction postflight contract mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
-- Explicitly refresh the PostgREST function signature cache after adding RPCs.
-- PostgreSQL delivers this notification only if the migration commits.
NOTIFY pgrst, 'reload schema';
COMMIT;
