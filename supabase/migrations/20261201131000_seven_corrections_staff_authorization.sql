-- LOCAL ONLY: current staff directory and protected invitation authorization. No Auth grants or historical backfill.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE seven_staff_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p) AS metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE seven_staff_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE seven_staff_prior ON COMMIT DROP AS SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole WHERE r.rolname IN ('swiftpress_function_owner','swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner');
DO $guard$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('public.swiftpress_staff_onboarding_assignment(jsonb,uuid,uuid)','swiftpress_super_admin_branch_owner','5f6a3f5ac16cbd0ee978c0b4be242bd3'),
 ('public.swiftpress_bind_staff_invitation_generation(uuid,uuid,uuid)','swiftpress_super_admin_branch_owner','47fa672eb193fd3c6ea70abbec382d13'),
 ('public.create_branch_with_invited_admin(text,text,uuid,text,uuid)','swiftpress_super_admin_branch_owner','e722f5225ff9af20e0969194e723b3db'),
 ('public.deactivate_branch_admin(uuid)','swiftpress_super_admin_staff_owner','a78d3b2428bb586648e581b316ef3cfd'),
 ('public.current_profile_id()','swiftpress_function_owner','5b4e37e39b67e6518223e19cc8ba256e'),
 ('public.current_user_role()','swiftpress_function_owner','b1b1456da06dd15532815b94b4467cf5'),
 ('public.current_branch_id()','swiftpress_function_owner','dc657313631e15241af461a34d9b3532'),
 ('public.get_super_admin_staff_management()','swiftpress_super_admin_staff_owner','f4055861ddf1ef399f9024182be9c3cc'),
 ('public.swiftpress_record_staff_onboarding(uuid,uuid,uuid,uuid,text)','swiftpress_super_admin_branch_owner','c2d9a6c187ccdaa93808e2cb8ca3c7e3')) x(signature,owner_name,hash) LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure(r.signature) AND pg_get_userbyid(proowner)=r.owner_name AND prosecdef=(r.signature<>'public.swiftpress_staff_onboarding_assignment(jsonb,uuid,uuid)') AND proconfig=ARRAY['search_path=pg_catalog']::text[] AND md5(replace(prosrc,E'\r\n',E'\n'))=r.hash) THEN RAISE EXCEPTION 'Staff prerequisite differs: %',r.signature USING ERRCODE='55000'; END IF;
 END LOOP;
 -- Historical unmarked replacement assignments cannot be classified from profile activity.
 IF EXISTS(SELECT 1 FROM public.branches WHERE staff_onboarding->'current' IS NOT NULL AND staff_onboarding->'current'<>'{}'::jsonb AND staff_onboarding->>'state' IN ('legacy','completed') AND NOT staff_onboarding->'current' ? 'invitation_required' AND NOT staff_onboarding->'current' ? 'completed_at') THEN
 RAISE EXCEPTION 'Ambiguous historical staff assignment requires Architecture review' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM public.branches b WHERE b.staff_onboarding IS NULL
 AND NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.branch_id=b.id AND p.role='branch_admin' AND p.is_active)
 AND (SELECT count(*) FROM public.profiles p WHERE p.branch_id=b.id AND p.role='branch_admin' AND p.staff_replaced_at IS NULL)>1) THEN
 RAISE EXCEPTION 'Ambiguous historical inactive staff assignment requires Architecture review' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner') AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR has_schema_privilege(rolname,'public','CREATE'))) THEN RAISE EXCEPTION 'Unsafe staff owner authority' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_staff_onboarding_assignment(p_previous jsonb,p_profile uuid,p_generation uuid) RETURNS jsonb
LANGUAGE sql VOLATILE SET search_path=pg_catalog AS $f$
 SELECT jsonb_build_object('state',coalesce(p_previous->>'state','legacy'),
 'history',coalesce(p_previous->'history','[]'::jsonb)||CASE WHEN coalesce(p_previous->'current','{}'::jsonb)<>'{}'::jsonb
  THEN jsonb_build_array((p_previous->'current')||jsonb_build_object('revoked_at',clock_timestamp())) ELSE '[]'::jsonb END,
 'current',jsonb_build_object('profile_id',p_profile,'generation',coalesce(p_generation,gen_random_uuid()),'assigned_at',clock_timestamp(),'invitation_required',p_generation IS NOT NULL))
$f$;
CREATE OR REPLACE FUNCTION public.swiftpress_bind_staff_invitation_generation(p_branch uuid,p_profile uuid,p_generation uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 SELECT staff_onboarding INTO b FROM public.branches WHERE id=p_branch FOR UPDATE;
 IF NOT FOUND OR p_generation IS NULL OR b.staff_onboarding->'current'->>'profile_id' IS DISTINCT FROM p_profile::text
 OR b.staff_onboarding->'current' ? 'accepted_at'
 OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active) THEN
  RAISE EXCEPTION 'Fresh current invitation assignment required' USING ERRCODE='42501'; END IF;
 UPDATE public.branches SET staff_onboarding=jsonb_set(jsonb_set(staff_onboarding,'{current,generation}',to_jsonb(p_generation)),'{current,invitation_required}','true'::jsonb) WHERE id=p_branch;
END $f$;
CREATE OR REPLACE FUNCTION public.create_branch_with_invited_admin(p_branch_name text,p_branch_address text,p_branch_admin_profile_id uuid,p_branch_admin_full_name text,p_invitation_generation uuid) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_invitation_generation IS NULL THEN RAISE EXCEPTION 'Explicit invitation generation required' USING ERRCODE='22023'; END IF;
 b:=public.create_branch_with_admin(p_branch_name,p_branch_address,p_branch_admin_profile_id,p_branch_admin_full_name);
 UPDATE public.branches SET staff_onboarding=jsonb_set(jsonb_set(staff_onboarding,'{current,generation}',to_jsonb(p_invitation_generation)),'{current,invitation_required}','true'::jsonb) WHERE id=b;
 RETURN b;
END $f$;
CREATE OR REPLACE FUNCTION public.swiftpress_record_staff_onboarding(p_profile_id uuid,p_branch_id uuid,p_generation uuid,p_session_id uuid,p_event text) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b record; c jsonb; sid uuid;
BEGIN
 IF (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role') IS DISTINCT FROM 'service_role' THEN
  RAISE EXCEPTION 'Trusted onboarding server required' USING ERRCODE='42501'; END IF;
 IF p_profile_id IS NULL OR p_branch_id IS NULL OR p_session_id IS NULL OR p_event IS NULL
 OR p_event NOT IN ('accepted','check_setup','setup','check_finish','signout','login') THEN
  RAISE EXCEPTION 'Invalid onboarding event' USING ERRCODE='22023'; END IF;
 SELECT id,is_active,staff_onboarding INTO b FROM public.branches WHERE id=p_branch_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Assigned branch unavailable' USING ERRCODE='42501'; END IF;
 -- Protected assignment/deactivation writers already serialize on the branch lock above.
 PERFORM 1 FROM public.profiles WHERE id=p_profile_id AND branch_id=b.id AND role='branch_admin' AND is_active;
 IF NOT FOUND OR (SELECT count(*) FROM public.profiles WHERE branch_id=b.id AND role='branch_admin' AND is_active)<>1 THEN
  RAISE EXCEPTION 'Current assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 -- Legacy/operational logins never infer historical onboarding or auto-reactivate.
 IF p_event='login' AND (b.staff_onboarding IS NULL OR
 (b.staff_onboarding->'current'->>'profile_id'=p_profile_id::text AND
  (b.staff_onboarding->'current'->>'invitation_required'='false' AND b.staff_onboarding->>'state' IN ('legacy','completed')
   OR b.staff_onboarding->'current' ? 'completed_at'))) THEN RETURN false; END IF;
 c:=b.staff_onboarding->'current';
 IF c IS NULL OR p_generation IS NULL OR c->>'generation' IS DISTINCT FROM p_generation::text
 OR c->>'profile_id' IS DISTINCT FROM p_profile_id::text THEN
  RAISE EXCEPTION 'Invitation generation or assignment changed' USING ERRCODE='PT409'; END IF;
 IF p_event='accepted' THEN
  IF c ? 'accepted_session_id' AND c->>'accepted_session_id'<>p_session_id::text THEN
   RAISE EXCEPTION 'Invitation already accepted in another session' USING ERRCODE='55000'; END IF;
  IF NOT c ? 'accepted_session_id' THEN c:=c||jsonb_build_object('accepted_session_id',p_session_id,'accepted_at',clock_timestamp()); END IF;
 ELSE
  sid:=(c->>'accepted_session_id')::uuid;
  IF sid IS NULL THEN RAISE EXCEPTION 'Verified invitation required' USING ERRCODE='42501'; END IF;
  IF p_event IN ('check_setup','setup','check_finish','signout') AND (sid<>p_session_id OR (c->>'accepted_at')::timestamptz<clock_timestamp()-interval '10 minutes') THEN
   RAISE EXCEPTION 'Verified invitation session expired or changed' USING ERRCODE='42501'; END IF;
  IF p_event='setup' THEN
   IF NOT c ? 'setup_at' THEN c:=c||jsonb_build_object('setup_at',clock_timestamp()); END IF;
  ELSIF p_event IN ('check_finish','signout','login') THEN
   IF NOT c ? 'setup_at' THEN RAISE EXCEPTION 'Completed password setup required' USING ERRCODE='42501'; END IF;
   IF p_event='signout' THEN
    IF NOT c ? 'signed_out_at' THEN c:=c||jsonb_build_object('signed_out_at',clock_timestamp()); END IF;
   ELSIF p_event='login' THEN
    IF sid=p_session_id OR NOT c ? 'signed_out_at' THEN RAISE EXCEPTION 'Separate normal password login after sign-out required' USING ERRCODE='42501'; END IF;
    IF b.staff_onboarding->>'state'='suspended' OR (b.staff_onboarding->>'state'='pending' AND b.is_active) THEN
     RAISE EXCEPTION 'Branch is not pending initial onboarding' USING ERRCODE='55000'; END IF;
    c:=c||jsonb_build_object('normal_session_id',p_session_id,'completed_at',clock_timestamp());
    IF b.staff_onboarding->>'state'='pending' THEN
      UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current}',c)||jsonb_build_object('state','completed'),is_active=true WHERE id=b.id;
    ELSE
      UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current}',c) WHERE id=b.id;
    END IF;
    RETURN true;
   END IF;
  END IF;
 END IF;
 IF p_event NOT IN ('check_setup','check_finish') THEN UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current}',c) WHERE id=b.id; END IF;
 RETURN false;
END $f$;
-- Preserve only an assignment known before the protected deactivation; no acceptance is inferred.
CREATE FUNCTION public.swiftpress_preserve_staff_assignment(p_branch uuid,p_profile uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE state jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 SELECT staff_onboarding INTO state FROM public.branches WHERE id=p_branch FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active) THEN RAISE EXCEPTION 'Current assignment required' USING ERRCODE='42501'; END IF;
 IF state IS NULL OR coalesce(state->'current','{}'::jsonb)='{}'::jsonb THEN
  UPDATE public.branches SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(state,p_profile,NULL) WHERE id=p_branch;
 ELSIF state->'current'->>'profile_id' IS DISTINCT FROM p_profile::text THEN RAISE EXCEPTION 'Staff assignment changed' USING ERRCODE='PT409'; END IF;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_preserve_staff_assignment(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_preserve_staff_assignment(uuid,uuid) TO swiftpress_super_admin_staff_owner;
CREATE FUNCTION public.get_staff_onboarding_assignment(p_profile_id uuid) RETURNS uuid
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE result uuid;
BEGIN
 IF (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role') IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Trusted onboarding server required' USING ERRCODE='42501'; END IF;
 SELECT p.branch_id INTO result FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id
 WHERE p.id=p_profile_id AND p.role='branch_admin' AND p.is_active
 AND (SELECT count(*) FROM public.profiles q WHERE q.branch_id=b.id AND q.role='branch_admin' AND q.is_active)=1;
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.get_staff_onboarding_assignment(uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.get_staff_onboarding_assignment(uuid) TO service_role;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.swiftpress_staff_operational_status(p_profile uuid,p_branch uuid) RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b record;c jsonb;
BEGIN
 SELECT is_active,staff_onboarding INTO b FROM public.branches WHERE id=p_branch;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active) THEN RETURN 'inactive'; END IF;
 c:=b.staff_onboarding->'current';
 IF c IS NOT NULL AND c<>'{}'::jsonb AND c->>'profile_id' IS DISTINCT FROM p_profile::text THEN RETURN 'inactive'; END IF;
 IF b.staff_onboarding->>'state'='suspended' THEN RETURN 'inactive'; END IF;
 IF b.staff_onboarding->>'state'='pending' OR c->>'invitation_required'='true' THEN
  IF NOT c ? 'accepted_at' THEN RETURN 'pending_invitation'; END IF;
  IF NOT (c ? 'setup_at' AND c ? 'signed_out_at' AND c ? 'normal_session_id' AND c ? 'completed_at') THEN RETURN 'pending_setup'; END IF;
 ELSIF c IS NOT NULL AND c<>'{}'::jsonb AND NOT (c->>'invitation_required'='false' OR c ? 'completed_at') THEN RETURN 'unverified'; END IF;
 IF NOT b.is_active THEN RETURN 'inactive'; END IF;
 RETURN 'active';
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_staff_operational_status(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_staff_operational_status(uuid,uuid) TO swiftpress_super_admin_staff_owner;
CREATE FUNCTION public.swiftpress_staff_current_assignment(p_branch uuid) RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT (staff_onboarding->'current'->>'profile_id')::uuid FROM public.branches WHERE id=p_branch
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_staff_current_assignment(uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_staff_current_assignment(uuid) TO swiftpress_super_admin_staff_owner;
DO $gates$
DECLARE signature text;definition text;anchor text:='AND profile_record.is_active = true;';
BEGIN
 FOREACH signature IN ARRAY ARRAY['public.current_profile_id()','public.current_user_role()','public.current_branch_id()'] LOOP
 definition:=pg_get_functiondef(signature::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Central staff gate anchor differs: %',signature USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,'AND profile_record.is_active = true AND (profile_record.role <> ''branch_admin''::public.user_role OR public.swiftpress_staff_operational_status(profile_record.id,profile_record.branch_id) = ''active'');');
 END LOOP;
END $gates$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_staff_owner;
DO $deactivation$
DECLARE definition text;anchor text:='UPDATE public.profiles SET is_active = false WHERE id = p_profile_id;';
BEGIN
 definition:=pg_get_functiondef('public.deactivate_branch_admin(uuid)'::regprocedure);
 IF (length(definition)-length(replace(definition,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Staff deactivation anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,anchor,'PERFORM public.swiftpress_preserve_staff_assignment(v_branch_id,p_profile_id); '||anchor);
END $deactivation$;
CREATE OR REPLACE FUNCTION public.get_super_admin_staff_management() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE result jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 WITH assigned AS (
 SELECT p.*,b.name AS branch_name,b.is_active AS branch_is_active,
 public.swiftpress_staff_operational_status(p.id,p.branch_id) AS operational_status
 FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id
 WHERE p.role='branch_admin' AND p.staff_replaced_at IS NULL
 AND (p.is_active OR (NOT EXISTS(SELECT 1 FROM public.profiles a WHERE a.branch_id=p.branch_id AND a.role='branch_admin' AND a.is_active)
 AND (public.swiftpress_staff_current_assignment(b.id)=p.id OR (public.swiftpress_staff_current_assignment(b.id) IS NULL AND
 (SELECT count(*) FROM public.profiles q WHERE q.branch_id=p.branch_id AND q.role='branch_admin' AND q.staff_replaced_at IS NULL)=1))))
 )
 SELECT jsonb_build_object('contract_version',2,
 'display_name',(SELECT full_name FROM public.profiles WHERE id=public.current_profile_id()),
 'counts',jsonb_build_object('total',(SELECT count(*) FROM assigned),'active',(SELECT count(*) FROM assigned WHERE operational_status='active'),
 'inactive',(SELECT count(*) FROM assigned WHERE operational_status='inactive'),'pending',(SELECT count(*) FROM assigned WHERE operational_status IN ('pending_invitation','pending_setup','unverified'))),
 'branches',coalesce((SELECT jsonb_agg(jsonb_build_object('id',b.id,'name',b.name,'address',b.address,'is_active',b.is_active,'current_branch_admin_profile_id',p.id) ORDER BY lower(b.name),b.id)
 FROM public.branches b LEFT JOIN public.profiles p ON p.branch_id=b.id AND p.role='branch_admin' AND p.is_active),'[]'::jsonb),
 'staff',coalesce((SELECT jsonb_agg(jsonb_build_object('profile_id',p.id,'full_name',p.full_name,'branch_id',p.branch_id,'branch_name',p.branch_name,'branch_is_active',p.branch_is_active,
 'is_active',p.is_active,'operational_status',p.operational_status,'created_at',p.created_at,'updated_at',p.updated_at) ORDER BY lower(p.full_name),p.id) FROM assigned p),'[]'::jsonb)) INTO result;
 RETURN result;
END $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM seven_staff_prior LOOP
 IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
 ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM seven_staff_members) UNION ALL (SELECT * FROM seven_staff_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Staff membership drift' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM seven_staff_metadata old JOIN pg_proc p ON p.oid=old.oid WHERE
 CASE WHEN p.proname IN ('deactivate_branch_admin','current_profile_id','current_user_role','current_branch_id','get_super_admin_staff_management','swiftpress_staff_onboarding_assignment','swiftpress_bind_staff_invitation_generation','create_branch_with_invited_admin','swiftpress_record_staff_onboarding') THEN to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata-'prosrc' ELSE to_jsonb(p) IS DISTINCT FROM old.metadata END) THEN RAISE EXCEPTION 'Protected staff function metadata drift' USING ERRCODE='55000'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>43 THEN RAISE EXCEPTION 'Staff public table count drift' USING ERRCODE='55000'; END IF;
END $restore$;
NOTIFY pgrst,'reload schema';
COMMIT;
