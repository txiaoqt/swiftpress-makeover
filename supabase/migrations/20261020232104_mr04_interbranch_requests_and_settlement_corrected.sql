BEGIN;

-- The enum extension in 20261011120000 must commit before these values are used.
ALTER TABLE public.inventory_transactions DROP CONSTRAINT inventory_transactions_type_rules_check;
ALTER TABLE public.inventory_transactions ADD CONSTRAINT inventory_transactions_type_rules_check CHECK (
  (transaction_type='automatic_deduction' AND quantity_delta<0 AND order_id IS NOT NULL AND release_record_id IS NOT NULL)
  OR (transaction_type='manual_restock' AND quantity_delta>0 AND performed_by IS NOT NULL)
  OR (transaction_type='manual_adjustment' AND performed_by IS NOT NULL)
  OR (transaction_type='system_adjustment' AND performed_by IS NULL AND order_id IS NULL AND release_record_id IS NULL
      AND quantity_delta<>0 AND reason IS NOT NULL AND btrim(reason)<>'' AND metadata<>'{}'::jsonb)
  OR (transaction_type='transfer_dispatch' AND quantity_delta<0 AND performed_by IS NOT NULL
      AND order_id IS NULL AND release_record_id IS NULL AND metadata ? 'transfer_id')
  OR (transaction_type IN ('transfer_receipt','transfer_return') AND quantity_delta>0 AND performed_by IS NOT NULL
      AND order_id IS NULL AND release_record_id IS NULL AND metadata ? 'transfer_id')
);

CREATE ROLE swiftpress_transfer_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT USAGE ON TYPE public.inventory_unit, public.inventory_transaction_type TO swiftpress_transfer_owner;
GRANT SELECT(id,is_active,name) ON public.branches TO swiftpress_transfer_owner;
GRANT SELECT(id,base_unit,reporting_unit,units_per_reporting_unit,is_active,display_name,code)
  ON public.inventory_items TO swiftpress_transfer_owner;
GRANT SELECT(branch_id,inventory_item_id,quantity_on_hand),UPDATE(quantity_on_hand)
  ON public.branch_inventory TO swiftpress_transfer_owner;
GRANT SELECT(id,branch_id,inventory_item_id,quantity_delta,quantity_after,idempotency_key),
  INSERT(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,
         performed_by,idempotency_key,reason,metadata)
  ON public.inventory_transactions TO swiftpress_transfer_owner;
GRANT USAGE,SELECT ON SEQUENCE public.inventory_transactions_id_seq TO swiftpress_transfer_owner;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_super_admin(),public.is_branch_admin_for(uuid),
  public.current_branch_id(),public.current_profile_id(),public.current_user_role() TO swiftpress_transfer_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

CREATE TABLE public.interbranch_stock_requests (
  id uuid PRIMARY KEY,
  source_branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  destination_branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
  inventory_item_id uuid NOT NULL REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
  requested_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  selected_unit public.inventory_unit NOT NULL,
  selected_quantity numeric(14,4) NOT NULL CHECK(selected_quantity>0 AND selected_quantity=trunc(selected_quantity)),
  base_unit_snapshot public.inventory_unit NOT NULL,
  reporting_unit_snapshot public.inventory_unit,
  conversion_snapshot numeric(14,4) NOT NULL CHECK(conversion_snapshot>0),
  requested_base numeric(14,4) NOT NULL CHECK(requested_base>0),
  approved_base numeric(14,4) NOT NULL DEFAULT 0,
  dispatched_base numeric(14,4) NOT NULL DEFAULT 0,
  received_base numeric(14,4) NOT NULL DEFAULT 0,
  returned_base numeric(14,4) NOT NULL DEFAULT 0,
  written_off_base numeric(14,4) NOT NULL DEFAULT 0,
  in_transit_base numeric(14,4) GENERATED ALWAYS AS
    (dispatched_base-received_base-returned_base-written_off_base) STORED,
  status text NOT NULL DEFAULT 'requested'
    CHECK(status IN ('requested','approved','rejected','cancelled','dispatched','settled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK(source_branch_id<>destination_branch_id),
  CHECK(approved_base>=0 AND approved_base<=requested_base),
  CHECK(dispatched_base>=0 AND dispatched_base<=approved_base),
  CHECK(received_base>=0 AND returned_base>=0 AND written_off_base>=0),
  CHECK(dispatched_base>=received_base+returned_base+written_off_base),
  CHECK((status IN ('requested','rejected','cancelled') AND approved_base=0 AND dispatched_base=0)
    OR (status='approved' AND approved_base>0 AND dispatched_base=0)
    OR (status='dispatched' AND dispatched_base=approved_base AND in_transit_base>0)
    OR (status='settled' AND dispatched_base=approved_base AND dispatched_base>0 AND in_transit_base=0))
);
CREATE INDEX interbranch_requests_source_status_idx ON public.interbranch_stock_requests(source_branch_id,status,created_at DESC);
CREATE INDEX interbranch_requests_destination_status_idx ON public.interbranch_stock_requests(destination_branch_id,status,created_at DESC);
CREATE FUNCTION public.swiftpress_transfer_preserve_identity() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF ROW(NEW.id,NEW.source_branch_id,NEW.destination_branch_id,NEW.inventory_item_id,
   NEW.requested_by,NEW.selected_unit,NEW.selected_quantity,NEW.base_unit_snapshot,
   NEW.reporting_unit_snapshot,NEW.conversion_snapshot,NEW.requested_base,NEW.created_at)
   IS DISTINCT FROM
   ROW(OLD.id,OLD.source_branch_id,OLD.destination_branch_id,OLD.inventory_item_id,
   OLD.requested_by,OLD.selected_unit,OLD.selected_quantity,OLD.base_unit_snapshot,
   OLD.reporting_unit_snapshot,OLD.conversion_snapshot,OLD.requested_base,OLD.created_at)
 THEN RAISE EXCEPTION 'Transfer identity and unit snapshot are immutable' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_transfer_preserve_identity() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER preserve_interbranch_request_identity BEFORE UPDATE ON public.interbranch_stock_requests
  FOR EACH ROW EXECUTE FUNCTION public.swiftpress_transfer_preserve_identity();
CREATE TRIGGER set_interbranch_requests_updated_at BEFORE UPDATE ON public.interbranch_stock_requests
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.interbranch_stock_events (
  operation_id uuid PRIMARY KEY,
  transfer_id uuid NOT NULL REFERENCES public.interbranch_stock_requests(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK(event_type IN
    ('requested','approved','rejected','cancelled','dispatched','received','return_blocked',
     'returned','written_off','exception_received','exception_noted')),
  actor_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  quantity_base numeric(14,4) NOT NULL DEFAULT 0 CHECK(quantity_base>=0),
  reason text,
  evidence_reference text,
  result jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK(reason IS NULL OR (btrim(reason)<>'' AND char_length(reason)<=200)),
  CHECK(evidence_reference IS NULL OR (btrim(evidence_reference)<>'' AND char_length(evidence_reference)<=200))
);
CREATE INDEX interbranch_events_transfer_idx ON public.interbranch_stock_events(transfer_id,created_at,operation_id);
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.prevent_update_delete() TO postgres;
RESET ROLE;
CREATE TRIGGER prevent_append_only_mutation BEFORE UPDATE OR DELETE ON public.interbranch_stock_events
  FOR EACH ROW EXECUTE FUNCTION public.prevent_update_delete();
SET ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.prevent_update_delete() FROM postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

REVOKE ALL ON public.interbranch_stock_requests,public.interbranch_stock_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON public.interbranch_stock_requests TO swiftpress_transfer_owner;
GRANT SELECT,INSERT ON public.interbranch_stock_events TO swiftpress_transfer_owner;
ALTER TABLE public.interbranch_stock_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.interbranch_stock_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY interbranch_request_owner_all ON public.interbranch_stock_requests FOR ALL TO swiftpress_transfer_owner
  USING (public.is_super_admin() OR public.is_branch_admin_for(source_branch_id) OR public.is_branch_admin_for(destination_branch_id))
  WITH CHECK (public.is_super_admin() OR public.is_branch_admin_for(source_branch_id) OR public.is_branch_admin_for(destination_branch_id));
CREATE POLICY interbranch_event_owner_select ON public.interbranch_stock_events FOR SELECT TO swiftpress_transfer_owner
  USING (EXISTS(SELECT 1 FROM public.interbranch_stock_requests r WHERE r.id=transfer_id));
CREATE POLICY interbranch_event_owner_insert ON public.interbranch_stock_events FOR INSERT TO swiftpress_transfer_owner
  WITH CHECK (EXISTS(SELECT 1 FROM public.interbranch_stock_requests r WHERE r.id=transfer_id));
CREATE POLICY branch_inventory_transfer_select ON public.branch_inventory FOR SELECT TO swiftpress_transfer_owner
  USING (public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY branch_inventory_transfer_update ON public.branch_inventory FOR UPDATE TO swiftpress_transfer_owner
  USING (public.is_super_admin() OR public.is_branch_admin_for(branch_id))
  WITH CHECK (public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY inventory_transactions_transfer_select ON public.inventory_transactions FOR SELECT TO swiftpress_transfer_owner
  USING (public.is_super_admin() OR public.is_branch_admin_for(branch_id));
CREATE POLICY inventory_transactions_transfer_insert ON public.inventory_transactions FOR INSERT TO swiftpress_transfer_owner
  WITH CHECK (public.is_super_admin() OR public.is_branch_admin_for(branch_id));

GRANT swiftpress_transfer_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT SELECT(base_unit,units_per_reporting_unit) ON public.inventory_items TO swiftpress_mr03_item_lock_owner;
GRANT swiftpress_mr03_item_lock_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_mr03_item_lock_owner;
SET ROLE swiftpress_mr03_item_lock_owner;
CREATE FUNCTION public.swiftpress_transfer_lock_item(p_item_id uuid)
RETURNS TABLE(base_unit public.inventory_unit,reporting_unit public.inventory_unit,units_per_reporting_unit numeric,is_active boolean)
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $helper$
 SELECT i.base_unit,i.reporting_unit,i.units_per_reporting_unit,i.is_active
 FROM public.inventory_items AS i WHERE i.id=p_item_id FOR SHARE;
$helper$;
REVOKE ALL ON FUNCTION public.swiftpress_transfer_lock_item(uuid) FROM PUBLIC,postgres,anon,authenticated,service_role,supabase_admin;
GRANT EXECUTE ON FUNCTION public.swiftpress_transfer_lock_item(uuid) TO swiftpress_transfer_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr03_item_lock_owner;
REVOKE swiftpress_mr03_item_lock_owner FROM postgres GRANTED BY postgres;
SET ROLE swiftpress_transfer_owner;

CREATE FUNCTION public.get_interbranch_stock_requests() RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'id',r.id,'source_branch_id',r.source_branch_id,'source_branch_name',s.name,
   'destination_branch_id',r.destination_branch_id,'destination_branch_name',d.name,
   'inventory_item_id',r.inventory_item_id,'item_name',i.display_name,
   'selected_unit',r.selected_unit,'selected_quantity',r.selected_quantity,
   'base_unit',r.base_unit_snapshot,'conversion',r.conversion_snapshot,
   'requested_base',r.requested_base,'approved_base',r.approved_base,
   'dispatched_base',r.dispatched_base,'received_base',r.received_base,
   'returned_base',r.returned_base,'written_off_base',r.written_off_base,
   'in_transit_base',r.in_transit_base,'status',r.status,'created_at',r.created_at,
   'events',COALESCE((SELECT jsonb_agg(jsonb_build_object(
     'operation_id',e.operation_id,'event_type',e.event_type,'quantity_base',e.quantity_base,
     'reason',e.reason,'evidence_reference',e.evidence_reference,'created_at',e.created_at)
     ORDER BY e.created_at,e.operation_id) FROM public.interbranch_stock_events e
     WHERE e.transfer_id=r.id),'[]'::jsonb)) ORDER BY r.created_at DESC,r.id),'[]'::jsonb)
 FROM public.interbranch_stock_requests r
 JOIN public.branches s ON s.id=r.source_branch_id
 JOIN public.branches d ON d.id=r.destination_branch_id
 JOIN public.inventory_items i ON i.id=r.inventory_item_id
 WHERE public.is_super_admin() OR public.is_branch_admin_for(r.source_branch_id)
   OR public.is_branch_admin_for(r.destination_branch_id)
$f$;

CREATE FUNCTION public.get_interbranch_stock_catalog() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(public.current_branch_id()) THEN
   RAISE EXCEPTION 'Active inventory staff required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object(
   'branches',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',id,'name',name) ORDER BY name,id)
     FROM public.branches WHERE is_active),'[]'::jsonb),
   'items',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',id,'name',display_name,
      'base_unit',base_unit,'reporting_unit',reporting_unit,'conversion',units_per_reporting_unit)
      ORDER BY display_name,id) FROM public.inventory_items WHERE is_active),'[]'::jsonb));
END $f$;

CREATE FUNCTION public.request_interbranch_stock(p_source_branch_id uuid,p_item_id uuid,
  p_unit public.inventory_unit,p_quantity numeric,p_request_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_destination uuid; v_item record; v_base numeric; v_existing public.interbranch_stock_requests%ROWTYPE; v_result jsonb;
BEGIN
 v_destination:=public.current_branch_id();
 IF p_request_id IS NULL OR p_item_id IS NULL OR p_source_branch_id IS NULL OR
    NOT public.is_branch_admin_for(v_destination) THEN RAISE EXCEPTION 'Receiving Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_existing FROM public.interbranch_stock_requests WHERE id=p_request_id FOR UPDATE;
 IF FOUND THEN
   IF v_existing.requested_by IS DISTINCT FROM public.current_profile_id()
     OR v_existing.source_branch_id IS DISTINCT FROM p_source_branch_id
     OR v_existing.destination_branch_id IS DISTINCT FROM v_destination
     OR v_existing.inventory_item_id IS DISTINCT FROM p_item_id
     OR v_existing.selected_unit IS DISTINCT FROM p_unit
     OR v_existing.selected_quantity IS DISTINCT FROM p_quantity THEN
       RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
   SELECT result INTO v_result FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
   RETURN v_result;
 END IF;
 IF p_source_branch_id=v_destination OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=p_source_branch_id AND is_active)
    OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_destination AND is_active) THEN
   RAISE EXCEPTION 'Eligible distinct branches required' USING ERRCODE='22023'; END IF;
 IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0
    OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999 THEN
   RAISE EXCEPTION 'Positive whole selected-unit quantity required' USING ERRCODE='22023'; END IF;
 SELECT base_unit,reporting_unit,units_per_reporting_unit,is_active INTO v_item
   FROM public.swiftpress_transfer_lock_item(p_item_id);
 IF NOT FOUND OR NOT v_item.is_active THEN RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
 IF p_unit IS DISTINCT FROM COALESCE(v_item.reporting_unit,v_item.base_unit) THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 v_base:=p_quantity*CASE WHEN p_unit=v_item.base_unit THEN 1 ELSE v_item.units_per_reporting_unit END;
 IF v_base<>round(v_base,4) OR v_base>9999999999.9999 OR
   (v_item.base_unit NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Exact base-unit conversion required' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branch_inventory WHERE branch_id=v_destination AND inventory_item_id=p_item_id) THEN
   RAISE EXCEPTION 'Receiving branch balance required' USING ERRCODE='P0002'; END IF;
 INSERT INTO public.interbranch_stock_requests(id,source_branch_id,destination_branch_id,inventory_item_id,
   requested_by,selected_unit,selected_quantity,base_unit_snapshot,reporting_unit_snapshot,
   conversion_snapshot,requested_base)
 VALUES(p_request_id,p_source_branch_id,v_destination,p_item_id,public.current_profile_id(),
   p_unit,p_quantity,v_item.base_unit,v_item.reporting_unit,v_item.units_per_reporting_unit,v_base)
 ON CONFLICT(id) DO NOTHING;
 SELECT * INTO v_existing FROM public.interbranch_stock_requests WHERE id=p_request_id FOR UPDATE;
 IF v_existing.requested_by IS DISTINCT FROM public.current_profile_id()
   OR v_existing.source_branch_id IS DISTINCT FROM p_source_branch_id
   OR v_existing.destination_branch_id IS DISTINCT FROM v_destination
   OR v_existing.inventory_item_id IS DISTINCT FROM p_item_id
   OR v_existing.selected_unit IS DISTINCT FROM p_unit OR v_existing.selected_quantity IS DISTINCT FROM p_quantity
   OR v_existing.base_unit_snapshot IS DISTINCT FROM v_item.base_unit
   OR v_existing.reporting_unit_snapshot IS DISTINCT FROM v_item.reporting_unit
   OR v_existing.conversion_snapshot IS DISTINCT FROM v_item.units_per_reporting_unit THEN
   RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
 SELECT result INTO v_result FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
 IF FOUND THEN RETURN v_result; END IF;
 v_result:=jsonb_build_object('id',p_request_id,'status','requested','requested_base',v_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_request_id,p_request_id,'requested',public.current_profile_id(),v_base,v_result);
 RETURN v_result;
END $f$;

CREATE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid,p_action text,
 p_selected_quantity numeric,p_operation_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_base numeric; v_result jsonb; v_reason text;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>p_transfer_id OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
      OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
      OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity) THEN
      RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF p_action='approve' THEN
   IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
      OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
      OR p_selected_quantity>r.selected_quantity THEN RAISE EXCEPTION 'Invalid approval quantity' USING ERRCODE='22023'; END IF;
   v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END;
   IF v_base<>round(v_base,4) OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base))
      THEN RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
   IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
     OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
     OR NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE id=r.inventory_item_id AND is_active)
     THEN RAISE EXCEPTION 'Branch or item inactive' USING ERRCODE='P0002'; END IF;
   UPDATE public.interbranch_stock_requests SET approved_base=v_base,status='approved' WHERE id=r.id;
 ELSE
   IF p_selected_quantity IS NOT NULL THEN RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
 END IF;
 v_result:=jsonb_build_object('id',r.id,'status',CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END,
   'approved_base',v_base,'selected_quantity',p_selected_quantity);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END,
   public.current_profile_id(),v_base,v_reason,v_result);
 RETURN v_result;
END $f$;

CREATE FUNCTION public.cancel_interbranch_stock(p_transfer_id uuid,p_operation_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE; v_reason text; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_super_admin() AND NOT public.is_branch_admin_for(r.destination_branch_id) THEN
   RAISE EXCEPTION 'Cancellation not authorized' USING ERRCODE='42501'; END IF;
 v_reason:=nullif(btrim(p_reason),'');
 IF (public.is_super_admin() AND v_reason IS NULL) OR char_length(v_reason)>200 THEN
   RAISE EXCEPTION 'Cancellation reason required' USING ERRCODE='22023'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.event_type<>'cancelled' OR e.actor_id<>public.current_profile_id()
      OR e.reason IS DISTINCT FROM v_reason THEN RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status NOT IN ('requested','approved') THEN RAISE EXCEPTION 'Cancellation unavailable after dispatch' USING ERRCODE='PT409'; END IF;
 UPDATE public.interbranch_stock_requests SET status='cancelled',approved_base=0 WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','cancelled');
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,reason,result)
 VALUES(p_operation_id,r.id,'cancelled',public.current_profile_id(),v_reason,v_result);
 RETURN v_result;
END $f$;

CREATE FUNCTION public.dispatch_interbranch_stock(p_transfer_id uuid,p_operation_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_before numeric; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN RAISE EXCEPTION 'Source Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.event_type<>'dispatched' OR e.actor_id<>public.current_profile_id()
     THEN RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'approved' THEN RAISE EXCEPTION 'Approved request required' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active)
   THEN RAISE EXCEPTION 'Active branches and item required' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
   WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id FOR UPDATE;
 IF NOT FOUND OR v_before<r.approved_base THEN RAISE EXCEPTION 'Insufficient source stock' USING ERRCODE='22003'; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=v_before-r.approved_base
   WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
   quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-r.approved_base,v_before,v_before-r.approved_base,
   public.current_profile_id(),p_operation_id::text,'Interbranch dispatch',
   jsonb_build_object('transfer_id',r.id,'operation','dispatch','destination_branch_id',r.destination_branch_id));
 UPDATE public.interbranch_stock_requests SET dispatched_base=r.approved_base,status='dispatched' WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','dispatched','dispatched_base',r.approved_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_operation_id,r.id,'dispatched',public.current_profile_id(),r.approved_base,v_result);
 RETURN v_result;
END $f$;

CREATE FUNCTION public.receive_interbranch_stock(p_transfer_id uuid,p_operation_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_before numeric; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.destination_branch_id) THEN RAISE EXCEPTION 'Destination Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.event_type<>'received' OR e.actor_id<>public.current_profile_id()
     THEN RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'dispatched' OR r.in_transit_base<>r.dispatched_base THEN
   RAISE EXCEPTION 'Full ordinary receipt unavailable' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active)
   THEN RAISE EXCEPTION 'Active destination and item required' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
   WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id FOR UPDATE;
 IF NOT FOUND OR v_before+r.dispatched_base>9999999999.9999 THEN RAISE EXCEPTION 'Destination balance unavailable' USING ERRCODE='22003'; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=v_before+r.dispatched_base
   WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
   quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(r.destination_branch_id,r.inventory_item_id,'transfer_receipt',r.dispatched_base,v_before,v_before+r.dispatched_base,
   public.current_profile_id(),p_operation_id::text,'Full interbranch receipt',
   jsonb_build_object('transfer_id',r.id,'operation','full_receipt','source_branch_id',r.source_branch_id));
 UPDATE public.interbranch_stock_requests SET received_base=r.dispatched_base,status='settled' WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','settled','received_base',r.dispatched_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_operation_id,r.id,'received',public.current_profile_id(),r.dispatched_base,v_result);
 RETURN v_result;
END $f$;

CREATE FUNCTION public.settle_interbranch_stock_exception(p_transfer_id uuid,p_action text,
 p_quantity_base numeric,p_operation_id uuid,p_reason text,p_evidence_reference text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_event text; v_branch uuid; v_type public.inventory_transaction_type; v_before numeric;
 v_result jsonb; v_reason text; v_evidence text;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('note','writeoff','return','receive') THEN
   RAISE EXCEPTION 'Invalid exception action' USING ERRCODE='22023'; END IF;
 v_reason:=nullif(btrim(p_reason),''); v_evidence:=nullif(btrim(p_evidence_reference),'');
 IF v_reason IS NULL OR char_length(v_reason)>200 OR char_length(v_evidence)>200
   OR (p_action IN ('return','receive') AND v_evidence IS NULL) THEN
   RAISE EXCEPTION 'Reason and verified physical evidence required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
     OR e.evidence_reference IS DISTINCT FROM v_evidence OR e.result->>'action' IS DISTINCT FROM p_action
     OR (e.result->>'quantity_base')::numeric IS DISTINCT FROM p_quantity_base THEN
       RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'dispatched' THEN RAISE EXCEPTION 'Dispatched transfer required' USING ERRCODE='PT409'; END IF;
 IF p_action='note' THEN
   IF p_quantity_base IS NOT NULL THEN RAISE EXCEPTION 'Note has no settlement quantity' USING ERRCODE='22023'; END IF;
   v_event:='exception_noted';
 ELSE
   IF p_quantity_base IS NULL OR p_quantity_base::text IN ('NaN','Infinity','-Infinity')
     OR p_quantity_base<=0 OR p_quantity_base<>round(p_quantity_base,4)
     OR p_quantity_base>r.in_transit_base
     OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND p_quantity_base<>trunc(p_quantity_base))
     THEN RAISE EXCEPTION 'Exact available in-transit quantity required' USING ERRCODE='22023'; END IF;
   IF p_action='return' THEN
     v_branch:=r.source_branch_id; v_type:='transfer_return'; v_event:='returned';
   ELSIF p_action='receive' THEN
     v_branch:=r.destination_branch_id; v_type:='transfer_receipt'; v_event:='exception_received';
   ELSE v_event:='written_off'; END IF;
   IF v_branch IS NOT NULL THEN
     IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active)
       OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active) THEN
       IF p_action='receive' THEN RAISE EXCEPTION 'Ineligible destination; stock remains in transit' USING ERRCODE='P0002'; END IF;
       v_event:='return_blocked'; v_branch:=NULL;
     END IF;
   END IF;
 END IF;
 IF v_branch IS NOT NULL THEN
   SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
     WHERE branch_id=v_branch AND inventory_item_id=r.inventory_item_id FOR UPDATE;
   IF NOT FOUND OR v_before+p_quantity_base>9999999999.9999 THEN
     IF p_action='receive' THEN RAISE EXCEPTION 'Destination balance unavailable' USING ERRCODE='22003'; END IF;
     v_event:='return_blocked'; v_branch:=NULL;
   END IF;
 END IF;
 IF v_branch IS NOT NULL THEN
   UPDATE public.branch_inventory SET quantity_on_hand=v_before+p_quantity_base
     WHERE branch_id=v_branch AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
     quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(v_branch,r.inventory_item_id,v_type,p_quantity_base,v_before,v_before+p_quantity_base,
     public.current_profile_id(),p_operation_id::text,v_reason,
     jsonb_build_object('transfer_id',r.id,'operation',p_action,'evidence_reference',v_evidence));
 END IF;
 IF v_event='returned' THEN
   UPDATE public.interbranch_stock_requests SET returned_base=returned_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 ELSIF v_event='exception_received' THEN
   UPDATE public.interbranch_stock_requests SET received_base=received_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 ELSIF v_event='written_off' THEN
   UPDATE public.interbranch_stock_requests SET written_off_base=written_off_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 END IF;
 v_result:=jsonb_build_object('id',r.id,'action',p_action,'event',v_event,
   'quantity_base',p_quantity_base,'status',CASE WHEN v_event IN ('returned','exception_received','written_off')
     AND r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END,
   'in_transit_base',CASE WHEN v_event IN ('returned','exception_received','written_off')
     THEN r.in_transit_base-p_quantity_base ELSE r.in_transit_base END);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,
   reason,evidence_reference,result)
 VALUES(p_operation_id,r.id,v_event,public.current_profile_id(),
   CASE WHEN v_event IN ('returned','exception_received','written_off') THEN p_quantity_base ELSE 0 END,
   v_reason,v_evidence,v_result);
 RETURN v_result;
END $f$;

REVOKE ALL ON FUNCTION public.get_interbranch_stock_requests(),public.get_interbranch_stock_catalog(),
 public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid),
 public.decide_interbranch_stock(uuid,text,numeric,uuid,text),
 public.cancel_interbranch_stock(uuid,uuid,text),
 public.dispatch_interbranch_stock(uuid,uuid),
 public.receive_interbranch_stock(uuid,uuid),
 public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_interbranch_stock_requests(),public.get_interbranch_stock_catalog(),
 public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid),
 public.decide_interbranch_stock(uuid,text,numeric,uuid,text),
 public.cancel_interbranch_stock(uuid,uuid,text),
 public.dispatch_interbranch_stock(uuid,uuid),
 public.receive_interbranch_stock(uuid,uuid),
 public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres;

-- Keep the existing Branch Admin movement reader able to identify Super Admin
-- return and exception-receipt rows without changing its response shape.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
DO $replace$
DECLARE v_definition text; v_old text; v_new text;
BEGIN
 SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_definition FROM pg_catalog.pg_proc p
 WHERE p.oid='public.get_branch_inventory_transactions(integer)'::pg_catalog.regprocedure
   AND p.prosecdef AND pg_catalog.pg_get_userbyid(p.proowner)='swiftpress_function_owner';
 v_old:='WHEN page_record.transaction_type = ''system_adjustment''::public.inventory_transaction_type THEN ''System''';
 v_new:=v_old || E'\n' ||
   '          WHEN page_record.transaction_type = ''transfer_return''::public.inventory_transaction_type THEN ''Super Admin''' || E'\n' ||
   '          WHEN page_record.transaction_type = ''transfer_receipt''::public.inventory_transaction_type' || E'\n' ||
   '            AND page_record.reason <> ''Full interbranch receipt'' THEN ''Super Admin''';
 IF pg_catalog.length(v_definition)-pg_catalog.length(pg_catalog.replace(v_definition,v_old,''))<>pg_catalog.length(v_old)
 THEN RAISE EXCEPTION 'Unexpected branch inventory reader definition' USING ERRCODE='55000'; END IF;
 EXECUTE 'SET ROLE swiftpress_function_owner';
 EXECUTE pg_catalog.replace(v_definition,v_old,v_new);
 EXECUTE 'RESET ROLE';
END $replace$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- Keep transfer movements visible in the existing inventory reports. These
-- columns are appended, so existing view consumers retain their column order.
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE VIEW public.vw_inventory_movement AS
SELECT t.branch_id, t.inventory_item_id, i.code AS item_code, i.display_name AS item_display_name,
  i.category, i.base_unit::text AS base_unit, i.reporting_unit::text AS reporting_unit,
  i.units_per_reporting_unit, (pg_catalog.timezone('Asia/Manila',t.created_at))::date AS activity_date,
  COALESCE(pg_catalog.sum(t.quantity_delta) FILTER (WHERE t.transaction_type='manual_restock'),0::numeric)::numeric(14,4) AS manual_restock,
  COALESCE(pg_catalog.sum(t.quantity_delta) FILTER (WHERE t.transaction_type='manual_adjustment'),0::numeric)::numeric(14,4) AS manual_adjustment,
  COALESCE(pg_catalog.sum(-t.quantity_delta) FILTER (WHERE t.transaction_type='automatic_deduction'),0::numeric)::numeric(14,4) AS automatic_consumption,
  pg_catalog.sum(t.quantity_delta)::numeric(14,4) AS net_movement,
  pg_catalog.count(*)::bigint AS transaction_count,
  COALESCE(pg_catalog.sum(t.quantity_delta) FILTER (WHERE t.transaction_type='system_adjustment'),0::numeric)::numeric(14,4) AS system_adjustment,
  COALESCE(pg_catalog.sum(-t.quantity_delta) FILTER (WHERE t.transaction_type='transfer_dispatch'),0::numeric)::numeric(14,4) AS transfer_dispatch,
  COALESCE(pg_catalog.sum(t.quantity_delta) FILTER (WHERE t.transaction_type='transfer_receipt'),0::numeric)::numeric(14,4) AS transfer_receipt,
  COALESCE(pg_catalog.sum(t.quantity_delta) FILTER (WHERE t.transaction_type='transfer_return'),0::numeric)::numeric(14,4) AS transfer_return
FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id
GROUP BY t.branch_id,t.inventory_item_id,i.code,i.display_name,i.category,i.base_unit,i.reporting_unit,
  i.units_per_reporting_unit,activity_date;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

-- Guarded source substitutions retain every existing report calculation and
-- append only the three transfer classifications to resource_utilization.
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_super_admin_reporting_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_reporting_owner;
DO $report$
DECLARE v_oid oid; v_def text; v_old text; v_new text; v_signature text; v_owner text;
BEGIN
 FOREACH v_signature IN ARRAY ARRAY['public.get_branch_admin_reports(date,date)',
   'public.get_super_admin_reports(uuid,date,date)'] LOOP
   v_oid:=v_signature::pg_catalog.regprocedure;
   v_owner:=CASE WHEN v_signature LIKE '%get_branch_admin_reports%' THEN 'swiftpress_registered_order_owner'
     ELSE 'swiftpress_super_admin_reporting_owner' END;
   SELECT pg_catalog.pg_get_functiondef(p.oid) INTO STRICT v_def FROM pg_catalog.pg_proc p
   WHERE p.oid=v_oid AND p.prosecdef AND pg_catalog.pg_get_userbyid(p.proowner)=v_owner;
   IF v_signature LIKE '%get_branch_admin_reports%' THEN
     v_old:='''system_adjustment'', system_adjustment,';
     v_new:=v_old || ' ''transfer_dispatch'', transfer_dispatch, ''transfer_receipt'', transfer_receipt, ''transfer_return'', transfer_return,';
     IF pg_catalog.length(v_def)-pg_catalog.length(pg_catalog.replace(v_def,v_old,''))<>pg_catalog.length(v_old)
       THEN RAISE EXCEPTION 'Unexpected Branch Admin report projection' USING ERRCODE='55000'; END IF;
     v_def:=pg_catalog.replace(v_def,v_old,v_new);
     v_old:='pg_catalog.sum(system_adjustment)::numeric(14,4) AS system_adjustment,';
     v_new:=v_old || E'\n      pg_catalog.sum(transfer_dispatch)::numeric(14,4) AS transfer_dispatch,\n      pg_catalog.sum(transfer_receipt)::numeric(14,4) AS transfer_receipt,\n      pg_catalog.sum(transfer_return)::numeric(14,4) AS transfer_return,';
   ELSE
     v_old:='''system_adjustment'',m.system_adjustment,';
     v_new:=v_old || '''transfer_dispatch'',m.transfer_dispatch,''transfer_receipt'',m.transfer_receipt,''transfer_return'',m.transfer_return,';
     IF pg_catalog.length(v_def)-pg_catalog.length(pg_catalog.replace(v_def,v_old,''))<>pg_catalog.length(v_old)
       THEN RAISE EXCEPTION 'Unexpected Super Admin report projection' USING ERRCODE='55000'; END IF;
     v_def:=pg_catalog.replace(v_def,v_old,v_new);
     v_old:='sum(system_adjustment)::numeric(14,4) system_adjustment,';
     v_new:=v_old || 'sum(transfer_dispatch)::numeric(14,4) transfer_dispatch,sum(transfer_receipt)::numeric(14,4) transfer_receipt,sum(transfer_return)::numeric(14,4) transfer_return,';
   END IF;
   IF pg_catalog.length(v_def)-pg_catalog.length(pg_catalog.replace(v_def,v_old,''))<>pg_catalog.length(v_old)
     THEN RAISE EXCEPTION 'Unexpected report aggregate' USING ERRCODE='55000'; END IF;
   v_def:=pg_catalog.replace(v_def,v_old,v_new);
   EXECUTE pg_catalog.format('SET ROLE %I',v_owner);
   EXECUTE v_def;
   EXECUTE 'RESET ROLE';
 END LOOP;
END $report$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_reporting_owner;
REVOKE swiftpress_super_admin_reporting_owner FROM postgres;

COMMIT;
