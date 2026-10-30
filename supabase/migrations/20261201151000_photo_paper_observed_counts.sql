-- QA-01: persist observed counts independently of exact usable-paper evidence.
-- Existing exact reconciliation, release formulas and ledger observers are untouched.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE qa_photo_members ON COMMIT DROP AS TABLE pg_auth_members;
CREATE TEMP TABLE qa_photo_prior ON COMMIT DROP AS
 SELECT m.set_option FROM pg_auth_members m WHERE m.roleid='swiftpress_super_admin_inventory_owner'::regrole
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole;
CREATE TEMP TABLE qa_photo_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE qa_photo_schema ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace WHERE nspname IN ('public','swiftpress_inventory_packages');
CREATE TEMP TABLE qa_photo_scopes ON COMMIT DROP AS TABLE swiftpress_inventory_packages.photo_scopes;
CREATE TEMP TABLE qa_photo_history ON COMMIT DROP AS TABLE swiftpress_inventory_packages.reconciliations;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure
 AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
 AND md5(replace(prosrc,E'\r\n',E'\n'))='5082e72ab9de26463e80f35c86570817')
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_inventory_owner' AND
 (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR rolcreatedb OR rolcreaterole OR has_schema_privilege(rolname,'public','CREATE')))
 THEN RAISE EXCEPTION 'Reviewed Photo Paper prerequisite differs' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
CREATE FUNCTION swiftpress_inventory_packages.photo_observed_count(p_counts jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $f$
DECLARE e jsonb;k text;cap numeric;n numeric;w numeric;c numeric;whole numeric:=0;partial numeric:=0;is_full boolean;
BEGIN
 IF jsonb_typeof(p_counts) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Physical counts required' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(p_counts)>100 THEN RAISE EXCEPTION 'At most 100 count entries' USING ERRCODE='22023'; END IF;
 FOR e IN SELECT value FROM jsonb_array_elements(p_counts) LOOP
  IF jsonb_typeof(e) IS DISTINCT FROM 'object' OR NOT e ?& ARRAY['unit','capacity','count','unopened','whole','partial_count']
  OR e-'unit'-'capacity'-'count'-'unopened'-'whole'-'partial_count'<>'{}'::jsonb
  OR jsonb_typeof(e->'unit') IS DISTINCT FROM 'string' OR e->>'unit' NOT IN ('pack','sheet')
  OR jsonb_typeof(e->'unopened') IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'Malformed observed count' USING ERRCODE='22023'; END IF;
  FOREACH k IN ARRAY ARRAY['capacity','count','whole','partial_count'] LOOP
   IF jsonb_typeof(e->k) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'Whole physical counts required' USING ERRCODE='22023'; END IF;
  END LOOP;
  cap:=(e->>'capacity')::numeric;n:=(e->>'count')::numeric;w:=(e->>'whole')::numeric;c:=(e->>'partial_count')::numeric;is_full:=(e->>'unopened')::boolean;
  IF cap<1 OR cap>9999999999 OR cap<>trunc(cap) OR n<1 OR n>9999999999 OR n<>trunc(n)
  OR w<0 OR w>9999999999 OR w<>trunc(w) OR c<0 OR c>9999999999 OR c<>trunc(c)
  OR (e->>'unit'='sheet' AND cap<>1) THEN RAISE EXCEPTION 'Invalid observed counts' USING ERRCODE='22023'; END IF;
  IF is_full THEN
   IF w<>cap OR c<>0 THEN RAISE EXCEPTION 'Invalid is_full count' USING ERRCODE='22023'; END IF;
   whole:=whole+w*n;
  ELSE
   IF w+c=0 OR (e->>'unit'='pack' AND (n<>1 OR w+c>cap)) OR (e->>'unit'='sheet' AND (w<>0 OR n<>c))
   THEN RAISE EXCEPTION 'Invalid opened count' USING ERRCODE='22023'; END IF;
   whole:=whole+w;partial:=partial+c;
  END IF;
  IF whole>999999999999 OR partial>999999999999 THEN RAISE EXCEPTION 'Observed count limit exceeded' USING ERRCODE='22023'; END IF;
 END LOOP;
 RETURN jsonb_build_object('whole',whole,'partial',partial);
END $f$;
CREATE FUNCTION public.record_photo_paper_count(p_branch uuid,p_item uuid,p_expected_balance numeric,p_expected_version bigint,p_counts jsonb,p_evidence text,p_request uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE actual numeric;s swiftpress_inventory_packages.photo_scopes%ROWTYPE;old swiftpress_inventory_packages.reconciliations%ROWTYPE;
 observed jsonb;payload jsonb;exact boolean;exact_groups jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR p_expected_version IS NULL OR p_expected_version<0 OR p_expected_balance IS NULL OR p_expected_balance<0
 OR p_expected_balance>9999999999.9999 OR p_expected_balance<>round(p_expected_balance,4)
 OR nullif(btrim(p_evidence),'') IS NULL OR length(p_evidence)>2000 THEN RAISE EXCEPTION 'Explicit physical count required' USING ERRCODE='22023'; END IF;
 observed:=swiftpress_inventory_packages.photo_observed_count(p_counts);
 PERFORM public.swiftpress_mr03_lock_restock_item_unit(p_item);
 IF NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE id=p_item AND is_active AND base_unit='sheet'
 AND code IN ('a4_glossy_photo_paper','a4_matte_photo_paper')) THEN RAISE EXCEPTION 'Active photo-paper item required' USING ERRCODE='22023'; END IF;
 SELECT quantity_on_hand INTO actual FROM public.branch_inventory WHERE branch_id=p_branch AND inventory_item_id=p_item FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Inventory unavailable' USING ERRCODE='P0002'; END IF;
 payload:=jsonb_build_object('photo_count_contract',1,'balance',p_expected_balance,'counts',p_counts);
 SELECT * INTO old FROM swiftpress_inventory_packages.reconciliations WHERE id=p_request;
 IF FOUND THEN
  IF old.branch_id IS DISTINCT FROM p_branch OR old.item_id IS DISTINCT FROM p_item OR old.expected_version IS DISTINCT FROM p_expected_version
  OR old.payload IS DISTINCT FROM payload OR old.evidence IS DISTINCT FROM btrim(p_evidence) OR old.actor IS DISTINCT FROM public.current_profile_id()
  THEN RAISE EXCEPTION 'Request identifier reused' USING ERRCODE='23505'; END IF;
  RETURN jsonb_build_object('already_applied',true);
 END IF;
 INSERT INTO swiftpress_inventory_packages.photo_scopes(branch_id,item_id,base_balance) VALUES(p_branch,p_item,actual) ON CONFLICT DO NOTHING;
 SELECT * INTO s FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=p_branch AND item_id=p_item FOR UPDATE;
 IF actual IS DISTINCT FROM p_expected_balance OR s.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'Physical sheet inventory changed' USING ERRCODE='PT409'; END IF;
 exact:=(observed->>'partial')::numeric=0 AND (observed->>'whole')::numeric=actual;
 IF exact THEN
  SELECT coalesce(jsonb_agg(e||jsonb_build_object('remaining',CASE WHEN (e->>'unopened')::boolean THEN (e->>'capacity')::numeric ELSE (e->>'whole')::numeric END) ORDER BY ordinal),'[]'::jsonb)
  INTO exact_groups FROM jsonb_array_elements(p_counts) WITH ORDINALITY AS entries(e,ordinal);
  PERFORM swiftpress_inventory_packages.photo_count(exact_groups,actual);
 END IF;
 -- Same immutable history and transactional invalidation trigger as exact counts.
 INSERT INTO swiftpress_inventory_packages.reconciliations(id,branch_id,item_id,expected_version,payload,evidence,actor)
 VALUES(p_request,p_branch,p_item,p_expected_version,payload,btrim(p_evidence),public.current_profile_id());
 UPDATE swiftpress_inventory_packages.photo_scopes SET version=s.version+1,verified=exact,base_balance=actual,reconciliation_id=p_request,
 current_groups=CASE WHEN exact THEN exact_groups ELSE NULL END WHERE branch_id=p_branch AND item_id=p_item;
 RETURN jsonb_build_object('already_applied',false,'version',s.version+1);
END $f$;
CREATE OR REPLACE FUNCTION swiftpress_inventory_packages.photo_presentation(p_branch uuid,p_item uuid,p_balance numeric) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s swiftpress_inventory_packages.photo_scopes%ROWTYPE;r swiftpress_inventory_packages.reconciliations%ROWTYPE;physical jsonb;groups jsonb;valid boolean:=false;observation jsonb;observed jsonb;
BEGIN
 IF NOT swiftpress_inventory_packages.photo_supports(p_item) THEN RETURN NULL; END IF;
 SELECT * INTO s FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=p_branch AND item_id=p_item;
 SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
 IF FOUND AND r.payload->>'photo_count_contract'='1' THEN
  observed:=swiftpress_inventory_packages.photo_observed_count(r.payload->'counts');
  observation:=jsonb_build_object('request_id',r.id,'version',r.expected_version+1,'groups',r.payload->'counts',
   'whole_sheets',observed->'whole','partial_sheets',observed->'partial','recorded_balance',r.payload->'balance','recorded_at',r.recorded_at);
 END IF;
 IF p_balance=0 AND NOT (s.verified IS FALSE AND observation IS NOT NULL) THEN
  RETURN jsonb_build_object('contract_version',1,'status','verified','version',coalesce(s.version,0),'whole_sheets',0,'partial_sheets',0,'groups','[]'::jsonb,'verified_at',NULL,'count_contract_version',1,'observation',observation);
 END IF;
 IF s.verified AND s.base_balance=p_balance THEN
  SELECT * INTO r FROM swiftpress_inventory_packages.reconciliations WHERE id=s.reconciliation_id AND branch_id=p_branch AND item_id=p_item;
  IF FOUND AND r.expected_version+1<=s.version THEN
   groups:=s.current_groups;physical:=swiftpress_inventory_packages.photo_count(groups,p_balance);valid:=true;
  END IF;
 END IF;
 RETURN jsonb_build_object('contract_version',1,'status',CASE WHEN valid THEN 'verified' ELSE 'unresolved' END,'version',coalesce(s.version,0),
 'whole_sheets',CASE WHEN valid THEN physical->'whole' ELSE NULL END,'partial_sheets',CASE WHEN valid THEN physical->'partial' ELSE NULL END,
 'groups',CASE WHEN valid THEN groups ELSE NULL END,'verified_at',CASE WHEN valid THEN r.recorded_at ELSE NULL END,'count_contract_version',1,'observation',observation);
END $f$;
REVOKE ALL ON FUNCTION swiftpress_inventory_packages.photo_observed_count(jsonb) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.record_photo_paper_count(uuid,uuid,numeric,bigint,jsonb,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_photo_paper_count(uuid,uuid,numeric,bigint,jsonb,text,uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
DO $restore$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM qa_photo_prior) THEN REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;
 ELSIF NOT (SELECT set_option FROM qa_photo_prior) THEN GRANT swiftpress_super_admin_inventory_owner TO postgres WITH SET FALSE GRANTED BY postgres; END IF;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM qa_photo_members) UNION ALL (SELECT * FROM qa_photo_members EXCEPT SELECT * FROM pg_auth_members))
 THEN RAISE EXCEPTION 'Photo count owner membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM qa_photo_functions old JOIN pg_proc p ON p.oid=old.oid WHERE CASE WHEN p.oid='swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)'::regprocedure
 THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.metadata END)
 OR EXISTS(SELECT 1 FROM qa_photo_schema old JOIN pg_namespace n ON n.oid=old.oid WHERE n.nspacl IS DISTINCT FROM old.nspacl)
 THEN RAISE EXCEPTION 'Protected metadata drift' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT * FROM swiftpress_inventory_packages.photo_scopes EXCEPT SELECT * FROM qa_photo_scopes) UNION ALL (SELECT * FROM qa_photo_scopes EXCEPT SELECT * FROM swiftpress_inventory_packages.photo_scopes))
 OR EXISTS((SELECT * FROM swiftpress_inventory_packages.reconciliations EXCEPT SELECT * FROM qa_photo_history) UNION ALL (SELECT * FROM qa_photo_history EXCEPT SELECT * FROM swiftpress_inventory_packages.reconciliations))
 THEN RAISE EXCEPTION 'Existing physical evidence changed' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
