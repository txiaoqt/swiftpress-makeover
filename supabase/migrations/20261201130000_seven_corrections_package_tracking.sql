-- Seven approved corrections: additive physical package evidence only.
-- Base stock and its append-only ledger remain exclusively with existing writers.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE seven_package_members ON COMMIT DROP AS TABLE pg_auth_members;
CREATE TEMP TABLE seven_package_prior ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m
 ON m.roleid=r.oid AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner');
CREATE TEMP TABLE seven_package_functions ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p) metadata FROM pg_proc p WHERE p.pronamespace IN ('public'::regnamespace,'swiftpress_ink_bottles'::regnamespace);
CREATE TEMP TABLE seven_package_columns ON COMMIT DROP AS
 SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid IN
 ('public.branch_inventory'::regclass,'public.profiles'::regclass,'public.inventory_transactions'::regclass);
DO $guard$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('public.get_branch_inventory()','swiftpress_function_owner','868569e7e14416370a153612fb301d25'),
 ('public.get_super_admin_inventory(uuid)','swiftpress_super_admin_inventory_owner','e57b13a08ed9f8f77692072a6381aafd'),
 ('swiftpress_ink_bottles.observe_ledger()','swiftpress_super_admin_inventory_owner','f7b624b9efc559962b495db11768ee5b'),
 ('swiftpress_ink_bottles.presentation(uuid,uuid,numeric)','swiftpress_super_admin_inventory_owner','be1311fd1bd97b4230da6238ac0b38bd'),
 ('public.reconcile_ink_bottles(uuid,uuid,numeric,bigint,jsonb,text,uuid)','swiftpress_super_admin_inventory_owner','9c84f49df952447227b69db6681be4f5')) x(signature,owner_name,hash) LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(r.signature) AND pg_get_userbyid(p.proowner)=r.owner_name
 AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND md5(replace(p.prosrc,E'\r\n',E'\n'))=r.hash)
 THEN RAISE EXCEPTION 'Package prerequisite differs: %',r.signature USING ERRCODE='55000'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner')
 AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR rolcreatedb OR rolcreaterole OR rolreplication OR has_schema_privilege(rolname,'public','CREATE')))
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('swiftpress_super_admin_inventory_owner'::regrole,'swiftpress_function_owner'::regrole)
 AND member='postgres'::regrole AND grantor='postgres'::regrole AND inherit_option)
 THEN RAISE EXCEPTION 'Unsafe package owner authority' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_super_admin_inventory_owner,swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
CREATE SCHEMA swiftpress_inventory_packages AUTHORIZATION swiftpress_super_admin_inventory_owner;
GRANT REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory TO swiftpress_super_admin_inventory_owner;
GRANT REFERENCES(id) ON public.profiles,public.inventory_transactions TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE ALL ON SCHEMA swiftpress_inventory_packages FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swiftpress_inventory_packages.scopes (
 branch_id uuid NOT NULL,item_id uuid NOT NULL,version bigint NOT NULL DEFAULT 0,epoch bigint NOT NULL DEFAULT 1,
 verified boolean NOT NULL,base_balance numeric(14,4) NOT NULL CHECK(base_balance>=0),
 PRIMARY KEY(branch_id,item_id),FOREIGN KEY(branch_id,item_id) REFERENCES public.branch_inventory(branch_id,inventory_item_id)
);
CREATE TABLE swiftpress_inventory_packages.reconciliations (
 id uuid PRIMARY KEY,branch_id uuid NOT NULL,item_id uuid NOT NULL,expected_version bigint NOT NULL,
 payload jsonb NOT NULL,evidence text NOT NULL,actor uuid NOT NULL REFERENCES public.profiles(id),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE swiftpress_inventory_packages.batches (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,branch_id uuid NOT NULL,item_id uuid NOT NULL,epoch bigint NOT NULL,
 package_unit public.inventory_unit NOT NULL,original_capacity numeric(14,4) CHECK(original_capacity>0),
 original_count bigint NOT NULL CHECK(original_count>0),unopened bigint NOT NULL CHECK(unopened BETWEEN 0 AND original_count),
 active_remaining numeric(14,4) NOT NULL CHECK(active_remaining>=0),
 transaction_id bigint UNIQUE REFERENCES public.inventory_transactions(id),reconciliation_id uuid REFERENCES swiftpress_inventory_packages.reconciliations(id),
 CHECK((transaction_id IS NULL)<>(reconciliation_id IS NULL)),CHECK(original_capacity IS NOT NULL OR unopened=0),
 CHECK(original_capacity IS NULL OR active_remaining<=original_capacity),
 FOREIGN KEY(branch_id,item_id) REFERENCES swiftpress_inventory_packages.scopes(branch_id,item_id)
);
CREATE INDEX package_current_sequence ON swiftpress_inventory_packages.batches(branch_id,item_id,epoch,id) WHERE unopened>0 OR active_remaining>0;
ALTER TABLE swiftpress_inventory_packages.scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_inventory_packages.reconciliations ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_inventory_packages.batches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_inventory_packages FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION swiftpress_inventory_packages.supports(p_item uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.inventory_items WHERE id=p_item AND code IN (
 'short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a4_c2s_matte_150_paper',
 'a5_c2s_glossy_120_paper','a5_c2s_glossy_150_paper','a5_c2s_matte_150_paper','lamination_unit',
 'tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink','tarpaulin_eyelets'))
$f$;
CREATE FUNCTION swiftpress_inventory_packages.preserve_evidence() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='UPDATE' AND TG_TABLE_NAME='batches' AND to_jsonb(NEW)-'unopened'-'active_remaining'=to_jsonb(OLD)-'unopened'-'active_remaining' THEN RETURN NEW; END IF;
 RAISE EXCEPTION 'Original package evidence is immutable' USING ERRCODE='55000';
END $f$;
CREATE TRIGGER preserve_package_origin BEFORE UPDATE OR DELETE ON swiftpress_inventory_packages.batches FOR EACH ROW EXECUTE FUNCTION swiftpress_inventory_packages.preserve_evidence();
CREATE TRIGGER preserve_package_reconciliation BEFORE UPDATE OR DELETE ON swiftpress_inventory_packages.reconciliations FOR EACH ROW EXECUTE FUNCTION swiftpress_inventory_packages.preserve_evidence();
CREATE FUNCTION swiftpress_inventory_packages.observe_ledger() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record;s swiftpress_inventory_packages.scopes%ROWTYPE;b record;amount numeric;take numeric;opened bigint;capacity numeric;n numeric;
BEGIN
 IF NOT swiftpress_inventory_packages.supports(NEW.inventory_item_id) THEN RETURN NEW; END IF;
 SELECT base_unit,reporting_unit,units_per_reporting_unit INTO i FROM public.inventory_items WHERE id=NEW.inventory_item_id;
 -- Item/configuration and Base balance locks are held by the existing stock writer.
 INSERT INTO swiftpress_inventory_packages.scopes(branch_id,item_id,verified,base_balance)
 VALUES(NEW.branch_id,NEW.inventory_item_id,NEW.quantity_before=0,NEW.quantity_before) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id FOR UPDATE;
 IF s.base_balance<>NEW.quantity_before THEN s.verified:=false; END IF;
 IF NEW.transaction_type='manual_restock' AND NEW.metadata->>'source'='physical_inventory_restock'
 AND NEW.metadata->>'selected_unit'=i.reporting_unit::text AND i.reporting_unit IS DISTINCT FROM i.base_unit
 AND coalesce(NEW.metadata->>'trusted_conversion','')~'^\d+(\.\d{1,4})?$'
 AND coalesce(NEW.metadata->>'selected_quantity','')~'^\d+$'
 AND length(NEW.metadata->>'trusted_conversion')<=15 AND length(NEW.metadata->>'selected_quantity')<=10 THEN
  capacity:=(NEW.metadata->>'trusted_conversion')::numeric;n:=(NEW.metadata->>'selected_quantity')::numeric;
  IF capacity>0 AND capacity<=9999999999.9999 AND capacity=i.units_per_reporting_unit AND n>0 AND n<=9999999999
  AND capacity*n=NEW.quantity_delta AND (i.base_unit NOT IN ('sheet','piece') OR capacity=trunc(capacity)) THEN
   INSERT INTO swiftpress_inventory_packages.batches(branch_id,item_id,epoch,package_unit,original_capacity,original_count,unopened,active_remaining,transaction_id)
   VALUES(NEW.branch_id,NEW.inventory_item_id,s.epoch,i.reporting_unit,capacity,n,n,0,NEW.id);
  ELSE s.verified:=false; END IF;
 ELSIF NEW.transaction_type='automatic_deduction' AND NEW.quantity_delta<0 AND s.verified THEN
  amount:=-NEW.quantity_delta;
  FOR b IN SELECT * FROM swiftpress_inventory_packages.batches WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id
  AND epoch=s.epoch AND (unopened>0 OR active_remaining>0) ORDER BY (active_remaining>0) DESC,id FOR UPDATE LOOP
   take:=least(amount,b.active_remaining);amount:=amount-take;b.active_remaining:=b.active_remaining-take;
   IF amount>0 AND b.unopened>0 THEN
    opened:=least(b.unopened,ceil(amount/b.original_capacity));take:=least(amount,opened*b.original_capacity);amount:=amount-take;
    b.unopened:=b.unopened-opened;b.active_remaining:=opened*b.original_capacity-take;
   END IF;
   UPDATE swiftpress_inventory_packages.batches SET unopened=b.unopened,active_remaining=b.active_remaining WHERE id=b.id;
   EXIT WHEN amount=0;
  END LOOP;
  IF amount<>0 THEN s.verified:=false; END IF;
 ELSE s.verified:=false; -- Adjustments/transfers/loose receipts lack exact unopened-package evidence.
 END IF;
 IF NEW.quantity_after=0 THEN s.epoch:=s.epoch+1;s.verified:=true; END IF;
 IF s.verified AND NEW.quantity_after<>0 AND NEW.quantity_after IS DISTINCT FROM
 (SELECT coalesce(sum(coalesce(unopened*original_capacity,0)+active_remaining),0) FROM swiftpress_inventory_packages.batches
 WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id AND epoch=s.epoch) THEN s.verified:=false; END IF;
 UPDATE swiftpress_inventory_packages.scopes SET epoch=s.epoch,verified=s.verified,base_balance=NEW.quantity_after,version=version+1
 WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.reconcile_inventory_packages(p_branch uuid,p_item uuid,p_expected_balance numeric,p_expected_version bigint,p_packages jsonb,p_evidence text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record;s swiftpress_inventory_packages.scopes%ROWTYPE;actual numeric;entry jsonb;cap numeric;rem numeric;n numeric;total numeric:=0;old record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR p_expected_balance IS NULL OR p_expected_balance<0 OR p_expected_balance>9999999999.9999
 OR p_expected_balance<>round(p_expected_balance,4) OR p_expected_version IS NULL OR p_expected_version<0
 OR nullif(btrim(p_evidence),'') IS NULL OR length(p_evidence)>2000 OR jsonb_typeof(p_packages) IS DISTINCT FROM 'array' THEN
 RAISE EXCEPTION 'Explicit physical package evidence required' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(p_packages)>100 THEN RAISE EXCEPTION 'At most 100 package groups are supported' USING ERRCODE='22023'; END IF;
 PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);
 SELECT base_unit,reporting_unit,is_active INTO i FROM public.inventory_items WHERE id=p_item;
 IF NOT FOUND OR NOT i.is_active OR i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit OR NOT swiftpress_inventory_packages.supports(p_item)
 THEN RAISE EXCEPTION 'Active packaged inventory identity required' USING ERRCODE='22023'; END IF;
 SELECT quantity_on_hand INTO actual FROM public.branch_inventory WHERE branch_id=p_branch AND inventory_item_id=p_item FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Inventory unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO old FROM swiftpress_inventory_packages.reconciliations WHERE id=p_request;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch OR old.item_id IS DISTINCT FROM p_item OR old.expected_version IS DISTINCT FROM p_expected_version
  OR old.payload IS DISTINCT FROM jsonb_build_object('balance',p_expected_balance,'packages',p_packages) OR old.evidence IS DISTINCT FROM btrim(p_evidence)
  OR old.actor IS DISTINCT FROM public.current_profile_id() THEN RAISE EXCEPTION 'Request identifier reused' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('already_applied',true);
 END IF;
 INSERT INTO swiftpress_inventory_packages.scopes(branch_id,item_id,verified,base_balance) VALUES(p_branch,p_item,false,actual) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_inventory_packages.scopes WHERE branch_id=p_branch AND item_id=p_item FOR UPDATE;
 IF actual IS DISTINCT FROM p_expected_balance OR s.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'Package inventory changed' USING ERRCODE='PT409'; END IF;
 -- A matching historical request above is acknowledged without rewriting it.
 -- New groups use the locked current unit; their original capacities may differ.
 FOR entry IN SELECT value FROM jsonb_array_elements(p_packages) LOOP
  IF jsonb_typeof(entry) IS DISTINCT FROM 'object' OR NOT entry ?& ARRAY['capacity','remaining','count','unopened','unit']
  OR entry-'capacity'-'remaining'-'count'-'unopened'-'unit'<>'{}'::jsonb
  OR jsonb_typeof(entry->'unit') IS DISTINCT FROM 'string'
  OR entry->>'unit' IS DISTINCT FROM i.reporting_unit::text
  OR jsonb_typeof(entry->'unopened') IS DISTINCT FROM 'boolean'
  OR jsonb_typeof(entry->'count') IS DISTINCT FROM 'number' OR jsonb_typeof(entry->'remaining') IS DISTINCT FROM 'number'
  OR (entry->'capacity'<>'null'::jsonb AND jsonb_typeof(entry->'capacity') IS DISTINCT FROM 'number') THEN
   RAISE EXCEPTION 'Malformed physical package evidence' USING ERRCODE='22023'; END IF;
  cap:=(entry->>'capacity')::numeric;rem:=(entry->>'remaining')::numeric;n:=(entry->>'count')::numeric;
  IF n<=0 OR n<>trunc(n) OR n>9999999999 OR rem<0 OR rem>9999999999.9999 OR rem<>round(rem,4)
  OR (cap IS NOT NULL AND (cap<=0 OR cap>9999999999.9999 OR cap<>round(cap,4) OR rem>cap))
  OR ((entry->>'unopened')::boolean AND (cap IS NULL OR rem<>cap))
  OR (NOT (entry->>'unopened')::boolean AND (n<>1 OR rem=0))
  OR (i.base_unit IN ('sheet','piece') AND (rem<>trunc(rem) OR (cap IS NOT NULL AND cap<>trunc(cap)))) THEN
   RAISE EXCEPTION 'Exact physical package breakdown required' USING ERRCODE='22023'; END IF;
  total:=total+n*rem;
 END LOOP;
 IF total<>actual THEN RAISE EXCEPTION 'Package contents do not equal unchanged Base stock' USING ERRCODE='22023'; END IF;
 INSERT INTO swiftpress_inventory_packages.reconciliations(id,branch_id,item_id,expected_version,payload,evidence,actor)
 VALUES(p_request,p_branch,p_item,p_expected_version,jsonb_build_object('balance',p_expected_balance,'packages',p_packages),btrim(p_evidence),public.current_profile_id());
 FOR entry IN SELECT value FROM jsonb_array_elements(p_packages) LOOP
  INSERT INTO swiftpress_inventory_packages.batches(branch_id,item_id,epoch,package_unit,original_capacity,original_count,unopened,active_remaining,reconciliation_id)
  VALUES(p_branch,p_item,s.epoch+1,(entry->>'unit')::public.inventory_unit,(entry->>'capacity')::numeric,(entry->>'count')::bigint,
  CASE WHEN (entry->>'unopened')::boolean THEN (entry->>'count')::bigint ELSE 0 END,
  CASE WHEN NOT (entry->>'unopened')::boolean THEN (entry->>'remaining')::numeric ELSE 0 END,p_request);
 END LOOP;
 UPDATE swiftpress_inventory_packages.scopes SET epoch=s.epoch+1,version=s.version+1,verified=true,base_balance=actual WHERE branch_id=p_branch AND item_id=p_item;
 RETURN jsonb_build_object('already_applied',false,'version',s.version+1);
END $f$;
CREATE FUNCTION swiftpress_inventory_packages.presentation(p_branch uuid,p_item uuid,p_balance numeric) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 WITH scope AS (SELECT s.* FROM swiftpress_inventory_packages.scopes s WHERE branch_id=p_branch AND item_id=p_item),
 groups AS (SELECT package_unit::text unit,sum(unopened) unopened,sum(coalesce(unopened*original_capacity,0)) unopened_base,
 count(*) FILTER(WHERE active_remaining>0) opened_count,sum(active_remaining) opened_base FROM swiftpress_inventory_packages.batches b
 JOIN scope s ON b.epoch=s.epoch WHERE b.branch_id=p_branch AND b.item_id=p_item GROUP BY package_unit),
 totals AS (SELECT coalesce(sum(unopened),0) unopened,coalesce(sum(unopened_base),0) unopened_base,
 coalesce(sum(opened_count),0) opened_count,coalesce(sum(opened_base),0) opened_base FROM groups),
 state AS (SELECT p_balance=0 OR (s.verified AND s.base_balance=p_balance AND t.unopened_base+t.opened_base=p_balance) verified,
 coalesce(s.version,0) version,t.* FROM totals t LEFT JOIN scope s ON true)
 SELECT CASE WHEN NOT swiftpress_inventory_packages.supports(p_item) THEN NULL ELSE jsonb_build_object(
 'contract_version',1,'status',CASE WHEN coalesce(s.verified,false) THEN 'verified' ELSE 'unresolved' END,'version',s.version,
 'unopened',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN 0 ELSE s.unopened END ELSE NULL END,
 'unopened_base',CASE WHEN s.verified THEN (CASE WHEN p_balance=0 THEN 0 ELSE s.unopened_base END)::numeric(14,4)::text ELSE NULL END,
 'opened_count',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN 0 ELSE s.opened_count END ELSE NULL END,
 'opened_base',CASE WHEN s.verified THEN (CASE WHEN p_balance=0 THEN 0 ELSE s.opened_base END)::numeric(14,4)::text ELSE NULL END,
 'package_units',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN '[]'::jsonb ELSE
 (SELECT coalesce(jsonb_agg(jsonb_build_object('unit',unit,'unopened',unopened,'unopened_base',unopened_base::numeric(14,4)::text,
 'opened_count',opened_count,'opened_base',opened_base::numeric(14,4)::text) ORDER BY unit),'[]'::jsonb) FROM groups WHERE unopened>0 OR opened_base>0) END ELSE NULL END) END FROM state s
$f$;
-- Extend the CMYK read only: independently validate current-epoch sums and expose
-- aggregate opened contents/count. Multiple opened records never become one bottle.
CREATE OR REPLACE FUNCTION swiftpress_ink_bottles.presentation(p_branch uuid,p_item uuid,p_balance numeric) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 WITH scope AS (SELECT * FROM swiftpress_ink_bottles.scopes WHERE branch_id=p_branch AND item_id=p_item),
 totals AS (SELECT coalesce(sum(unopened),0) unopened,coalesce(sum(coalesce(unopened*original_capacity,0)),0) unopened_base,
 count(*) FILTER(WHERE active_remaining>0) opened_count,coalesce(sum(active_remaining),0) opened_base
 FROM swiftpress_ink_bottles.batches b JOIN scope s ON b.epoch=s.epoch WHERE b.branch_id=p_branch AND b.item_id=p_item),
 state AS (SELECT p_balance=0 OR (s.verified AND s.base_balance=p_balance AND t.unopened_base+t.opened_base=p_balance) verified,coalesce(s.version,0) version,t.* FROM totals t LEFT JOIN scope s ON true)
 SELECT jsonb_build_object('contract_version',1,'status',CASE WHEN coalesce(s.verified,false) THEN 'verified' ELSE 'unresolved' END,'version',s.version,
 'unopened',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN 0 ELSE s.unopened END ELSE NULL END,
 'unopened_base',CASE WHEN s.verified THEN (CASE WHEN p_balance=0 THEN 0 ELSE s.unopened_base END)::numeric(14,4)::text ELSE NULL END,
 'opened_count',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN 0 ELSE s.opened_count END ELSE NULL END,
 'opened_base',CASE WHEN s.verified THEN (CASE WHEN p_balance=0 THEN 0 ELSE s.opened_base END)::numeric(14,4)::text ELSE NULL END,
 'package_units',CASE WHEN s.verified THEN CASE WHEN p_balance=0 THEN '[]'::jsonb ELSE jsonb_build_array(jsonb_build_object('unit','bottle',
 'unopened',s.unopened,'unopened_base',s.unopened_base::numeric(14,4)::text,'opened_count',s.opened_count,'opened_base',s.opened_base::numeric(14,4)::text)) END ELSE NULL END)
 FROM state s
$f$;
DO $exclusive_identity$
DECLARE signature text;definition text;old text:=$old$,'tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink'$old$;
BEGIN
 -- Preserve the four Standard ink algorithms and their existing evidence. The
 -- four Tarpaulin identities now have one separate observer; old evidence stays.
 FOREACH signature IN ARRAY ARRAY['swiftpress_ink_bottles.observe_ledger()','public.reconcile_ink_bottles(uuid,uuid,numeric,bigint,jsonb,text,uuid)'] LOOP
  definition:=pg_get_functiondef(signature::regprocedure);
  IF (length(definition)-length(replace(definition,old,'')))/length(old)<>1 THEN RAISE EXCEPTION 'Ink identity boundary differs' USING ERRCODE='55000'; END IF;
  EXECUTE replace(definition,old,'');
 END LOOP;
END $exclusive_identity$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_inventory_packages FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid) TO authenticated;
GRANT USAGE ON SCHEMA swiftpress_inventory_packages TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION swiftpress_inventory_packages.presentation(uuid,uuid,numeric) TO swiftpress_function_owner;
RESET ROLE;
REVOKE REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory FROM swiftpress_super_admin_inventory_owner;
REVOKE REFERENCES(id) ON public.profiles,public.inventory_transactions FROM swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
GRANT USAGE ON SCHEMA swiftpress_inventory_packages TO postgres;
GRANT EXECUTE ON FUNCTION swiftpress_inventory_packages.observe_ledger() TO postgres;
RESET ROLE;
CREATE TRIGGER seven_sequential_inventory_packages AFTER INSERT ON public.inventory_transactions FOR EACH ROW EXECUTE FUNCTION swiftpress_inventory_packages.observe_ledger();
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE EXECUTE ON FUNCTION swiftpress_inventory_packages.observe_ledger() FROM postgres;
REVOKE USAGE ON SCHEMA swiftpress_inventory_packages FROM postgres;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
DO $read$
DECLARE definition text;anchor text:=$anchor$'logical_bottles',swiftpress_ink_bottles.presentation(balance.branch_id,item.id,balance.quantity_on_hand)$anchor$;
BEGIN
 definition:=pg_get_functiondef('public.get_branch_inventory()'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Branch inventory anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,anchor||$new$,'logical_packages',swiftpress_inventory_packages.presentation(balance.branch_id,item.id,balance.quantity_on_hand)$new$);
END $read$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
DO $read$
DECLARE definition text;anchor text:=$anchor$'logical_bottles',swiftpress_ink_bottles.presentation(x.branch_id,x.inventory_item_id,x.quantity_on_hand)$anchor$;
BEGIN
 definition:=pg_get_functiondef('public.get_super_admin_inventory(uuid)'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Super inventory anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,anchor||$new$,'logical_packages',swiftpress_inventory_packages.presentation(x.branch_id,x.inventory_item_id,x.quantity_on_hand)$new$);
END $read$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM seven_package_prior LOOP
  IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM seven_package_members) UNION ALL (SELECT * FROM seven_package_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Package owner membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM seven_package_functions old JOIN pg_proc p ON p.oid=old.oid WHERE
 CASE WHEN p.oid IN ('public.get_branch_inventory()'::regprocedure,'public.get_super_admin_inventory(uuid)'::regprocedure,'swiftpress_ink_bottles.presentation(uuid,uuid,numeric)'::regprocedure,'swiftpress_ink_bottles.observe_ledger()'::regprocedure,'public.reconcile_ink_bottles(uuid,uuid,numeric,bigint,jsonb,text,uuid)'::regprocedure)
 THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.metadata END) THEN RAISE EXCEPTION 'Protected package routine drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM seven_package_columns old JOIN pg_attribute a ON a.attrelid=old.attrelid AND a.attnum=old.attnum WHERE a.attacl IS DISTINCT FROM old.attacl) THEN RAISE EXCEPTION 'Package column privilege drift' USING ERRCODE='55000'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>43 THEN RAISE EXCEPTION 'Public table count drift' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
