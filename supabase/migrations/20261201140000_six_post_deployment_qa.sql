-- F-04/F-05. Additive proposal; no inventory quantity or Auth-table writes.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE followup_members ON COMMIT DROP AS TABLE pg_auth_members;
CREATE TEMP TABLE followup_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE followup_tables ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class
 WHERE oid IN ('public.branches'::regclass,'public.profiles'::regclass,'realtime.messages'::regclass,'swiftpress_inventory_packages.reconciliations'::regclass);
CREATE TEMP TABLE followup_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace WHERE nspname IN ('auth','public','realtime','swiftpress_inventory_packages');
CREATE TEMP TABLE followup_prior ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_mr05_broadcast_owner','swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner','swiftpress_super_admin_inventory_owner');
DO $guard$
BEGIN
 IF to_regclass('swiftpress_inventory_packages.reconciliations') IS NULL OR
 NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_staff_operational_status(uuid,uuid)'::regprocedure
 AND pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
 AND md5(replace(prosrc,E'\r\n',E'\n'))='141112c7bb8c7f2a80ee1c5590928b5c') OR
 NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_super_admin_staff_management()'::regprocedure
 AND pg_get_userbyid(proowner)='swiftpress_super_admin_staff_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']
 AND md5(replace(prosrc,E'\r\n',E'\n'))='ff1f81dd8bbb32221811daebd9c3225b') OR
 NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_mr05_emit(text,text,text)'::regprocedure
 AND pg_get_userbyid(proowner)='swiftpress_mr05_broadcast_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog'])
 THEN RAISE EXCEPTION 'Reviewed 277-migration contracts required' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_mr05_broadcast_owner','swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner')
 AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR has_schema_privilege(rolname,'public','CREATE'))) THEN
 RAISE EXCEPTION 'Unsafe follow-up owner authority' USING ERRCODE='55000'; END IF;
 IF NOT has_schema_privilege('swiftpress_mr05_broadcast_owner','realtime','USAGE') OR
 NOT has_column_privilege('swiftpress_mr05_broadcast_owner','realtime.messages','payload','INSERT') OR
 NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime' AND tablename='messages' AND policyname='swiftpress_mr05_emitter_insert') THEN
 RAISE EXCEPTION 'Existing MR-05 producer authority required' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_mr05_broadcast_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner,swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_mr05_broadcast_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
CREATE FUNCTION public.swiftpress_package_reconciliation_event() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE message_id uuid;topic_name text;
BEGIN
 -- Immutable request INSERT occurs once; replay creates no row or second event.
 -- Use exactly MR-05's existing column INSERT grant and RLS payload contract.
 -- No SELECT/RETURNING privilege is needed and delivery errors are not swallowed.
 -- Both invalidations roll back with any later reconciliation failure.
 FOREACH topic_name IN ARRAY ARRAY['swiftpress:branch:'||NEW.branch_id,'swiftpress:super'] LOOP
  message_id:=gen_random_uuid();
  INSERT INTO realtime.messages(id,payload,event,topic,private,extension)
  VALUES(message_id,jsonb_build_object('id',message_id,'feature','inventory','event_id',NEW.id),
   'invalidate',topic_name,true,'broadcast');
 END LOOP;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_package_reconciliation_event() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_package_reconciliation_event() TO postgres;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
GRANT USAGE ON SCHEMA swiftpress_inventory_packages TO postgres;
GRANT TRIGGER ON swiftpress_inventory_packages.reconciliations TO postgres;
RESET ROLE;
CREATE TRIGGER package_reconciliation_invalidate AFTER INSERT ON swiftpress_inventory_packages.reconciliations
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_package_reconciliation_event();
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
REVOKE TRIGGER ON swiftpress_inventory_packages.reconciliations FROM postgres;
REVOKE USAGE ON SCHEMA swiftpress_inventory_packages FROM postgres;
RESET ROLE;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_package_reconciliation_event() FROM postgres;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
CREATE FUNCTION public.reconcile_staff_onboarding(p_profile uuid,p_branch uuid,p_expected jsonb,p_mode text,p_generation uuid,p_evidence text) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b record;c jsonb;audit jsonb;next_state jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_mode IS NULL OR p_mode NOT IN ('confirm_legacy','recover') OR nullif(btrim(p_evidence),'') IS NULL OR length(p_evidence)>2000 THEN
 RAISE EXCEPTION 'Explicit historical reconciliation evidence required' USING ERRCODE='22023'; END IF;
 SELECT staff_onboarding INTO b FROM public.branches WHERE id=p_branch FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active)
 OR (SELECT count(*) FROM public.profiles WHERE branch_id=p_branch AND role='branch_admin' AND is_active)<>1 THEN
 RAISE EXCEPTION 'Current assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 IF b.staff_onboarding IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Onboarding assignment changed' USING ERRCODE='PT409'; END IF;
 c:=b.staff_onboarding->'current';
 IF c IS NOT NULL AND c<>'{}'::jsonb AND c->>'profile_id' IS DISTINCT FROM p_profile::text THEN
 RAISE EXCEPTION 'Current assignment differs' USING ERRCODE='PT409'; END IF;
 IF p_mode='confirm_legacy' THEN
  IF b.staff_onboarding ? 'legacy_confirmation' THEN RAISE EXCEPTION 'Legacy confirmation already recorded' USING ERRCODE='23505'; END IF;
  IF p_generation IS NOT NULL OR b.staff_onboarding->>'state' IN ('pending','suspended') OR c->>'invitation_required'='true' OR c ? 'completed_at' THEN
   RAISE EXCEPTION 'Invitation completion cannot be replaced by legacy attestation' USING ERRCODE='22023'; END IF;
  audit:=jsonb_build_object('profile_id',p_profile,'actor',public.current_profile_id(),'confirmed_at',clock_timestamp(),'evidence',btrim(p_evidence));
  next_state:=public.swiftpress_staff_onboarding_assignment(b.staff_onboarding,p_profile,NULL);
  next_state:=jsonb_set(next_state,'{history}',coalesce(next_state->'history','[]'::jsonb)||jsonb_build_array(jsonb_build_object('legacy_confirmation',audit)));
  UPDATE public.branches SET staff_onboarding=next_state||jsonb_build_object('legacy_confirmation',audit) WHERE id=p_branch;
 ELSE
  IF p_generation IS NULL THEN RAISE EXCEPTION 'Fresh recovery generation required' USING ERRCODE='22023'; END IF;
  -- Begin a new protected generation, archiving all prior acceptance evidence.
  audit:=jsonb_build_object('profile_id',p_profile,'generation',p_generation,'actor',public.current_profile_id(),'requested_at',clock_timestamp(),'evidence',btrim(p_evidence));
  next_state:=public.swiftpress_staff_onboarding_assignment(b.staff_onboarding,p_profile,p_generation);
  next_state:=jsonb_set(next_state,'{history}',coalesce(next_state->'history','[]'::jsonb)||jsonb_build_array(jsonb_build_object('recovery_authorization',audit)));
  UPDATE public.branches SET staff_onboarding=next_state||
   jsonb_build_object('recovery_history',coalesce(staff_onboarding->'recovery_history','[]'::jsonb)||CASE WHEN staff_onboarding ? 'recovery' THEN jsonb_build_array(staff_onboarding->'recovery') ELSE '[]'::jsonb END||CASE WHEN staff_onboarding ? 'legacy_confirmation' THEN jsonb_build_array(jsonb_build_object('legacy_confirmation',staff_onboarding->'legacy_confirmation')) ELSE '[]'::jsonb END,
   'recovery',audit) WHERE id=p_branch;
 END IF;
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION public.reconcile_staff_onboarding(uuid,uuid,jsonb,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reconcile_staff_onboarding(uuid,uuid,jsonb,text,uuid,text) TO authenticated;
CREATE FUNCTION public.verify_staff_recovery_generation(p_profile uuid,p_generation uuid) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role') IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Trusted server required' USING ERRCODE='42501'; END IF;
 RETURN EXISTS(SELECT 1 FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id
 WHERE p.id=p_profile AND p.role='branch_admin' AND p.is_active
 AND b.staff_onboarding->'current'->>'profile_id'=p.id::text AND b.staff_onboarding->'current'->>'generation'=p_generation::text
 AND b.staff_onboarding->'recovery'->>'generation'=p_generation::text AND b.staff_onboarding->'recovery'->>'profile_id'=p.id::text);
END $f$;
REVOKE ALL ON FUNCTION public.verify_staff_recovery_generation(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.verify_staff_recovery_generation(uuid,uuid) TO service_role;
CREATE FUNCTION public.swiftpress_staff_onboarding_record(p_branch uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT staff_onboarding FROM public.branches WHERE id=p_branch
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_staff_onboarding_record(uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_staff_onboarding_record(uuid) TO swiftpress_super_admin_staff_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_staff_owner;
DO $directory$
DECLARE definition text;anchor text:=$a$'is_active',p.is_active,'operational_status',p.operational_status$a$;
BEGIN
 definition:=pg_get_functiondef('public.get_super_admin_staff_management()'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Staff projection anchor differs' USING ERRCODE='55000'; END IF;
 IF (length(definition)-length(replace(definition,'SELECT p.*,b.name AS branch_name','')))/length('SELECT p.*,b.name AS branch_name')<>1 THEN RAISE EXCEPTION 'Staff assignment anchor differs' USING ERRCODE='55000'; END IF;
 definition:=replace(definition,'SELECT p.*,b.name AS branch_name','SELECT p.*,public.swiftpress_staff_onboarding_record(b.id) AS onboarding_record,b.name AS branch_name');
 EXECUTE replace(definition,anchor,anchor||$new$,
 'onboarding_record',p.onboarding_record,
 'onboarding_classification',CASE
 WHEN p.operational_status IN ('pending_invitation','pending_setup') THEN p.operational_status
 WHEN p.onboarding_record->'current'->>'profile_id'=p.id::text AND p.onboarding_record->'current' ? 'completed_at' THEN 'completed'
 WHEN p.onboarding_record->'legacy_confirmation'->>'profile_id'=p.id::text THEN 'legacy_confirmed'
 ELSE 'legacy_unresolved' END$new$);
END $directory$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr05_broadcast_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM followup_prior LOOP
 IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
 ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM followup_members) UNION ALL (SELECT * FROM followup_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Follow-up membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM followup_metadata old JOIN pg_proc p ON p.oid=old.oid WHERE
 CASE WHEN p.oid='public.get_super_admin_staff_management()'::regprocedure THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.metadata END) THEN RAISE EXCEPTION 'Protected routine drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM followup_tables old JOIN pg_class c ON c.oid=old.oid WHERE ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) IS DISTINCT FROM ROW(old.relowner,old.relacl,old.relrowsecurity,old.relforcerowsecurity)) OR
 EXISTS(SELECT 1 FROM followup_schemas old JOIN pg_namespace n ON n.oid=old.oid WHERE n.nspacl IS DISTINCT FROM old.nspacl) THEN RAISE EXCEPTION 'Protected ACL or RLS drift' USING ERRCODE='55000'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>43 THEN RAISE EXCEPTION 'Public table drift' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
