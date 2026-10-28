-- LOCAL ONLY. Approved sequential ESTIMATED bottle accounting, not physical source proof.
-- Observes successful ledger INSERTs; never writes Base balances or stock transactions.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE bottle_memberships ON COMMIT DROP AS TABLE pg_auth_members;
CREATE TEMP TABLE bottle_prior ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner');
CREATE TEMP TABLE bottle_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) AS definition FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE bottle_column_acl ON COMMIT DROP AS SELECT attrelid,attnum,attname,attacl FROM pg_attribute
 WHERE attrelid IN ('public.branch_inventory'::regclass,'public.profiles'::regclass,'public.inventory_transactions'::regclass);
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner')
 AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR has_schema_privilege(rolname,'public','CREATE'))) THEN
 RAISE EXCEPTION 'Unsafe bottle owner authority' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM bottle_prior WHERE set_option IS NOT NULL AND EXISTS(SELECT 1 FROM pg_auth_members m
 WHERE m.roleid=bottle_prior.rolname::regrole AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option)) THEN
 RAISE EXCEPTION 'Unexpected inherited authority' USING ERRCODE='55000'; END IF;
 IF md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.get_branch_inventory()'::regprocedure),E'\r\n',E'\n'))<>'377c84923ebc30f7b015da8811658fc9'
 OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.get_super_admin_inventory(uuid)'::regprocedure),E'\r\n',E'\n'))<>'35e102f10bd9c39c9ac7e162d46c01d7' THEN
 RAISE EXCEPTION 'Inventory projection prerequisite changed' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_super_admin_inventory_owner,swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
CREATE SCHEMA swiftpress_ink_bottles AUTHORIZATION swiftpress_super_admin_inventory_owner;
-- Production readers have column-scoped SELECT. Only the newly projected intent is added.
GRANT SELECT(threshold_intent) ON public.branch_inventory TO swiftpress_function_owner;
GRANT REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory TO swiftpress_super_admin_inventory_owner;
GRANT REFERENCES(id) ON public.profiles,public.inventory_transactions TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE ALL ON SCHEMA swiftpress_ink_bottles FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swiftpress_ink_bottles.scopes (
 branch_id uuid NOT NULL, item_id uuid NOT NULL, version bigint NOT NULL DEFAULT 0,
 epoch bigint NOT NULL DEFAULT 1, verified boolean NOT NULL, base_balance numeric(14,4) NOT NULL CHECK(base_balance>=0),
 PRIMARY KEY(branch_id,item_id), FOREIGN KEY(branch_id,item_id) REFERENCES public.branch_inventory(branch_id,inventory_item_id)
);
CREATE TABLE swiftpress_ink_bottles.reconciliations (
 id uuid PRIMARY KEY, branch_id uuid NOT NULL,item_id uuid NOT NULL, expected_version bigint NOT NULL,
 payload jsonb NOT NULL, evidence text NOT NULL, actor uuid NOT NULL REFERENCES public.profiles(id),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE swiftpress_ink_bottles.batches (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, branch_id uuid NOT NULL,item_id uuid NOT NULL,epoch bigint NOT NULL,
 original_capacity numeric(14,4) CHECK(original_capacity>0), original_count bigint NOT NULL CHECK(original_count>0),
 unopened bigint NOT NULL CHECK(unopened>=0 AND unopened<=original_count), active_remaining numeric(14,4) NOT NULL CHECK(active_remaining>=0),
 transaction_id bigint UNIQUE REFERENCES public.inventory_transactions(id), reconciliation_id uuid REFERENCES swiftpress_ink_bottles.reconciliations(id),
 CHECK((transaction_id IS NULL)<>(reconciliation_id IS NULL)),
 CHECK(original_capacity IS NOT NULL OR unopened=0), CHECK(original_capacity IS NULL OR active_remaining<=original_capacity),
 FOREIGN KEY(branch_id,item_id) REFERENCES swiftpress_ink_bottles.scopes(branch_id,item_id)
);
CREATE INDEX ink_bottle_sequence ON swiftpress_ink_bottles.batches(branch_id,item_id,epoch,id) WHERE unopened>0 OR active_remaining>0;
ALTER TABLE swiftpress_ink_bottles.scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_ink_bottles.batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_ink_bottles.reconciliations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_ink_bottles FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION swiftpress_ink_bottles.preserve_evidence() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='UPDATE' AND TG_TABLE_NAME='batches' AND
  to_jsonb(NEW)-'unopened'-'active_remaining'=to_jsonb(OLD)-'unopened'-'active_remaining' THEN RETURN NEW; END IF;
 RAISE EXCEPTION 'Original bottle evidence is immutable' USING ERRCODE='55000';
END $f$;
REVOKE ALL ON FUNCTION swiftpress_ink_bottles.preserve_evidence() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER preserve_bottle_origin BEFORE UPDATE OR DELETE ON swiftpress_ink_bottles.batches FOR EACH ROW EXECUTE FUNCTION swiftpress_ink_bottles.preserve_evidence();
CREATE TRIGGER preserve_bottle_reconciliation BEFORE UPDATE OR DELETE ON swiftpress_ink_bottles.reconciliations FOR EACH ROW EXECUTE FUNCTION swiftpress_ink_bottles.preserve_evidence();
RESET ROLE;
REVOKE REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory FROM swiftpress_super_admin_inventory_owner;
REVOKE REFERENCES(id) ON public.profiles,public.inventory_transactions FROM swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;

CREATE FUNCTION swiftpress_ink_bottles.observe_ledger() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; s swiftpress_ink_bottles.scopes%ROWTYPE; b record; amount numeric; take numeric; opened bigint; capacity numeric; count_bottles numeric;
BEGIN
 SELECT code,base_unit,reporting_unit INTO i FROM public.inventory_items WHERE id=NEW.inventory_item_id;
 IF i.code NOT IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
 OR i.base_unit<>'milliliter' THEN RETURN NEW; END IF;
 IF i.reporting_unit IS DISTINCT FROM 'bottle'::public.inventory_unit AND NOT EXISTS(SELECT 1 FROM swiftpress_ink_bottles.scopes WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id) THEN RETURN NEW; END IF;
 -- Existing stock writers already hold the balance lock. Additional private locks come last.
 INSERT INTO swiftpress_ink_bottles.scopes(branch_id,item_id,verified,base_balance)
 VALUES(NEW.branch_id,NEW.inventory_item_id,NEW.quantity_before=0,NEW.quantity_before) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_ink_bottles.scopes WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id FOR UPDATE;
 IF s.base_balance<>NEW.quantity_before THEN s.verified:=false; END IF;
 IF NEW.transaction_type='manual_restock' AND NEW.metadata->>'source'='physical_inventory_restock'
 AND NEW.metadata->>'selected_unit'='bottle' THEN
  capacity:=(NEW.metadata->>'trusted_conversion')::numeric;
  count_bottles:=(NEW.metadata->>'selected_quantity')::numeric;
  IF capacity>0 AND capacity=round(capacity,4) AND count_bottles>0 AND count_bottles=trunc(count_bottles)
   AND capacity*count_bottles=NEW.quantity_delta THEN
   INSERT INTO swiftpress_ink_bottles.batches(branch_id,item_id,epoch,original_capacity,original_count,unopened,active_remaining,transaction_id)
   VALUES(NEW.branch_id,NEW.inventory_item_id,s.epoch,capacity,count_bottles,count_bottles,0,NEW.id);
  ELSE s.verified:=false; END IF;
 ELSIF NEW.transaction_type='automatic_deduction' AND NEW.quantity_delta<0 AND s.verified THEN
  amount:=-NEW.quantity_delta;
  -- Active contents first; then older unopened batches. No additional stock deduction.
  FOR b IN SELECT * FROM swiftpress_ink_bottles.batches WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id
   AND epoch=s.epoch AND (unopened>0 OR active_remaining>0) ORDER BY (active_remaining>0) DESC,id FOR UPDATE LOOP
   take:=least(amount,b.active_remaining); amount:=amount-take; b.active_remaining:=b.active_remaining-take;
   IF amount>0 AND b.unopened>0 THEN
    opened:=least(b.unopened,ceil(amount/b.original_capacity));
    take:=least(amount,opened*b.original_capacity); amount:=amount-take;
    b.unopened:=b.unopened-opened; b.active_remaining:=opened*b.original_capacity-take;
   END IF;
   UPDATE swiftpress_ink_bottles.batches SET unopened=b.unopened,active_remaining=b.active_remaining WHERE id=b.id;
   EXIT WHEN amount=0;
  END LOOP;
  IF amount<>0 THEN s.verified:=false; END IF;
 ELSE
  -- Transfers, manual adjustments, Base-unit receipts and System openings have no approved bottle attribution.
  s.verified:=false;
 END IF;
 IF NEW.quantity_after=0 THEN
  s.epoch:=s.epoch+1; s.verified:=true; -- zero proves an empty logical pool, never past purchases
 END IF;
 IF s.verified AND NEW.quantity_after<>0 AND NEW.quantity_after IS DISTINCT FROM
  (SELECT coalesce(sum(coalesce(unopened*original_capacity,0)+active_remaining),0) FROM swiftpress_ink_bottles.batches
   WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id AND epoch=s.epoch AND (unopened>0 OR active_remaining>0)) THEN s.verified:=false; END IF;
 UPDATE swiftpress_ink_bottles.scopes SET verified=s.verified,epoch=s.epoch,base_balance=NEW.quantity_after,version=version+1
 WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_ink_bottles.observe_ledger() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reconcile_ink_bottles(p_branch uuid,p_item uuid,p_expected_balance numeric,p_expected_version bigint,
 p_bottles jsonb,p_evidence text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record; s swiftpress_ink_bottles.scopes%ROWTYPE; actual numeric; entry jsonb; cap numeric; rem numeric; n numeric; total numeric:=0; old record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR nullif(btrim(p_evidence),'') IS NULL OR length(p_evidence)>2000 OR jsonb_typeof(p_bottles) IS DISTINCT FROM 'array' THEN
 RAISE EXCEPTION 'Verified bottle evidence required' USING ERRCODE='22023'; END IF;
 PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);
 SELECT code,base_unit,reporting_unit INTO i FROM public.inventory_items WHERE id=p_item;
 IF NOT FOUND OR i.base_unit<>'milliliter' OR i.reporting_unit IS DISTINCT FROM 'bottle'::public.inventory_unit
 OR i.code NOT IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') THEN
 RAISE EXCEPTION 'Bottle ink identity required' USING ERRCODE='22023'; END IF;
 SELECT quantity_on_hand INTO actual FROM public.branch_inventory WHERE branch_id=p_branch AND inventory_item_id=p_item FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Inventory unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO old FROM swiftpress_ink_bottles.reconciliations WHERE id=p_request;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch OR old.item_id IS DISTINCT FROM p_item OR old.expected_version IS DISTINCT FROM p_expected_version
   OR old.payload IS DISTINCT FROM jsonb_build_object('balance',p_expected_balance,'bottles',p_bottles) OR old.evidence IS DISTINCT FROM btrim(p_evidence)
   OR old.actor IS DISTINCT FROM public.current_profile_id() THEN RAISE EXCEPTION 'Request identifier reused' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('already_applied',true);
 END IF;
 INSERT INTO swiftpress_ink_bottles.scopes(branch_id,item_id,verified,base_balance) VALUES(p_branch,p_item,false,actual) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_ink_bottles.scopes WHERE branch_id=p_branch AND item_id=p_item FOR UPDATE;
 IF actual IS DISTINCT FROM p_expected_balance OR s.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'Bottle inventory changed' USING ERRCODE='PT409'; END IF;
 FOR entry IN SELECT value FROM jsonb_array_elements(p_bottles) LOOP
  cap:=(entry->>'capacity')::numeric; rem:=(entry->>'remaining')::numeric; n:=(entry->>'count')::numeric;
  IF n IS NULL OR n<=0 OR n<>trunc(n) OR n>9999999999 OR rem IS NULL OR rem<0 OR rem>9999999999.9999 OR rem<>round(rem,4)
   OR (cap IS NOT NULL AND (cap<=0 OR cap>9999999999.9999 OR cap<>round(cap,4) OR rem>cap))
   OR (entry->>'unopened') IS NULL OR entry->>'unopened' NOT IN ('true','false')
   OR (entry->>'unopened'='true' AND (cap IS NULL OR rem<>cap)) OR (entry->>'unopened'='false' AND n<>1) THEN
   RAISE EXCEPTION 'Exact verified bottle breakdown required' USING ERRCODE='22023'; END IF;
  total:=total+n*rem;
 END LOOP;
 IF total<>actual THEN RAISE EXCEPTION 'Bottle contents do not equal unchanged Base stock' USING ERRCODE='22023'; END IF;
 INSERT INTO swiftpress_ink_bottles.reconciliations(id,branch_id,item_id,expected_version,payload,evidence,actor)
 VALUES(p_request,p_branch,p_item,p_expected_version,jsonb_build_object('balance',p_expected_balance,'bottles',p_bottles),btrim(p_evidence),public.current_profile_id());
 FOR entry IN SELECT value FROM jsonb_array_elements(p_bottles) LOOP
  INSERT INTO swiftpress_ink_bottles.batches(branch_id,item_id,epoch,original_capacity,original_count,unopened,active_remaining,reconciliation_id)
  VALUES(p_branch,p_item,s.epoch+1,(entry->>'capacity')::numeric,(entry->>'count')::bigint,
   CASE WHEN entry->>'unopened'='true' THEN (entry->>'count')::bigint ELSE 0 END,
   CASE WHEN entry->>'unopened'='false' THEN (entry->>'remaining')::numeric ELSE 0 END,p_request);
 END LOOP;
 UPDATE swiftpress_ink_bottles.scopes SET epoch=s.epoch+1,version=s.version+1,verified=true,base_balance=actual WHERE branch_id=p_branch AND item_id=p_item;
 RETURN jsonb_build_object('already_applied',false,'version',s.version+1);
END $f$;
REVOKE ALL ON FUNCTION public.reconcile_ink_bottles(uuid,uuid,numeric,bigint,jsonb,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reconcile_ink_bottles(uuid,uuid,numeric,bigint,jsonb,text,uuid) TO authenticated;

CREATE FUNCTION swiftpress_ink_bottles.presentation(p_branch uuid,p_item uuid,p_balance numeric) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT jsonb_build_object('status',CASE WHEN s.verified AND s.base_balance=p_balance THEN 'verified' ELSE 'unresolved' END,
 'version',coalesce(s.version,0),'unopened',CASE WHEN s.verified AND s.base_balance=p_balance THEN
  (SELECT coalesce(sum(unopened),0) FROM swiftpress_ink_bottles.batches WHERE branch_id=p_branch AND item_id=p_item AND epoch=s.epoch AND (unopened>0 OR active_remaining>0)) ELSE NULL END)
 FROM (SELECT 1) seed LEFT JOIN swiftpress_ink_bottles.scopes s ON s.branch_id=p_branch AND s.item_id=p_item
$f$;
REVOKE ALL ON FUNCTION swiftpress_ink_bottles.presentation(uuid,uuid,numeric) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA swiftpress_ink_bottles TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION swiftpress_ink_bottles.presentation(uuid,uuid,numeric) TO swiftpress_function_owner;
GRANT USAGE ON SCHEMA swiftpress_ink_bottles TO postgres;
GRANT EXECUTE ON FUNCTION swiftpress_ink_bottles.observe_ledger() TO postgres;
RESET ROLE;
CREATE TRIGGER six_sequential_ink_bottles AFTER INSERT ON public.inventory_transactions FOR EACH ROW EXECUTE FUNCTION swiftpress_ink_bottles.observe_ledger();
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE EXECUTE ON FUNCTION swiftpress_ink_bottles.observe_ledger() FROM postgres;
REVOKE USAGE ON SCHEMA swiftpress_ink_bottles FROM postgres;
RESET ROLE;

-- Additive read fields only; original query/authorization, function owner, ACL and settings remain.
SET LOCAL ROLE swiftpress_function_owner;
DO $read$
DECLARE definition text;
BEGIN
 definition:=pg_get_functiondef('public.get_branch_inventory()'::regprocedure);
 definition:=replace(definition,'''minimum_threshold'', balance.minimum_threshold',
 '''minimum_threshold'', balance.minimum_threshold, ''threshold_intent'',balance.threshold_intent, ''logical_bottles'',swiftpress_ink_bottles.presentation(balance.branch_id,item.id,balance.quantity_on_hand)');
 EXECUTE definition;
END $read$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
DO $read$
DECLARE definition text;
BEGIN
 definition:=pg_get_functiondef('public.get_super_admin_inventory(uuid)'::regprocedure);
 definition:=replace(definition,'''minimum_threshold'',x.minimum_threshold,',
 '''minimum_threshold'',x.minimum_threshold,''threshold_intent'',x.threshold_intent,''logical_bottles'',swiftpress_ink_bottles.presentation(x.branch_id,x.inventory_item_id,x.quantity_on_hand),');
 definition:=replace(definition,'bi.quantity_on_hand,bi.minimum_threshold','bi.quantity_on_hand,bi.minimum_threshold,bi.threshold_intent');
 EXECUTE definition;
END $read$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM bottle_prior LOOP
  IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM bottle_functions old JOIN pg_proc p ON p.oid=old.oid WHERE
  CASE WHEN p.oid IN ('public.get_branch_inventory()'::regprocedure,'public.get_super_admin_inventory(uuid)'::regprocedure)
  THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.definition-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.definition END) THEN
 RAISE EXCEPTION 'Protected function drift' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM bottle_memberships) UNION ALL (SELECT * FROM bottle_memberships EXCEPT SELECT * FROM pg_auth_members)) THEN
 RAISE EXCEPTION 'Owner membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM bottle_column_acl old JOIN pg_attribute a ON a.attrelid=old.attrelid AND a.attnum=old.attnum
  WHERE a.attacl IS DISTINCT FROM old.attacl AND NOT(old.attrelid='public.branch_inventory'::regclass AND old.attname='threshold_intent')) THEN
 RAISE EXCEPTION 'Existing column privilege drift' USING ERRCODE='55000'; END IF;
 -- Preserve all previous intent ACL entries; permit exactly the additional owner SELECT.
 IF EXISTS(
  SELECT x.* FROM bottle_column_acl old CROSS JOIN LATERAL aclexplode(old.attacl) x WHERE old.attrelid='public.branch_inventory'::regclass AND old.attname='threshold_intent'
  EXCEPT SELECT x.* FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x WHERE a.attrelid='public.branch_inventory'::regclass AND a.attname='threshold_intent')
 OR EXISTS(
  SELECT x.* FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x WHERE a.attrelid='public.branch_inventory'::regclass AND a.attname='threshold_intent'
  EXCEPT SELECT x.* FROM bottle_column_acl old CROSS JOIN LATERAL aclexplode(old.attacl) x WHERE old.attrelid='public.branch_inventory'::regclass AND old.attname='threshold_intent'
  EXCEPT SELECT 'postgres'::regrole::oid,'swiftpress_function_owner'::regrole::oid,'SELECT'::text,false) THEN
 RAISE EXCEPTION 'Unapproved threshold reader privilege drift' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
