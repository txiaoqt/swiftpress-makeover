-- Correction #2 candidate, canonical additive migration (20261201182000).
-- Exact previously PostgreSQL-executed review draft: no behavioral SQL changes.
-- Requires Architecture approval, protected ACL review and full regression closure BEFORE hosted application.
-- Protected source-manifest and separate destination physical receipt proof.
-- This script MUST NOT be applied to hosted production without disposable QA.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='90s';

DO $guard$
BEGIN
 IF current_user <> 'postgres'
 OR to_regprocedure('public.decide_interbranch_stock(uuid,text,numeric,uuid,text)') IS NULL
 OR to_regprocedure('public.is_branch_admin_for(uuid)') IS NULL
 OR to_regrole('swiftpress_super_admin_inventory_owner') IS NULL
 OR to_regrole('swiftpress_transfer_owner') IS NULL
 OR to_regrole('swiftpress_function_owner') IS NULL
 OR to_regclass('swiftpress_inventory_packages.batches') IS NULL
 OR to_regclass('swiftpress_inventory_packages.reconciliations') IS NULL
 OR to_regclass('public.interbranch_stock_requests') IS NULL
 OR to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL
 THEN RAISE EXCEPTION 'Protected package provenance prerequisite mismatch; stop' USING ERRCODE='55000'; END IF;
END $guard$;

-- The new owner cannot log in. Expose only branch-scoped request read needed
-- by the protected RPC; no direct browser table privileges are introduced.
GRANT SELECT ON TABLE public.interbranch_stock_requests TO swiftpress_super_admin_inventory_owner;

GRANT swiftpress_function_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_branch_admin_for(uuid)
 TO swiftpress_super_admin_inventory_owner;
GRANT EXECUTE ON FUNCTION public.current_branch_id()
 TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

CREATE POLICY interbranch_package_provenance_owner_read
 ON public.interbranch_stock_requests FOR SELECT TO swiftpress_super_admin_inventory_owner
 USING (public.is_branch_admin_for(source_branch_id)
     OR public.is_branch_admin_for(destination_branch_id));

GRANT swiftpress_transfer_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
GRANT EXECUTE ON FUNCTION public.decide_interbranch_stock(uuid,text,numeric,uuid,text)
 TO swiftpress_super_admin_inventory_owner;
RESET ROLE;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

-- FK to the existing transfer identity, without its UPDATE permission.
-- Narrow foreign-key DDL permissions are needed only to create the
-- protected, provenance-only table. Revoke after CREATE TABLE.
GRANT REFERENCES (id) ON TABLE public.interbranch_stock_requests
 TO swiftpress_super_admin_inventory_owner;
GRANT REFERENCES (id) ON TABLE public.branches
 TO swiftpress_super_admin_inventory_owner;
GRANT REFERENCES (id) ON TABLE public.inventory_items
 TO swiftpress_super_admin_inventory_owner;
GRANT REFERENCES (id) ON TABLE public.profiles
 TO swiftpress_super_admin_inventory_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
GRANT swiftpress_super_admin_inventory_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;

CREATE TABLE swiftpress_inventory_packages.transfer_provenance(
 transfer_id uuid PRIMARY KEY REFERENCES public.interbranch_stock_requests(id),
 decision_operation_id uuid NOT NULL UNIQUE,
 approval_actor uuid NOT NULL REFERENCES public.profiles(id),
 source_branch_id uuid NOT NULL REFERENCES public.branches(id),
 destination_branch_id uuid NOT NULL REFERENCES public.branches(id),
 item_id uuid NOT NULL REFERENCES public.inventory_items(id),
 approved_base numeric(14,4) NOT NULL CHECK(approved_base>0),
 raw_source_selection jsonb NOT NULL,
 source_scope_version bigint NOT NULL,
 incoming_packages jsonb NOT NULL,
 source_remainder jsonb NOT NULL,
 destination_prior jsonb NOT NULL,
 destination_prior_verified boolean NOT NULL,
 destination_scope_version bigint NOT NULL,
 destination_expected_balance numeric(14,4) NOT NULL,
 approval_result jsonb NOT NULL,
 received_operation_id uuid UNIQUE,
 received_actor uuid REFERENCES public.profiles(id),
 received_packages jsonb,
 receipt_status text NOT NULL DEFAULT 'awaiting_receipt'
   CHECK(receipt_status IN('awaiting_receipt','verified','recorded_unverified','discrepancy_reported')),
 discrepancy_operation_id uuid UNIQUE,
 discrepancy_actor uuid REFERENCES public.profiles(id),
 discrepancy_packages jsonb,
 discrepancy_reason text,
 discrepancy_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 received_at timestamptz,
 CHECK(source_branch_id<>destination_branch_id),
 CHECK(received_operation_id IS NULL OR received_actor IS NOT NULL)
);
ALTER TABLE swiftpress_inventory_packages.transfer_provenance ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swiftpress_inventory_packages.transfer_provenance
 FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX transfer_provenance_receipt_queue
 ON swiftpress_inventory_packages.transfer_provenance(destination_branch_id,receipt_status,created_at)
 WHERE receipt_status='awaiting_receipt';

-- Private transaction-scoped authority. No browser writes or direct grants.
CREATE TABLE swiftpress_inventory_packages.transfer_decision_authority(
 transfer_id uuid PRIMARY KEY,
 operation_id uuid NOT NULL,
 actor_id uuid NOT NULL,
 transaction_id bigint NOT NULL
);
ALTER TABLE swiftpress_inventory_packages.transfer_decision_authority ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swiftpress_inventory_packages.transfer_decision_authority
 FROM PUBLIC,anon,authenticated,service_role;
CREATE POLICY transfer_owner_read_authority
 ON swiftpress_inventory_packages.transfer_decision_authority
 FOR SELECT TO swiftpress_transfer_owner USING(true);
GRANT SELECT ON TABLE swiftpress_inventory_packages.transfer_decision_authority
 TO swiftpress_transfer_owner;
GRANT USAGE ON SCHEMA swiftpress_inventory_packages TO swiftpress_transfer_owner;
GRANT EXECUTE ON FUNCTION swiftpress_inventory_packages.supports(uuid),
 swiftpress_inventory_packages.photo_supports(uuid) TO swiftpress_transfer_owner;

RESET ROLE;
REVOKE REFERENCES (id) ON TABLE public.interbranch_stock_requests
 FROM swiftpress_super_admin_inventory_owner;
REVOKE REFERENCES (id) ON TABLE public.branches
 FROM swiftpress_super_admin_inventory_owner;
REVOKE REFERENCES (id) ON TABLE public.inventory_items
 FROM swiftpress_super_admin_inventory_owner;
REVOKE REFERENCES (id) ON TABLE public.profiles
 FROM swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;

-- The same protected owner as the existing physical reconciliations performs
-- both steps. Legacy atomic-v1 remains available, conservatively Unverified.
CREATE FUNCTION public.approve_interbranch_stock_with_packages(
 p_transfer uuid,p_selected numeric,p_operation uuid,p_reason text,p_selection jsonb,
 p_expected_source_version bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $approve$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 old_src swiftpress_inventory_packages.scopes%ROWTYPE;
 old_dst swiftpress_inventory_packages.scopes%ROWTYPE;
 now_src swiftpress_inventory_packages.scopes%ROWTYPE;
 now_dst swiftpress_inventory_packages.scopes%ROWTYPE;
 previous swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
 b swiftpress_inventory_packages.batches%ROWTYPE;
 entry jsonb; selected jsonb;
 v_seen bigint[]:=ARRAY[]::bigint[];
 v_incoming jsonb:='[]'::jsonb;v_remain jsonb:='[]'::jsonb;v_dest jsonb:='[]'::jsonb;
 v_requested_base numeric;v_selected_unopened bigint;v_selected_opened numeric;
 v_source_batch_sum numeric:=0;v_manifest_total numeric:=0;v_dest_sum numeric:=0;
 v_src_after numeric;v_destination_after numeric;v_result jsonb;
 v_source_ok boolean:=false;v_dest_ok boolean:=false;v_count integer:=0;
 v_unit public.inventory_unit;
BEGIN
 IF p_transfer IS NULL OR p_operation IS NULL OR p_selected IS NULL
 OR p_expected_source_version IS NULL OR p_expected_source_version<0
 OR p_selected<=0 OR p_selected<>trunc(p_selected)
 OR p_selection IS NULL OR jsonb_typeof(p_selection)<>'array'
 OR jsonb_array_length(p_selection)<1 OR jsonb_array_length(p_selection)>100
 THEN RAISE EXCEPTION 'Exact physical manifest required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
   RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 SELECT * INTO previous FROM swiftpress_inventory_packages.transfer_provenance
  WHERE transfer_id=p_transfer;
 IF FOUND THEN
  IF previous.decision_operation_id IS DISTINCT FROM p_operation
   OR previous.raw_source_selection IS DISTINCT FROM p_selection
   OR previous.source_scope_version IS DISTINCT FROM p_expected_source_version
   OR previous.approval_actor IS DISTINCT FROM public.current_profile_id()
   OR (previous.approval_result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected
   OR (previous.approval_result->>'requested_reason') IS DISTINCT FROM coalesce(nullif(btrim(p_reason),''),'')
  THEN RAISE EXCEPTION 'Transfer evidence replay differs' USING ERRCODE='23505'; END IF;
  RETURN previous.approval_result;
 END IF;
 IF r.status<>'requested' OR r.selected_quantity IS DISTINCT FROM p_selected THEN
  RAISE EXCEPTION 'Requested transfer changed' USING ERRCODE='PT409'; END IF;
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
  OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id)
  OR r.reporting_unit_snapshot IS NULL OR r.reporting_unit_snapshot=r.base_unit_snapshot
 THEN RAISE EXCEPTION 'Physical package transfer unsupported for this item' USING ERRCODE='22023'; END IF;
 v_requested_base:=r.requested_base;
 v_unit:=r.reporting_unit_snapshot;
 IF v_requested_base<=0 OR v_requested_base>9999999999.9999 THEN
   RAISE EXCEPTION 'Invalid requested base quantity' USING ERRCODE='22023'; END IF;

 -- The legacy writer locks and validates item/branch balances before altering
 -- the ledger. An intervening writer changes scope version and makes this
 -- entire call fail + roll back, so snapshot reads do not certify stale stock.
 SELECT * INTO old_src FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF NOT FOUND OR NOT old_src.verified OR old_src.version IS DISTINCT FROM p_expected_source_version THEN
  RAISE EXCEPTION 'Source packages require physical verification first' USING ERRCODE='PT409'; END IF;
 SELECT * INTO old_dst FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.destination_branch_id AND item_id=r.inventory_item_id;
 v_dest_ok:=FOUND AND old_dst.verified;
 IF v_dest_ok THEN
  FOR b IN SELECT * FROM swiftpress_inventory_packages.batches
   WHERE branch_id=r.destination_branch_id AND item_id=r.inventory_item_id
     AND epoch=old_dst.epoch ORDER BY id LOOP
   v_dest_sum:=v_dest_sum+coalesce(b.unopened*b.original_capacity,0)+b.active_remaining;
   IF b.unopened>0 THEN
    v_dest:=v_dest||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',b.original_capacity,'count',b.unopened,'unopened',true,'unit',b.package_unit));
   END IF;
   IF b.active_remaining>0 THEN
    v_dest:=v_dest||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',b.active_remaining,'count',1,'unopened',false,'unit',b.package_unit));
   END IF;
  END LOOP;
  IF v_dest_sum IS DISTINCT FROM old_dst.base_balance THEN
    RAISE EXCEPTION 'Destination trusted package scope mismatch' USING ERRCODE='PT409'; END IF;
 END IF;

 -- Validate each operator-selected physical source batch (no FIFO guesses).
 FOR entry IN SELECT value FROM jsonb_array_elements(p_selection) LOOP
  IF jsonb_typeof(entry)<>'object' OR NOT entry ?& ARRAY['batch_id','unopened','opened_base']
    OR entry-'batch_id'-'unopened'-'opened_base'<>'{}'::jsonb
    OR jsonb_typeof(entry->'batch_id')<>'string'
    OR jsonb_typeof(entry->'unopened')<>'string'
    OR jsonb_typeof(entry->'opened_base')<>'string'
  THEN RAISE EXCEPTION 'Malformed physical batch selection' USING ERRCODE='22023'; END IF;
  IF (entry->>'batch_id') !~ '^[1-9][0-9]{0,17}$'
    OR (entry->>'unopened') !~ '^(0|[1-9][0-9]{0,9})$'
    OR (entry->>'opened_base') !~ '^(0|[1-9][0-9]{0,9})(\.[0-9]{1,4})?$'
  THEN RAISE EXCEPTION 'Invalid physical batch magnitude' USING ERRCODE='22023'; END IF;
  IF (entry->>'batch_id')::bigint=ANY(v_seen) THEN
    RAISE EXCEPTION 'Repeated physical batch selection' USING ERRCODE='22023'; END IF;
  v_seen:=array_append(v_seen,(entry->>'batch_id')::bigint);
  SELECT * INTO b FROM swiftpress_inventory_packages.batches
   WHERE id=(entry->>'batch_id')::bigint AND branch_id=r.source_branch_id
    AND item_id=r.inventory_item_id AND epoch=old_src.epoch;
  IF NOT FOUND OR b.unopened<(entry->>'unopened')::bigint
    OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND
      (entry->>'opened_base')::numeric<>trunc((entry->>'opened_base')::numeric))
    OR b.active_remaining<(entry->>'opened_base')::numeric
    OR ((entry->>'unopened')::bigint=0 AND (entry->>'opened_base')::numeric=0)
  THEN RAISE EXCEPTION 'Selected physical package unavailable' USING ERRCODE='PT409'; END IF;
  v_manifest_total:=v_manifest_total+(entry->>'unopened')::bigint*b.original_capacity
   +(entry->>'opened_base')::numeric;
  IF (entry->>'unopened')::bigint>0 THEN
   v_incoming:=v_incoming||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',b.original_capacity,'count',(entry->>'unopened')::bigint,'unopened',true,'unit',b.package_unit));
  END IF;
  IF (entry->>'opened_base')::numeric>0 THEN
   v_incoming:=v_incoming||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',(entry->>'opened_base')::numeric,'count',1,'unopened',false,'unit',b.package_unit));
  END IF;
 END LOOP;
 IF v_manifest_total IS DISTINCT FROM v_requested_base THEN
   RAISE EXCEPTION 'Actual physical manifest must equal requested Base stock' USING ERRCODE='22023'; END IF;

 -- Reconstruct remaining trusted groups, preserving original physical
 -- capacity from each batch; old package history is left immutable.
 FOR b IN SELECT * FROM swiftpress_inventory_packages.batches
    WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id
      AND epoch=old_src.epoch ORDER BY id LOOP
  v_source_batch_sum:=v_source_batch_sum+coalesce(b.unopened*b.original_capacity,0)+b.active_remaining;
  SELECT value INTO selected FROM jsonb_array_elements(p_selection)
    WHERE (value->>'batch_id')::bigint=b.id;
  v_selected_unopened:=coalesce((selected->>'unopened')::bigint,0);
  v_selected_opened:=coalesce((selected->>'opened_base')::numeric,0);
  IF b.unopened-v_selected_unopened>0 THEN
   v_remain:=v_remain||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',b.original_capacity,'count',b.unopened-v_selected_unopened,'unopened',true,'unit',b.package_unit));
  END IF;
  IF b.active_remaining-v_selected_opened>0 THEN
   v_remain:=v_remain||jsonb_build_array(jsonb_build_object('capacity',b.original_capacity,
      'remaining',b.active_remaining-v_selected_opened,'count',1,'unopened',false,'unit',b.package_unit));
  END IF;
 END LOOP;
 IF v_source_batch_sum IS DISTINCT FROM old_src.base_balance
 OR jsonb_array_length(v_remain)>100 OR jsonb_array_length(v_dest)>100
 THEN RAISE EXCEPTION 'Existing physical package ledger cannot be trusted' USING ERRCODE='PT409'; END IF;
 v_src_after:=old_src.base_balance-v_requested_base;
 IF v_src_after<0 THEN RAISE EXCEPTION 'Source physical stock insufficient' USING ERRCODE='PT409'; END IF;

 -- Unmodified authoritative atomic-v1 RPC writes both ledger movements,
 -- produces notifications and enforces the source reserve.
 -- Only the verified manifest RPC provides this private transaction authority.
 INSERT INTO swiftpress_inventory_packages.transfer_decision_authority(
   transfer_id,operation_id,actor_id,transaction_id)
 VALUES(p_transfer,p_operation,public.current_profile_id(),pg_catalog.txid_current());
 v_result:=public.decide_interbranch_stock(p_transfer,'approve',p_selected,p_operation,p_reason);
 DELETE FROM swiftpress_inventory_packages.transfer_decision_authority
  WHERE transfer_id=p_transfer AND operation_id=p_operation
    AND actor_id=public.current_profile_id() AND transaction_id=pg_catalog.txid_current();
 IF v_result->>'status'<>'settled' THEN RETURN v_result; END IF;
 SELECT * INTO now_src FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id FOR UPDATE;
 SELECT * INTO now_dst FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.destination_branch_id AND item_id=r.inventory_item_id FOR UPDATE;
 v_destination_after:=coalesce(old_dst.base_balance,0)+v_requested_base;
 IF now_src.version IS DISTINCT FROM old_src.version+1
 OR now_src.base_balance IS DISTINCT FROM v_src_after
 OR now_dst.base_balance IS DISTINCT FROM v_destination_after
 OR (old_dst.version IS NOT NULL AND now_dst.version IS DISTINCT FROM old_dst.version+1)
 THEN RAISE EXCEPTION 'Concurrent package inventory movement; retry' USING ERRCODE='PT409'; END IF;

 -- Old source ledgers remain as historical epochs; the new verified epoch
 -- reflects only packages that remain after the attested actual dispatch.
 IF v_src_after>0 THEN
  INSERT INTO swiftpress_inventory_packages.reconciliations(id,branch_id,item_id,
    expected_version,payload,evidence,actor)
   VALUES(p_operation,r.source_branch_id,r.inventory_item_id,now_src.version,
    jsonb_build_object('balance',v_src_after,'packages',v_remain),
    'Verified physical dispatch from transfer '||p_transfer::text,public.current_profile_id());
  FOR entry IN SELECT value FROM jsonb_array_elements(v_remain) LOOP
   INSERT INTO swiftpress_inventory_packages.batches(branch_id,item_id,epoch,package_unit,
    original_capacity,original_count,unopened,active_remaining,reconciliation_id)
   VALUES(r.source_branch_id,r.inventory_item_id,now_src.epoch+1,
    (entry->>'unit')::public.inventory_unit,(entry->>'capacity')::numeric,
    (entry->>'count')::bigint,
    CASE WHEN (entry->>'unopened')::boolean THEN (entry->>'count')::bigint ELSE 0 END,
    CASE WHEN (entry->>'unopened')::boolean THEN 0 ELSE (entry->>'remaining')::numeric END,
    p_operation);
  END LOOP;
  UPDATE swiftpress_inventory_packages.scopes
   SET epoch=now_src.epoch+1,verified=true,version=version+1
   WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 END IF;
 INSERT INTO swiftpress_inventory_packages.transfer_provenance(
  transfer_id,decision_operation_id,approval_actor,source_branch_id,destination_branch_id,
  item_id,approved_base,raw_source_selection,source_scope_version,incoming_packages,source_remainder,
  destination_prior,destination_prior_verified,destination_scope_version,
  destination_expected_balance,approval_result)
 VALUES(p_transfer,p_operation,public.current_profile_id(),r.source_branch_id,r.destination_branch_id,
  r.inventory_item_id,v_requested_base,p_selection,old_src.version,v_incoming,v_remain,
  v_dest,v_dest_ok,now_dst.version,now_dst.base_balance,
  v_result||jsonb_build_object('package_receipt_pending',true,
   'requested_reason',coalesce(nullif(btrim(p_reason),''),'')));
 RETURN v_result||jsonb_build_object('package_receipt_pending',true,
   'requested_reason',coalesce(nullif(btrim(p_reason),''),''));
END $approve$;

-- The receiver must attest exact physical packages. Legacy atomic-v1 already
-- credited destination stock; this operation must never transfer stock twice.
CREATE FUNCTION public.confirm_interbranch_package_receipt(
 p_transfer uuid,p_operation uuid,p_received jsonb,p_expected_version bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $receipt$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 e jsonb; v_groups jsonb; v_total numeric:=0;v_outcome text;
BEGIN
 IF p_transfer IS NULL OR p_operation IS NULL OR p_expected_version IS NULL
  OR jsonb_typeof(p_received)<>'array' THEN
  RAISE EXCEPTION 'Physical receipt evidence required' USING ERRCODE='22023'; END IF;
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance
  WHERE transfer_id=p_transfer FOR UPDATE;
 IF NOT FOUND OR NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Authorized receiving branch required' USING ERRCODE='42501'; END IF;
 IF t.receipt_status<>'awaiting_receipt' THEN
  IF t.received_operation_id IS DISTINCT FROM p_operation
   OR t.received_actor IS DISTINCT FROM public.current_profile_id()
   OR t.received_packages IS DISTINCT FROM p_received
   OR p_expected_version IS DISTINCT FROM t.destination_scope_version
  THEN RAISE EXCEPTION 'Physical receipt already confirmed by another operation' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('id',p_transfer,'receipt_status',t.receipt_status,
    'already_applied',true);
 END IF;
 IF p_received IS DISTINCT FROM t.incoming_packages THEN
   RAISE EXCEPTION 'Physical receipt differs from source manifest; escalate discrepancy' USING ERRCODE='PT409'; END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=t.destination_branch_id AND item_id=t.item_id FOR UPDATE;
 IF NOT FOUND OR s.version IS DISTINCT FROM t.destination_scope_version
  OR p_expected_version IS DISTINCT FROM t.destination_scope_version
  OR s.base_balance IS DISTINCT FROM t.destination_expected_balance
 THEN RAISE EXCEPTION 'Receiving inventory changed; physical reconciliation required' USING ERRCODE='PT409'; END IF;
 IF t.destination_prior_verified THEN
  v_groups:=t.destination_prior||t.incoming_packages;
  IF jsonb_array_length(v_groups)>100 THEN
   RAISE EXCEPTION 'Package groups exceed verified reconciliation bound' USING ERRCODE='PT409'; END IF;
  FOR e IN SELECT value FROM jsonb_array_elements(v_groups) LOOP
   v_total:=v_total+(e->>'count')::numeric*(e->>'remaining')::numeric;
  END LOOP;
  IF v_total IS DISTINCT FROM s.base_balance THEN
   RAISE EXCEPTION 'Received packages do not reconcile to recorded balance' USING ERRCODE='PT409'; END IF;
  INSERT INTO swiftpress_inventory_packages.reconciliations(id,branch_id,item_id,
   expected_version,payload,evidence,actor)
  VALUES(p_operation,t.destination_branch_id,t.item_id,s.version,
   jsonb_build_object('balance',s.base_balance,'packages',v_groups),
   'Verified physical receipt from transfer '||p_transfer::text,public.current_profile_id());
  FOR e IN SELECT value FROM jsonb_array_elements(v_groups) LOOP
   INSERT INTO swiftpress_inventory_packages.batches(branch_id,item_id,epoch,package_unit,
    original_capacity,original_count,unopened,active_remaining,reconciliation_id)
   VALUES(t.destination_branch_id,t.item_id,s.epoch+1,(e->>'unit')::public.inventory_unit,
    (e->>'capacity')::numeric,(e->>'count')::bigint,
    CASE WHEN (e->>'unopened')::boolean THEN (e->>'count')::bigint ELSE 0 END,
    CASE WHEN (e->>'unopened')::boolean THEN 0 ELSE (e->>'remaining')::numeric END,
    p_operation);
  END LOOP;
  UPDATE swiftpress_inventory_packages.scopes SET epoch=s.epoch+1,verified=true,
    version=version+1 WHERE branch_id=t.destination_branch_id AND item_id=t.item_id;
  v_outcome:='verified';
 ELSE
  -- An unverified starting balance cannot be certified from an incoming
  -- shipment alone, even if that shipment's physical contents are confirmed.
  v_outcome:='recorded_unverified';
 END IF;
 UPDATE swiftpress_inventory_packages.transfer_provenance
 SET received_operation_id=p_operation,received_actor=public.current_profile_id(),
     received_packages=p_received,receipt_status=v_outcome,received_at=clock_timestamp()
 WHERE transfer_id=p_transfer;
 RETURN jsonb_build_object('id',p_transfer,'receipt_status',v_outcome,'already_applied',false);
END $receipt$;

-- Durable observed-package discrepancy. This reports physical facts but cannot
-- change a stock ledger, package batches, or Verified status. Super Admin must
-- separately resolve physical and accounting exceptions with authorized evidence.
CREATE FUNCTION public.report_interbranch_package_discrepancy(
 p_transfer uuid,p_operation uuid,p_observed jsonb,p_reason text,p_expected_version bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
AS $mismatch$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
 g jsonb; v_count bigint;v_capacity numeric;v_remaining numeric;v_total numeric:=0;
BEGIN
 IF p_transfer IS NULL OR p_operation IS NULL
   OR p_expected_version IS NULL OR p_expected_version<0
   OR p_reason IS NULL OR char_length(btrim(p_reason))<10
   OR char_length(btrim(p_reason))>200
   OR jsonb_typeof(p_observed) IS DISTINCT FROM 'array'
   OR jsonb_array_length(p_observed)<1 OR jsonb_array_length(p_observed)>100
 THEN RAISE EXCEPTION 'Explicit physical discrepancy evidence required' USING ERRCODE='22023'; END IF;
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance
  WHERE transfer_id=p_transfer FOR UPDATE;
 IF NOT FOUND OR NOT public.is_branch_admin_for(t.destination_branch_id) THEN
   RAISE EXCEPTION 'Authorized destination operator required' USING ERRCODE='42501'; END IF;
 IF t.discrepancy_operation_id IS NOT NULL THEN
   IF t.discrepancy_operation_id IS DISTINCT FROM p_operation
    OR t.discrepancy_actor IS DISTINCT FROM public.current_profile_id()
    OR t.discrepancy_packages IS DISTINCT FROM p_observed
    OR t.discrepancy_reason IS DISTINCT FROM btrim(p_reason)
    OR t.destination_scope_version IS DISTINCT FROM p_expected_version
   THEN RAISE EXCEPTION 'Discrepancy replay differs' USING ERRCODE='23505'; END IF;
   RETURN jsonb_build_object('id',p_transfer,'receipt_status','discrepancy_reported',
     'already_applied',true);
 END IF;
 IF t.receipt_status<>'awaiting_receipt'
  OR t.destination_scope_version IS DISTINCT FROM p_expected_version
  OR p_observed IS NOT DISTINCT FROM t.incoming_packages THEN
   RAISE EXCEPTION 'Changed or matching receipt cannot be reported as discrepancy'
    USING ERRCODE='PT409'; END IF;
 FOR g IN SELECT value FROM jsonb_array_elements(p_observed) LOOP
  IF jsonb_typeof(g) IS DISTINCT FROM 'object'
   OR g ?& ARRAY['capacity','count','remaining','unopened','unit'] IS NOT TRUE
   OR g-'capacity'-'count'-'remaining'-'unopened'-'unit'<>'{}'::jsonb
   OR jsonb_typeof(g->'unopened') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(g->'unit') IS DISTINCT FROM 'string'
   OR g->>'unit' !~ '^[a-z][a-z_]{0,30}
CREATE FUNCTION public.get_interbranch_package_source_choices(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $choices$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 v_rows jsonb;
BEGIN
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 -- Authoritative tracking capability is separate from current verification.
 -- Legacy stock-only approval may proceed only when this item does not
 -- participate in physical package tracking; Unverified is NOT an opt-out.
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
    AND NOT swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',false,'batches','[]'::jsonb);
 END IF;
 IF swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb);
 END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF r.status<>'requested' OR NOT FOUND OR NOT s.verified THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('batch_id',id::text,'capacity',original_capacity,
  'unopened',unopened,'opened_base',active_remaining,'unit',package_unit)
  ORDER BY id),'[]'::jsonb) INTO v_rows
 FROM swiftpress_inventory_packages.batches WHERE branch_id=r.source_branch_id
  AND item_id=r.inventory_item_id AND epoch=s.epoch
  AND (unopened>0 OR active_remaining>0);
 RETURN jsonb_build_object('eligible',true,'package_tracked',true,'version',s.version,
  'requested_base',r.requested_base,'batches',v_rows);
END $choices$;

CREATE FUNCTION public.get_interbranch_package_receipt(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $read$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
BEGIN
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id=p_transfer;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Receiving branch required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('id',t.transfer_id,'status',t.receipt_status,
   'destination_branch_id',t.destination_branch_id,
   'expected_version',t.destination_scope_version,
   'packages',t.incoming_packages,'selected_base',t.approved_base,
   'discrepancy_reported',t.discrepancy_operation_id IS NOT NULL);
END $read$;

REVOKE ALL ON FUNCTION public.report_interbranch_package_discrepancy(uuid,uuid,jsonb,text,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.report_interbranch_package_discrepancy(uuid,uuid,jsonb,text,bigint)
 TO authenticated;
REVOKE ALL ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_receipt(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_receipt(uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

-- Preserve the original atomic-v1 writer and its authorization, reserve,
-- notification, and idempotency logic. Add only the package provenance guard.
-- The protected function owner currently has no public.CREATE privilege.
-- Grant it only during CREATE OR REPLACE, then revoke in this same migration.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 -- Correction #2: a quantity-only transfer may not erase tracked package
 -- provenance. An authenticated caller cannot create this private ephemeral
 -- authorization record; it is written by the validated package manifest RPC
 -- for this exact actor, transfer, operation and PostgreSQL transaction only.
 IF p_action='approve' AND
    (swiftpress_inventory_packages.supports(r.inventory_item_id)
     OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id))
    AND NOT EXISTS (
      SELECT 1 FROM swiftpress_inventory_packages.transfer_decision_authority a
       WHERE a.transfer_id=r.id AND a.operation_id=p_operation_id
         AND a.actor_id=public.current_profile_id()
         AND a.transaction_id=pg_catalog.txid_current()
    ) THEN
   RAISE EXCEPTION 'Verified physical-package dispatch required before approving stock transfer'
     USING ERRCODE='PT409';
 END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
    WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
   UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
    WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
    quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
    v_source_before,v_source_before-v_base,public.current_profile_id(),
    p_operation_id::text||':source','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $function$

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR has_table_privilege('authenticated','swiftpress_inventory_packages.transfer_provenance','SELECT')
 OR has_function_privilege('anon','public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package provenance postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
   OR g->>'unit' IS DISTINCT FROM
     (SELECT reporting_unit::text FROM public.inventory_items WHERE id=t.item_id)
   OR g->>'count' !~ '^[1-9][0-9]{0,9}
CREATE FUNCTION public.get_interbranch_package_source_choices(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $choices$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 v_rows jsonb;
BEGIN
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 -- Authoritative tracking capability is separate from current verification.
 -- Legacy stock-only approval may proceed only when this item does not
 -- participate in physical package tracking; Unverified is NOT an opt-out.
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
    AND NOT swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',false,'batches','[]'::jsonb);
 END IF;
 IF swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb);
 END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF r.status<>'requested' OR NOT FOUND OR NOT s.verified THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('batch_id',id::text,'capacity',original_capacity,
  'unopened',unopened,'opened_base',active_remaining,'unit',package_unit)
  ORDER BY id),'[]'::jsonb) INTO v_rows
 FROM swiftpress_inventory_packages.batches WHERE branch_id=r.source_branch_id
  AND item_id=r.inventory_item_id AND epoch=s.epoch
  AND (unopened>0 OR active_remaining>0);
 RETURN jsonb_build_object('eligible',true,'package_tracked',true,'version',s.version,
  'requested_base',r.requested_base,'batches',v_rows);
END $choices$;

CREATE FUNCTION public.get_interbranch_package_receipt(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $read$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
BEGIN
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id=p_transfer;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Receiving branch required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('id',t.transfer_id,'status',t.receipt_status,
   'destination_branch_id',t.destination_branch_id,
   'expected_version',t.destination_scope_version,
   'packages',t.incoming_packages,'selected_base',t.approved_base);
END $read$;

REVOKE ALL ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_receipt(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_receipt(uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

-- Preserve the original atomic-v1 writer and its authorization, reserve,
-- notification, and idempotency logic. Add only the package provenance guard.
-- The protected function owner currently has no public.CREATE privilege.
-- Grant it only during CREATE OR REPLACE, then revoke in this same migration.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 -- Correction #2: a quantity-only transfer may not erase tracked package
 -- provenance. An authenticated caller cannot create this private ephemeral
 -- authorization record; it is written by the validated package manifest RPC
 -- for this exact actor, transfer, operation and PostgreSQL transaction only.
 IF p_action='approve' AND
    (swiftpress_inventory_packages.supports(r.inventory_item_id)
     OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id))
    AND NOT EXISTS (
      SELECT 1 FROM swiftpress_inventory_packages.transfer_decision_authority a
       WHERE a.transfer_id=r.id AND a.operation_id=p_operation_id
         AND a.actor_id=public.current_profile_id()
         AND a.transaction_id=pg_catalog.txid_current()
    ) THEN
   RAISE EXCEPTION 'Verified physical-package dispatch required before approving stock transfer'
     USING ERRCODE='PT409';
 END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
    WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
   UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
    WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
    quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
    v_source_before,v_source_before-v_base,public.current_profile_id(),
    p_operation_id::text||':source','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $function$

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR has_table_privilege('authenticated','swiftpress_inventory_packages.transfer_provenance','SELECT')
 OR has_function_privilege('anon','public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package provenance postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
   OR g->>'capacity' !~ '^(0|[1-9][0-9]{0,9})(\\.[0-9]{1,4})?
CREATE FUNCTION public.get_interbranch_package_source_choices(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $choices$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 v_rows jsonb;
BEGIN
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 -- Authoritative tracking capability is separate from current verification.
 -- Legacy stock-only approval may proceed only when this item does not
 -- participate in physical package tracking; Unverified is NOT an opt-out.
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
    AND NOT swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',false,'batches','[]'::jsonb);
 END IF;
 IF swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb);
 END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF r.status<>'requested' OR NOT FOUND OR NOT s.verified THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('batch_id',id::text,'capacity',original_capacity,
  'unopened',unopened,'opened_base',active_remaining,'unit',package_unit)
  ORDER BY id),'[]'::jsonb) INTO v_rows
 FROM swiftpress_inventory_packages.batches WHERE branch_id=r.source_branch_id
  AND item_id=r.inventory_item_id AND epoch=s.epoch
  AND (unopened>0 OR active_remaining>0);
 RETURN jsonb_build_object('eligible',true,'package_tracked',true,'version',s.version,
  'requested_base',r.requested_base,'batches',v_rows);
END $choices$;

CREATE FUNCTION public.get_interbranch_package_receipt(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $read$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
BEGIN
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id=p_transfer;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Receiving branch required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('id',t.transfer_id,'status',t.receipt_status,
   'destination_branch_id',t.destination_branch_id,
   'expected_version',t.destination_scope_version,
   'packages',t.incoming_packages,'selected_base',t.approved_base);
END $read$;

REVOKE ALL ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_receipt(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_receipt(uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

-- Preserve the original atomic-v1 writer and its authorization, reserve,
-- notification, and idempotency logic. Add only the package provenance guard.
-- The protected function owner currently has no public.CREATE privilege.
-- Grant it only during CREATE OR REPLACE, then revoke in this same migration.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 -- Correction #2: a quantity-only transfer may not erase tracked package
 -- provenance. An authenticated caller cannot create this private ephemeral
 -- authorization record; it is written by the validated package manifest RPC
 -- for this exact actor, transfer, operation and PostgreSQL transaction only.
 IF p_action='approve' AND
    (swiftpress_inventory_packages.supports(r.inventory_item_id)
     OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id))
    AND NOT EXISTS (
      SELECT 1 FROM swiftpress_inventory_packages.transfer_decision_authority a
       WHERE a.transfer_id=r.id AND a.operation_id=p_operation_id
         AND a.actor_id=public.current_profile_id()
         AND a.transaction_id=pg_catalog.txid_current()
    ) THEN
   RAISE EXCEPTION 'Verified physical-package dispatch required before approving stock transfer'
     USING ERRCODE='PT409';
 END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
    WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
   UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
    WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
    quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
    v_source_before,v_source_before-v_base,public.current_profile_id(),
    p_operation_id::text||':source','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $function$

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR has_table_privilege('authenticated','swiftpress_inventory_packages.transfer_provenance','SELECT')
 OR has_function_privilege('anon','public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package provenance postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
   OR g->>'remaining' !~ '^(0|[1-9][0-9]{0,9})(\\.[0-9]{1,4})?
CREATE FUNCTION public.get_interbranch_package_source_choices(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $choices$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 v_rows jsonb;
BEGIN
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 -- Authoritative tracking capability is separate from current verification.
 -- Legacy stock-only approval may proceed only when this item does not
 -- participate in physical package tracking; Unverified is NOT an opt-out.
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
    AND NOT swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',false,'batches','[]'::jsonb);
 END IF;
 IF swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb);
 END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF r.status<>'requested' OR NOT FOUND OR NOT s.verified THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('batch_id',id::text,'capacity',original_capacity,
  'unopened',unopened,'opened_base',active_remaining,'unit',package_unit)
  ORDER BY id),'[]'::jsonb) INTO v_rows
 FROM swiftpress_inventory_packages.batches WHERE branch_id=r.source_branch_id
  AND item_id=r.inventory_item_id AND epoch=s.epoch
  AND (unopened>0 OR active_remaining>0);
 RETURN jsonb_build_object('eligible',true,'package_tracked',true,'version',s.version,
  'requested_base',r.requested_base,'batches',v_rows);
END $choices$;

CREATE FUNCTION public.get_interbranch_package_receipt(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $read$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
BEGIN
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id=p_transfer;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Receiving branch required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('id',t.transfer_id,'status',t.receipt_status,
   'destination_branch_id',t.destination_branch_id,
   'expected_version',t.destination_scope_version,
   'packages',t.incoming_packages,'selected_base',t.approved_base);
END $read$;

REVOKE ALL ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_receipt(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_receipt(uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

-- Preserve the original atomic-v1 writer and its authorization, reserve,
-- notification, and idempotency logic. Add only the package provenance guard.
-- The protected function owner currently has no public.CREATE privilege.
-- Grant it only during CREATE OR REPLACE, then revoke in this same migration.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 -- Correction #2: a quantity-only transfer may not erase tracked package
 -- provenance. An authenticated caller cannot create this private ephemeral
 -- authorization record; it is written by the validated package manifest RPC
 -- for this exact actor, transfer, operation and PostgreSQL transaction only.
 IF p_action='approve' AND
    (swiftpress_inventory_packages.supports(r.inventory_item_id)
     OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id))
    AND NOT EXISTS (
      SELECT 1 FROM swiftpress_inventory_packages.transfer_decision_authority a
       WHERE a.transfer_id=r.id AND a.operation_id=p_operation_id
         AND a.actor_id=public.current_profile_id()
         AND a.transaction_id=pg_catalog.txid_current()
    ) THEN
   RAISE EXCEPTION 'Verified physical-package dispatch required before approving stock transfer'
     USING ERRCODE='PT409';
 END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
    WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
   UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
    WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
    quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
    v_source_before,v_source_before-v_base,public.current_profile_id(),
    p_operation_id::text||':source','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $function$

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR has_table_privilege('authenticated','swiftpress_inventory_packages.transfer_provenance','SELECT')
 OR has_function_privilege('anon','public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package provenance postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;
  THEN RAISE EXCEPTION 'Invalid physically observed package group' USING ERRCODE='22023'; END IF;
  v_count:=(g->>'count')::bigint;
  v_capacity:=(g->>'capacity')::numeric;
  v_remaining:=(g->>'remaining')::numeric;
  IF v_capacity<=0 OR v_remaining>v_capacity
   OR (g->>'unopened')::boolean AND v_remaining<>v_capacity
   OR NOT (g->>'unopened')::boolean AND v_count<>1
  THEN RAISE EXCEPTION 'Inconsistent physical discrepancy group' USING ERRCODE='22023'; END IF;
  v_total:=v_total+v_count*v_remaining;
  IF v_total>9999999999.9999 THEN
    RAISE EXCEPTION 'Observed contents outside supported range' USING ERRCODE='22003'; END IF;
 END LOOP;
 UPDATE swiftpress_inventory_packages.transfer_provenance
 SET receipt_status='discrepancy_reported',discrepancy_operation_id=p_operation,
  discrepancy_actor=public.current_profile_id(),discrepancy_packages=p_observed,
  discrepancy_reason=btrim(p_reason),discrepancy_at=clock_timestamp()
 WHERE transfer_id=p_transfer;
 RETURN jsonb_build_object('id',p_transfer,'receipt_status','discrepancy_reported',
  'observed_base',v_total,'already_applied',false);
END $mismatch$;

-- Source choices and pending receipt manifest reads never mutate stock.
CREATE FUNCTION public.get_interbranch_package_source_choices(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $choices$
DECLARE r public.interbranch_stock_requests%ROWTYPE;
 s swiftpress_inventory_packages.scopes%ROWTYPE;
 v_rows jsonb;
BEGIN
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer;
 IF NOT FOUND OR NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Authorized source branch required' USING ERRCODE='42501'; END IF;
 -- Authoritative tracking capability is separate from current verification.
 -- Legacy stock-only approval may proceed only when this item does not
 -- participate in physical package tracking; Unverified is NOT an opt-out.
 IF NOT swiftpress_inventory_packages.supports(r.inventory_item_id)
    AND NOT swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',false,'batches','[]'::jsonb);
 END IF;
 IF swiftpress_inventory_packages.photo_supports(r.inventory_item_id) THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb);
 END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes
  WHERE branch_id=r.source_branch_id AND item_id=r.inventory_item_id;
 IF r.status<>'requested' OR NOT FOUND OR NOT s.verified THEN
   RETURN jsonb_build_object('eligible',false,'package_tracked',true,'batches','[]'::jsonb); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('batch_id',id::text,'capacity',original_capacity,
  'unopened',unopened,'opened_base',active_remaining,'unit',package_unit)
  ORDER BY id),'[]'::jsonb) INTO v_rows
 FROM swiftpress_inventory_packages.batches WHERE branch_id=r.source_branch_id
  AND item_id=r.inventory_item_id AND epoch=s.epoch
  AND (unopened>0 OR active_remaining>0);
 RETURN jsonb_build_object('eligible',true,'package_tracked',true,'version',s.version,
  'requested_base',r.requested_base,'batches',v_rows);
END $choices$;

CREATE FUNCTION public.get_interbranch_package_receipt(p_transfer uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $read$
DECLARE t swiftpress_inventory_packages.transfer_provenance%ROWTYPE;
BEGIN
 SELECT * INTO t FROM swiftpress_inventory_packages.transfer_provenance WHERE transfer_id=p_transfer;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT public.is_branch_admin_for(t.destination_branch_id) THEN
  RAISE EXCEPTION 'Receiving branch required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('id',t.transfer_id,'status',t.receipt_status,
   'destination_branch_id',t.destination_branch_id,
   'expected_version',t.destination_scope_version,
   'packages',t.incoming_packages,'selected_base',t.approved_base);
END $read$;

REVOKE ALL ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_interbranch_package_receipt(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_source_choices(uuid)
 TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_interbranch_package_receipt(uuid)
 TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

-- Preserve the original atomic-v1 writer and its authorization, reserve,
-- notification, and idempotency logic. Add only the package provenance guard.
-- The protected function owner currently has no public.CREATE privilege.
-- Grant it only during CREATE OR REPLACE, then revoke in this same migration.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
GRANT swiftpress_transfer_owner TO postgres
 WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 -- Correction #2: a quantity-only transfer may not erase tracked package
 -- provenance. An authenticated caller cannot create this private ephemeral
 -- authorization record; it is written by the validated package manifest RPC
 -- for this exact actor, transfer, operation and PostgreSQL transaction only.
 IF p_action='approve' AND
    (swiftpress_inventory_packages.supports(r.inventory_item_id)
     OR swiftpress_inventory_packages.photo_supports(r.inventory_item_id))
    AND NOT EXISTS (
      SELECT 1 FROM swiftpress_inventory_packages.transfer_decision_authority a
       WHERE a.transfer_id=r.id AND a.operation_id=p_operation_id
         AND a.actor_id=public.current_profile_id()
         AND a.transaction_id=pg_catalog.txid_current()
    ) THEN
   RAISE EXCEPTION 'Verified physical-package dispatch required before approving stock transfer'
     USING ERRCODE='PT409';
 END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
   UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
    WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
   UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
    WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
    quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
    v_source_before,v_source_before-v_base,public.current_profile_id(),
    p_operation_id::text||':source','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $function$

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR has_table_privilege('authenticated','swiftpress_inventory_packages.transfer_provenance','SELECT')
 OR has_function_privilege('anon','public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE')
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
      WHERE oid=to_regprocedure('public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'))
      IS DISTINCT FROM 'swiftpress_super_admin_inventory_owner'
 THEN RAISE EXCEPTION 'Package provenance postflight mismatch' USING ERRCODE='55000'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
COMMIT;