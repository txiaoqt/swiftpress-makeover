-- Explicit initial counts plus the approved partial-first consumption model.
-- This models recorded consumption, not a measured physical cutting layout.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE photo_members ON COMMIT DROP AS TABLE pg_auth_members;
CREATE TEMP TABLE photo_prior ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner');
CREATE TEMP TABLE photo_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE photo_tables ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relkind IN ('r','p');
CREATE TEMP TABLE photo_columns ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid='public.branch_inventory'::regclass;
CREATE TEMP TABLE photo_schemas ON COMMIT DROP AS SELECT oid,nspowner,nspacl FROM pg_namespace WHERE nspname IN ('public','auth','realtime','swiftpress_inventory_packages','swiftpress_ink_bottles');
DO $guard$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('public.get_branch_inventory()','swiftpress_function_owner','823d185c3a9401532a23b2d014ff0773'),
 ('public.get_super_admin_inventory(uuid)','swiftpress_super_admin_inventory_owner','5dde48789c540f4cd7ba68fb7b1a17d4'),
 ('public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)','swiftpress_super_admin_inventory_owner','d9b0e7e996918e6216eca2189d118980')) x(signature,owner_name,hash) LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure(r.signature) AND pg_get_userbyid(proowner)=r.owner_name
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(replace(prosrc,E'\r\n',E'\n'))=r.hash)
  THEN RAISE EXCEPTION 'Reviewed 278-migration prerequisite differs: %',r.signature USING ERRCODE='55000'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM public.inventory_items WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper') AND base_unit='sheet' AND reporting_unit IS NULL)<>2
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_super_admin_inventory_owner','swiftpress_function_owner')
 AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR has_schema_privilege(rolname,'public','CREATE')))
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('swiftpress_super_admin_inventory_owner'::regrole,'swiftpress_function_owner'::regrole)
 AND member='postgres'::regrole AND grantor='postgres'::regrole AND inherit_option)
 THEN RAISE EXCEPTION 'Photo item or owner contract differs' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_super_admin_inventory_owner,swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
GRANT REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
CREATE TABLE swiftpress_inventory_packages.photo_scopes (
 branch_id uuid NOT NULL,item_id uuid NOT NULL,version bigint NOT NULL DEFAULT 0 CHECK(version>=0),
 verified boolean NOT NULL DEFAULT false,base_balance numeric(14,4) NOT NULL CHECK(base_balance>=0),
 reconciliation_id uuid REFERENCES swiftpress_inventory_packages.reconciliations(id),last_transaction_id bigint,current_groups jsonb,
 PRIMARY KEY(branch_id,item_id),FOREIGN KEY(branch_id,item_id) REFERENCES public.branch_inventory(branch_id,inventory_item_id)
);
ALTER TABLE swiftpress_inventory_packages.photo_scopes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swiftpress_inventory_packages.photo_scopes FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION swiftpress_inventory_packages.photo_supports(p_item uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.inventory_items WHERE id=p_item AND base_unit='sheet'
 AND code IN ('a4_glossy_photo_paper','a4_matte_photo_paper'))
$f$;
-- The immutable payload includes every original pack capacity and actual counted
-- partial-sheet count. Aggregate partial contents reconcile accounting; they do
-- not infer how many partial sheets exist or describe a cutting layout.
CREATE FUNCTION swiftpress_inventory_packages.photo_count(p_groups jsonb,p_balance numeric) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $f$
DECLARE e jsonb;cap numeric;n numeric;w numeric;c numeric;rem numeric;fraction numeric;total numeric:=0;whole numeric:=0;partial numeric:=0;is_full boolean;k text;
BEGIN
 IF jsonb_typeof(p_groups) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Physical sheet groups required' USING ERRCODE='22023'; END IF;
 -- Derived state may split full-pack evidence into full and in-use groups.
 -- New submissions still have the original 100-group limit at the public RPC.
 IF jsonb_array_length(p_groups)>200 THEN RAISE EXCEPTION 'Derived group limit exceeded' USING ERRCODE='22023'; END IF;
 FOR e IN SELECT value FROM jsonb_array_elements(p_groups) LOOP
  IF jsonb_typeof(e) IS DISTINCT FROM 'object' OR NOT e ?& ARRAY['unit','capacity','count','remaining','unopened','whole','partial_count']
  OR e-'unit'-'capacity'-'count'-'remaining'-'unopened'-'whole'-'partial_count'<>'{}'::jsonb
  OR jsonb_typeof(e->'unit') IS DISTINCT FROM 'string' OR e->>'unit' NOT IN ('pack','sheet')
  OR jsonb_typeof(e->'unopened') IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'Malformed physical sheet evidence' USING ERRCODE='22023'; END IF;
  FOREACH k IN ARRAY ARRAY['capacity','count','remaining','whole','partial_count'] LOOP
   IF jsonb_typeof(e->k) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'Numeric physical evidence required' USING ERRCODE='22023'; END IF;
  END LOOP;
  cap:=(e->>'capacity')::numeric;n:=(e->>'count')::numeric;w:=(e->>'whole')::numeric;c:=(e->>'partial_count')::numeric;rem:=(e->>'remaining')::numeric;is_full:=(e->>'unopened')::boolean;
  IF cap<1 OR cap>9999999999 OR cap<>trunc(cap) OR n<1 OR n>9999999999 OR n<>trunc(n)
  OR w<0 OR w>9999999999 OR w<>trunc(w) OR c<0 OR c>9999999999 OR c<>trunc(c)
  OR rem<=0 OR rem>9999999999.9999 OR rem<>round(rem,4) OR (e->>'unit'='sheet' AND cap<>1)
  THEN RAISE EXCEPTION 'Invalid counted sheets or capacity' USING ERRCODE='22023'; END IF;
  IF is_full THEN
   IF rem<>cap OR w<>cap OR c<>0 THEN RAISE EXCEPTION 'Full pack evidence differs' USING ERRCODE='22023'; END IF;
   total:=total+n*rem;whole:=whole+n*w;
  ELSE
   fraction:=rem-w;
   IF (e->>'unit'='pack' AND (n<>1 OR w+c>cap)) OR (e->>'unit'='sheet' AND (w<>0 OR n<>c))
   OR (c=0 AND fraction<>0) OR (c>0 AND (fraction<=0 OR fraction>=c)) THEN RAISE EXCEPTION 'Explicit partial-sheet evidence required' USING ERRCODE='22023'; END IF;
   total:=total+rem;whole:=whole+w;partial:=partial+c;
  END IF;
 END LOOP;
 IF total IS DISTINCT FROM p_balance OR whole>999999999999 OR partial>999999999999 THEN RAISE EXCEPTION 'Count must equal unchanged Base stock' USING ERRCODE='22023'; END IF;
 RETURN jsonb_build_object('whole',whole,'partial',partial);
END $f$;
CREATE FUNCTION swiftpress_inventory_packages.reconcile_photo(p_branch uuid,p_item uuid,p_expected_balance numeric,p_expected_version bigint,p_packages jsonb,p_evidence text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE actual numeric;s swiftpress_inventory_packages.photo_scopes%ROWTYPE;old record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR p_expected_version IS NULL OR p_expected_version<0 OR p_expected_balance IS NULL OR p_expected_balance<0
 OR p_expected_balance>9999999999.9999 OR p_expected_balance<>round(p_expected_balance,4)
 OR nullif(btrim(p_evidence),'') IS NULL OR length(p_evidence)>2000 OR jsonb_typeof(p_packages) IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'Explicit physical sheet evidence required' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(p_packages)>100 THEN RAISE EXCEPTION 'At most 100 groups' USING ERRCODE='22023'; END IF;
 PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);
 IF NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE id=p_item AND is_active AND base_unit='sheet'
 AND code IN ('a4_glossy_photo_paper','a4_matte_photo_paper')) THEN RAISE EXCEPTION 'Active photo-paper item required' USING ERRCODE='22023'; END IF;
 SELECT quantity_on_hand INTO actual FROM public.branch_inventory WHERE branch_id=p_branch AND inventory_item_id=p_item FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Inventory unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO old FROM swiftpress_inventory_packages.reconciliations WHERE id=p_request;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch OR old.item_id IS DISTINCT FROM p_item OR old.expected_version IS DISTINCT FROM p_expected_version
  OR old.payload IS DISTINCT FROM jsonb_build_object('balance',p_expected_balance,'packages',p_packages)
  OR old.evidence IS DISTINCT FROM btrim(p_evidence) OR old.actor IS DISTINCT FROM public.current_profile_id()
  THEN RAISE EXCEPTION 'Request identifier reused' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('already_applied',true);
 END IF;
 INSERT INTO swiftpress_inventory_packages.photo_scopes(branch_id,item_id,base_balance) VALUES(p_branch,p_item,actual) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=p_branch AND item_id=p_item FOR UPDATE;
 IF actual IS DISTINCT FROM p_expected_balance OR s.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'Physical sheet inventory changed' USING ERRCODE='PT409'; END IF;
 PERFORM swiftpress_inventory_packages.photo_count(p_packages,actual);
 -- Existing immutable INSERT trigger emits exactly the existing two private
 -- invalidations in this transaction; replay never inserts a second record.
 INSERT INTO swiftpress_inventory_packages.reconciliations(id,branch_id,item_id,expected_version,payload,evidence,actor)
 VALUES(p_request,p_branch,p_item,p_expected_version,jsonb_build_object('balance',p_expected_balance,'packages',p_packages),btrim(p_evidence),public.current_profile_id());
 UPDATE swiftpress_inventory_packages.photo_scopes SET version=s.version+1,verified=true,base_balance=actual,reconciliation_id=p_request,current_groups=p_packages WHERE branch_id=p_branch AND item_id=p_item;
 RETURN jsonb_build_object('already_applied',false,'version',s.version+1);
END $f$;
CREATE FUNCTION swiftpress_inventory_packages.photo_observe_ledger() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s swiftpress_inventory_packages.photo_scopes%ROWTYPE;e jsonb;next_groups jsonb:='[]';partial_groups jsonb:='[]';
 amount numeric;fraction numeric;remaining numeric;whole numeric;partials numeric;capacity numeric;full_count numeric;leftover numeric;take numeric;is_full boolean;
BEGIN
 IF NOT swiftpress_inventory_packages.photo_supports(NEW.inventory_item_id) THEN RETURN NEW; END IF;
 -- Existing stock writers hold the balance lock; reconciliation uses the same
 -- balance -> scope order. The immutable ledger's unique key prevents replay.
 INSERT INTO swiftpress_inventory_packages.photo_scopes(branch_id,item_id,base_balance)
 VALUES(NEW.branch_id,NEW.inventory_item_id,NEW.quantity_before) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id FOR UPDATE;
 IF s.base_balance IS DISTINCT FROM NEW.quantity_before OR NEW.quantity_before+NEW.quantity_delta<>NEW.quantity_after
 OR NEW.transaction_type<>'automatic_deduction' OR NEW.quantity_delta>=0 OR NEW.order_id IS NULL OR NEW.release_record_id IS NULL
 OR NEW.metadata->>'policy' IS DISTINCT FROM 'provisional_a4_sheet_equivalent'
 OR NEW.metadata->>'is_provisional' IS DISTINCT FROM 'true' THEN s.verified:=false; END IF;
 IF s.verified THEN
  BEGIN
   PERFORM swiftpress_inventory_packages.photo_count(s.current_groups,NEW.quantity_before);
   amount:=-NEW.quantity_delta;
   -- Exhaust partial contents across all groups before opening any whole sheet.
   FOR e IN SELECT value FROM jsonb_array_elements(s.current_groups) LOOP
    whole:=(e->>'whole')::numeric;partials:=(e->>'partial_count')::numeric;remaining:=(e->>'remaining')::numeric;
    IF NOT (e->>'unopened')::boolean AND partials>0 AND amount>0 THEN
     fraction:=remaining-whole;take:=least(amount,fraction);
     -- An aggregate does not identify which of several partial sheets empties.
     IF partials>1 AND take<fraction THEN s.verified:=false;EXIT; END IF;
     amount:=amount-take;remaining:=remaining-take;
     IF take=fraction THEN partials:=0; END IF;
     e:=e||jsonb_build_object('remaining',remaining,'partial_count',partials);
     IF e->>'unit'='sheet' THEN e:=e||jsonb_build_object('count',partials); END IF;
    END IF;
    IF remaining>0 THEN partial_groups:=partial_groups||jsonb_build_array(e); END IF;
   END LOOP;
   IF s.verified THEN
    -- Existing in-use packs/loose sheets precede full packs. Original capacities
    -- remain attached to every derived group; initial payload is never updated.
    FOREACH is_full IN ARRAY ARRAY[false,true] LOOP
     FOR e IN SELECT value FROM jsonb_array_elements(partial_groups) WHERE (value->>'unopened')::boolean=is_full LOOP
      remaining:=(e->>'remaining')::numeric;capacity:=(e->>'capacity')::numeric;
      IF amount=0 THEN next_groups:=next_groups||jsonb_build_array(e);CONTINUE; END IF;
      IF is_full THEN remaining:=remaining*(e->>'count')::numeric; END IF;
      take:=least(amount,remaining);amount:=amount-take;remaining:=remaining-take;
      IF remaining=0 THEN CONTINUE; END IF;
      IF is_full THEN
       full_count:=trunc(remaining/capacity);leftover:=remaining-full_count*capacity;
       IF full_count>0 THEN next_groups:=next_groups||jsonb_build_array(e||jsonb_build_object('count',full_count)); END IF;
       IF leftover=0 THEN CONTINUE; END IF;
       remaining:=leftover;
      END IF;
      whole:=trunc(remaining);partials:=CASE WHEN remaining>whole THEN 1 ELSE 0 END;
      next_groups:=next_groups||jsonb_build_array(e||jsonb_build_object('count',1,'unopened',false,'whole',whole,'partial_count',partials,'remaining',remaining));
     END LOOP;
    END LOOP;
    IF amount<>0 THEN s.verified:=false;
    ELSE PERFORM swiftpress_inventory_packages.photo_count(next_groups,NEW.quantity_after); END IF;
   END IF;
  EXCEPTION WHEN SQLSTATE '22023' THEN s.verified:=false;
  END;
 END IF;
 UPDATE swiftpress_inventory_packages.photo_scopes SET base_balance=NEW.quantity_after,version=s.version+1,
 verified=s.verified,current_groups=CASE WHEN s.verified THEN next_groups ELSE NULL END,last_transaction_id=NEW.id
 WHERE branch_id=NEW.branch_id AND item_id=NEW.inventory_item_id;
 RETURN NEW;
END $f$;
CREATE FUNCTION swiftpress_inventory_packages.photo_presentation(p_branch uuid,p_item uuid,p_balance numeric) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s swiftpress_inventory_packages.photo_scopes%ROWTYPE;r swiftpress_inventory_packages.reconciliations%ROWTYPE;physical jsonb;groups jsonb;valid boolean:=false;
BEGIN
 IF NOT swiftpress_inventory_packages.photo_supports(p_item) THEN RETURN NULL; END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=p_branch AND item_id=p_item;
 IF p_balance=0 THEN
  RETURN jsonb_build_object('contract_version',1,'status','verified','version',coalesce(s.version,0),'whole_sheets',0,'partial_sheets',0,'groups','[]'::jsonb,'verified_at',NULL);
 END IF;
 IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN
   groups:=s.current_groups;physical:=swiftpress_inventory_packages.photo_count(groups,p_balance);valid:=true;
  END IF;
 END IF;
 RETURN jsonb_build_object('contract_version',1,'status',CASE WHEN valid THEN 'verified' ELSE 'unresolved' END,'version',coalesce(s.version,0),
 'whole_sheets',CASE WHEN valid THEN physical->'whole' ELSE NULL END,'partial_sheets',CASE WHEN valid THEN physical->'partial' ELSE NULL END,
 'groups',CASE WHEN valid THEN groups ELSE NULL END,'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END);
END $f$;
CREATE FUNCTION swiftpress_inventory_packages.capacity_details(p_branch uuid,p_item uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 WITH all_batches AS (
 SELECT s.version,b.package_unit::text unit,b.original_capacity,b.unopened,b.active_remaining,r.recorded_at
 FROM swiftpress_inventory_packages.scopes s JOIN swiftpress_inventory_packages.batches b ON b.branch_id=s.branch_id AND b.item_id=s.item_id AND b.epoch=s.epoch
 LEFT JOIN swiftpress_inventory_packages.reconciliations r ON r.id=b.reconciliation_id WHERE s.branch_id=p_branch AND s.item_id=p_item AND s.verified
 UNION ALL
 SELECT s.version,'bottle',b.original_capacity,b.unopened,b.active_remaining,r.recorded_at
 FROM swiftpress_ink_bottles.scopes s JOIN swiftpress_ink_bottles.batches b ON b.branch_id=s.branch_id AND b.item_id=s.item_id AND b.epoch=s.epoch
 LEFT JOIN swiftpress_ink_bottles.reconciliations r ON r.id=b.reconciliation_id JOIN public.inventory_items i ON i.id=s.item_id
 WHERE s.branch_id=p_branch AND s.item_id=p_item AND s.verified AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink')),
 groups AS (SELECT version,unit,original_capacity,sum(unopened) unopened,count(*) FILTER(WHERE active_remaining>0) opened_count,
 sum(active_remaining) opened_base,max(recorded_at) verified_at FROM all_batches WHERE unopened>0 OR active_remaining>0 GROUP BY version,unit,original_capacity)
 SELECT CASE WHEN count(*)=0 OR count(*)>100 THEN NULL ELSE jsonb_build_object('contract_version',1,'version',max(version),'verified_at',max(verified_at),
 'capacities',jsonb_agg(jsonb_build_object('unit',unit,'capacity',original_capacity::numeric(14,4)::text,'unopened',unopened,'opened_count',opened_count,'opened_base',opened_base::numeric(14,4)::text) ORDER BY unit,original_capacity NULLS LAST)) END FROM groups
$f$;
REVOKE ALL ON FUNCTION swiftpress_inventory_packages.photo_supports(uuid),swiftpress_inventory_packages.photo_count(jsonb,numeric),
 swiftpress_inventory_packages.reconcile_photo(uuid,uuid,numeric,bigint,jsonb,text,uuid),swiftpress_inventory_packages.photo_observe_ledger(),
 swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric),swiftpress_inventory_packages.capacity_details(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric),swiftpress_inventory_packages.capacity_details(uuid,uuid) TO swiftpress_function_owner;
DO $route$
DECLARE definition text;anchor text:=$anchor$ PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);$anchor$;
BEGIN
 definition:=pg_get_functiondef('public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Reconciliation anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,$new$ IF swiftpress_inventory_packages.photo_supports(p_item) THEN
  RETURN swiftpress_inventory_packages.reconcile_photo(p_branch,p_item,p_expected_balance,p_expected_version,p_packages,p_evidence,p_request);
 END IF;
$new$||anchor);
END $route$;
GRANT USAGE ON SCHEMA swiftpress_inventory_packages TO postgres;
GRANT EXECUTE ON FUNCTION swiftpress_inventory_packages.photo_observe_ledger() TO postgres;
RESET ROLE;
CREATE TRIGGER photo_physical_inventory AFTER INSERT ON public.inventory_transactions FOR EACH ROW EXECUTE FUNCTION swiftpress_inventory_packages.photo_observe_ledger();
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE EXECUTE ON FUNCTION swiftpress_inventory_packages.photo_observe_ledger() FROM postgres;
REVOKE USAGE ON SCHEMA swiftpress_inventory_packages FROM postgres;
RESET ROLE;
REVOKE REFERENCES(branch_id,inventory_item_id) ON public.branch_inventory FROM swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_function_owner;
DO $read$
DECLARE definition text;anchor text:=$anchor$'logical_packages',swiftpress_inventory_packages.presentation(balance.branch_id,item.id,balance.quantity_on_hand)$anchor$;
BEGIN
 definition:=pg_get_functiondef('public.get_branch_inventory()'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Branch read anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,anchor||$new$,'logical_photo_paper',swiftpress_inventory_packages.photo_presentation(balance.branch_id,item.id,balance.quantity_on_hand),'physical_package_details',swiftpress_inventory_packages.capacity_details(balance.branch_id,item.id)$new$);
END $read$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
DO $read$
DECLARE definition text;anchor text:=$anchor$'logical_packages',swiftpress_inventory_packages.presentation(x.branch_id,x.inventory_item_id,x.quantity_on_hand)$anchor$;
BEGIN
 definition:=pg_get_functiondef('public.get_super_admin_inventory(uuid)'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Super read anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,anchor||$new$,'logical_photo_paper',swiftpress_inventory_packages.photo_presentation(x.branch_id,x.inventory_item_id,x.quantity_on_hand),'physical_package_details',swiftpress_inventory_packages.capacity_details(x.branch_id,x.inventory_item_id)$new$);
END $read$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner,swiftpress_function_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM photo_prior LOOP
  IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_members) UNION ALL (SELECT * FROM photo_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Owner membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM photo_functions old JOIN pg_proc p ON p.oid=old.oid WHERE CASE WHEN p.oid IN
 ('public.get_branch_inventory()'::regprocedure,'public.get_super_admin_inventory(uuid)'::regprocedure,'public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)'::regprocedure)
 THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.metadata END) THEN RAISE EXCEPTION 'Protected function drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM photo_tables old JOIN pg_class c ON c.oid=old.oid WHERE (c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) IS DISTINCT FROM (old.relowner,old.relacl,old.relrowsecurity,old.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM photo_columns old JOIN pg_attribute a ON a.attrelid=old.attrelid AND a.attnum=old.attnum WHERE a.attacl IS DISTINCT FROM old.attacl)
 OR EXISTS(SELECT 1 FROM photo_schemas old JOIN pg_namespace n ON n.oid=old.oid WHERE (n.nspowner,n.nspacl) IS DISTINCT FROM (old.nspowner,old.nspacl))
 OR (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>43 THEN RAISE EXCEPTION 'Protected table or ACL drift' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
