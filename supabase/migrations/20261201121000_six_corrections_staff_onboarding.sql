-- LOCAL ONLY. Completes initial branch activation through attested staff onboarding.
-- No legacy branch is classified or backfilled. No table or Auth identity is added.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE onboarding_function_metadata ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN
 ('public.create_branch_with_admin(text,text,uuid,text)'::regprocedure,'public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure,'public.deactivate_branch(uuid)'::regprocedure);
DO $guard$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('public.create_branch_with_admin(text,text,uuid,text)','swiftpress_super_admin_branch_owner','9e9647e3c92f6166f603335e674b6270'),
 ('public.replace_branch_admin(uuid,uuid,uuid,text)','swiftpress_super_admin_staff_owner','0be5db9700a0ea7a887e98f8bec3c8d5'),
 ('public.deactivate_branch(uuid)','swiftpress_function_owner','1906b6c6a6b3e2cb5d6d19196a4996d2')) x(signature,owner_name,hash) LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE oid=to_regprocedure(r.signature) AND pg_get_userbyid(proowner)=r.owner_name
   AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] AND md5(replace(prosrc,E'\r\n',E'\n'))=r.hash) THEN
   RAISE EXCEPTION 'Unexpected onboarding prerequisite: %',r.signature USING ERRCODE='55000'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner','swiftpress_function_owner')
 AND (rolcanlogin OR rolsuper OR rolinherit OR rolbypassrls OR has_schema_privilege(rolname,'public','CREATE'))) THEN
  RAISE EXCEPTION 'Unsafe onboarding owner authority' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole AND inherit_option
 AND roleid IN ('swiftpress_super_admin_branch_owner'::regrole,'swiftpress_super_admin_staff_owner'::regrole,'swiftpress_function_owner'::regrole)) THEN
  RAISE EXCEPTION 'Unexpected inherited onboarding authority' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE TEMP TABLE onboarding_all_memberships ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE onboarding_prior_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_super_admin_branch_owner','swiftpress_super_admin_staff_owner','swiftpress_function_owner');
ALTER TABLE public.branches ADD COLUMN staff_onboarding jsonb;
COMMENT ON COLUMN public.branches.staff_onboarding IS
 'Prospective initial activation state and immutable prior invitation generations. NULL is unclassified legacy, never inferred completion. No tokens/passwords stored.';
GRANT SELECT(staff_onboarding),UPDATE(staff_onboarding) ON public.branches TO swiftpress_super_admin_branch_owner;
GRANT UPDATE(is_active) ON public.branches TO swiftpress_super_admin_branch_owner;
GRANT swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner,swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner,swiftpress_function_owner;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
CREATE FUNCTION public.get_super_admin_staff_onboarding_capability() RETURNS integer
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 RETURN 1;
END $f$;
REVOKE ALL ON FUNCTION public.get_super_admin_staff_onboarding_capability() FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.get_super_admin_staff_onboarding_capability() TO authenticated;
CREATE FUNCTION public.swiftpress_staff_onboarding_assignment(p_previous jsonb,p_profile uuid,p_generation uuid) RETURNS jsonb
LANGUAGE sql VOLATILE SET search_path=pg_catalog AS $f$
 SELECT jsonb_build_object('state',coalesce(p_previous->>'state','legacy'),
 'history',coalesce(p_previous->'history','[]'::jsonb)||CASE WHEN coalesce(p_previous->'current','{}'::jsonb)<>'{}'::jsonb
  THEN jsonb_build_array((p_previous->'current')||jsonb_build_object('revoked_at',clock_timestamp())) ELSE '[]'::jsonb END,
 'current',jsonb_build_object('profile_id',p_profile,'generation',coalesce(p_generation,gen_random_uuid()),'assigned_at',clock_timestamp()))
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_staff_onboarding_assignment(jsonb,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;



-- Branch writes stay with the branch owner, preserving all whole-row operational CHECKs.
CREATE FUNCTION public.swiftpress_begin_staff_onboarding_assignment(p_branch uuid,p_profile uuid,p_generation uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.branches WHERE id=p_branch FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active) THEN
  RAISE EXCEPTION 'Current assignment required' USING ERRCODE='42501'; END IF;
 UPDATE public.branches SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(staff_onboarding,p_profile,p_generation) WHERE id=p_branch;
END $f$;
CREATE FUNCTION public.swiftpress_bind_staff_invitation_generation(p_branch uuid,p_profile uuid,p_generation uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 SELECT staff_onboarding INTO b FROM public.branches WHERE id=p_branch FOR UPDATE;
 IF NOT FOUND OR p_generation IS NULL OR b.staff_onboarding->'current'->>'profile_id' IS DISTINCT FROM p_profile::text
 OR b.staff_onboarding->'current' ? 'accepted_at'
 OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_profile AND branch_id=p_branch AND role='branch_admin' AND is_active) THEN
  RAISE EXCEPTION 'Fresh current invitation assignment required' USING ERRCODE='42501'; END IF;
 UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current,generation}',to_jsonb(p_generation)) WHERE id=p_branch;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_begin_staff_onboarding_assignment(uuid,uuid,uuid),public.swiftpress_bind_staff_invitation_generation(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_begin_staff_onboarding_assignment(uuid,uuid,uuid),public.swiftpress_bind_staff_invitation_generation(uuid,uuid,uuid) TO swiftpress_super_admin_staff_owner;

CREATE FUNCTION public.swiftpress_suspend_initial_onboarding(p_branch uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.branches WHERE id=p_branch FOR UPDATE;
 UPDATE public.branches SET staff_onboarding=staff_onboarding||jsonb_build_object('state','suspended','suspended_at',clock_timestamp())
 WHERE id=p_branch AND staff_onboarding->>'state'='pending';
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_suspend_initial_onboarding(uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_suspend_initial_onboarding(uuid) TO swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.create_branch_with_admin(p_branch_name text, p_branch_address text, p_branch_admin_profile_id uuid, p_branch_admin_full_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_name IS NULL OR pg_catalog.btrim(p_branch_name) = '' OR
     p_branch_address IS NULL OR pg_catalog.btrim(p_branch_address) = '' OR
     p_branch_admin_profile_id IS NULL OR
     p_branch_admin_full_name IS NULL OR pg_catalog.btrim(p_branch_admin_full_name) = '' THEN
    RAISE EXCEPTION 'Branch and initial administrator details are required' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE id = p_branch_admin_profile_id) THEN
    RAISE EXCEPTION 'The supplied identity already has a SwiftPress profile' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.branches (name, address, is_active)
  VALUES (pg_catalog.btrim(p_branch_name), pg_catalog.btrim(p_branch_address), false)
  RETURNING id INTO v_branch_id;

  INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
  VALUES (p_branch_admin_profile_id, pg_catalog.btrim(p_branch_admin_full_name),
          'branch_admin'::public.user_role, v_branch_id, true);
  UPDATE public.branches SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(staff_onboarding,p_branch_admin_profile_id,
    NULL) WHERE id=v_branch_id;
  RETURN v_branch_id;
END;
$function$;

-- Separate name avoids changing/overloading the established creation contract.
CREATE FUNCTION public.create_branch_with_invited_admin(p_branch_name text,p_branch_address text,p_branch_admin_profile_id uuid,p_branch_admin_full_name text,p_invitation_generation uuid) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_invitation_generation IS NULL THEN RAISE EXCEPTION 'Explicit invitation generation required' USING ERRCODE='22023'; END IF;
 b:=public.create_branch_with_admin(p_branch_name,p_branch_address,p_branch_admin_profile_id,p_branch_admin_full_name);
 UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current,generation}',to_jsonb(p_invitation_generation)) WHERE id=b;
 RETURN b;
END $f$;
REVOKE ALL ON FUNCTION public.create_branch_with_invited_admin(text,text,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.create_branch_with_invited_admin(text,text,uuid,text,uuid) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_staff_owner;
CREATE OR REPLACE FUNCTION public.replace_branch_admin(
  p_branch_id uuid, p_expected_current_admin_profile_id uuid,
  p_replacement_profile_id uuid, p_replacement_full_name text
) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_current uuid;
  v_replacement record;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_id IS NULL OR p_replacement_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch and replacement identity are required' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.branches WHERE id = p_branch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch not found' USING ERRCODE = '22023';
  END IF;
  SELECT id INTO v_current FROM public.profiles
    WHERE branch_id = p_branch_id AND role = 'branch_admin'::public.user_role AND is_active;
  IF v_current IS DISTINCT FROM p_expected_current_admin_profile_id THEN
    RAISE EXCEPTION 'Current administrator changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  SELECT id, role, branch_id, is_active INTO v_replacement FROM public.profiles
    WHERE id = p_replacement_profile_id FOR UPDATE;
  IF FOUND THEN
    IF v_replacement.role <> 'branch_admin'::public.user_role THEN
      RAISE EXCEPTION 'Replacement must already be a Branch Admin' USING ERRCODE = '22023';
    END IF;
    IF v_replacement.is_active AND
       (v_replacement.branch_id <> p_branch_id OR v_replacement.id IS DISTINCT FROM v_current) THEN
      RAISE EXCEPTION 'Active administrator cannot be moved' USING ERRCODE = '55000';
    END IF;
    IF v_replacement.id = v_current THEN
      RETURN p_replacement_profile_id;
    END IF;
  ELSIF p_replacement_full_name IS NULL OR pg_catalog.btrim(p_replacement_full_name) = '' THEN
    RAISE EXCEPTION 'Replacement name required' USING ERRCODE = '22023';
  END IF;
  IF v_current IS NOT NULL THEN
    UPDATE public.profiles SET is_active = false, staff_replaced_at = pg_catalog.transaction_timestamp() WHERE id = v_current;
  END IF;
  IF v_replacement.id IS NOT NULL THEN
    UPDATE public.profiles SET branch_id = p_branch_id, is_active = true, staff_replaced_at = NULL
      WHERE id = p_replacement_profile_id;
  ELSE
    INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
      VALUES (p_replacement_profile_id, pg_catalog.btrim(p_replacement_full_name),
        'branch_admin'::public.user_role, p_branch_id, true);
  END IF;
  PERFORM public.swiftpress_begin_staff_onboarding_assignment(p_branch_id,p_replacement_profile_id,NULL);
  RETURN p_replacement_profile_id;
END;
$function$;

CREATE FUNCTION public.replace_branch_admin_with_invitation(p_branch_id uuid,p_expected_current_admin_profile_id uuid,p_replacement_profile_id uuid,p_replacement_full_name text,p_invitation_generation uuid) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE result uuid;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_invitation_generation IS NULL THEN RAISE EXCEPTION 'Explicit invitation generation required' USING ERRCODE='22023'; END IF;
 IF p_branch_id IS NULL OR p_replacement_profile_id IS NULL OR p_replacement_full_name IS NULL OR btrim(p_replacement_full_name)='' THEN
  RAISE EXCEPTION 'Branch and fresh administrator details required' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.branches WHERE id=p_branch_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Branch not found' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT 1 FROM public.profiles WHERE id=p_replacement_profile_id) THEN
  RAISE EXCEPTION 'Fresh invited identity required; use existing-account assignment separately' USING ERRCODE='22023'; END IF;
 -- Reserve freshness with the existing profile PK under canonical branch-then-profile ordering.
 -- A concurrent assignment can never turn this fresh-invitation path into existing-account reuse.
 INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
 VALUES(p_replacement_profile_id,btrim(p_replacement_full_name),'branch_admin',p_branch_id,false);
 result:=public.replace_branch_admin(p_branch_id,p_expected_current_admin_profile_id,p_replacement_profile_id,p_replacement_full_name);
 PERFORM public.swiftpress_bind_staff_invitation_generation(p_branch_id,p_replacement_profile_id,p_invitation_generation);
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.replace_branch_admin_with_invitation(uuid,uuid,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.replace_branch_admin_with_invitation(uuid,uuid,uuid,text,uuid) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;

RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.deactivate_branch(p_branch_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
    v_branch_is_active boolean;
BEGIN
    IF NOT public.is_super_admin() THEN
        RAISE EXCEPTION
            'SwiftPress branch lifecycle operations require an active Super Admin profile'
            USING
                ERRCODE = '42501',
                HINT =
                    'Authenticate as the active SwiftPress Super Admin before changing branch activation.';
    END IF;

    IF p_branch_id IS NULL THEN
        RAISE EXCEPTION
            'SwiftPress branch identifier must not be NULL'
            USING ERRCODE = '22004';
    END IF;

    SELECT branch_record.is_active
    INTO v_branch_is_active
    FROM public.branches AS branch_record
    WHERE branch_record.id = p_branch_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            USING
                MESSAGE = pg_catalog.format(
                    'SwiftPress branch %s does not exist',
                    p_branch_id
                ),
                ERRCODE = 'P0002';
    END IF;

    PERFORM public.swiftpress_suspend_initial_onboarding(p_branch_id);
    IF v_branch_is_active THEN
        UPDATE public.branches
        SET is_active = false
        WHERE id = p_branch_id;
    END IF;
END;
$function$;
RESET ROLE;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
CREATE FUNCTION public.swiftpress_record_staff_onboarding(p_profile_id uuid,p_branch_id uuid,p_generation uuid,p_session_id uuid,p_event text) RETURNS boolean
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
 IF p_event='login' AND (b.staff_onboarding IS NULL OR b.staff_onboarding->>'state' IN ('legacy','completed')) THEN RETURN false; END IF;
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
    IF b.staff_onboarding->>'state' IS DISTINCT FROM 'pending' OR b.is_active THEN
     RAISE EXCEPTION 'Branch is not pending initial onboarding' USING ERRCODE='55000'; END IF;
    c:=c||jsonb_build_object('normal_session_id',p_session_id,'completed_at',clock_timestamp());
    UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current}',c)||jsonb_build_object('state','completed'),is_active=true WHERE id=b.id;
    RETURN true;
   END IF;
  END IF;
 END IF;
 IF p_event NOT IN ('check_setup','check_finish') THEN UPDATE public.branches SET staff_onboarding=jsonb_set(staff_onboarding,'{current}',c) WHERE id=b.id; END IF;
 RETURN false;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_record_staff_onboarding(uuid,uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_record_staff_onboarding(uuid,uuid,uuid,uuid,text) TO service_role;
-- SECURITY INVOKER is intentional: the trigger checks the actual protected writer.
CREATE FUNCTION public.swiftpress_guard_initial_branch_activation() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
DECLARE c jsonb;
BEGIN
 IF TG_OP='INSERT' THEN
  NEW.is_active:=false;
  NEW.staff_onboarding:=jsonb_build_object('state','pending','history','[]'::jsonb,'current','{}'::jsonb);
  RETURN NEW;
 END IF;
 IF NEW.staff_onboarding IS DISTINCT FROM OLD.staff_onboarding AND current_user<>'swiftpress_super_admin_branch_owner' THEN
  RAISE EXCEPTION 'Protected onboarding writer required' USING ERRCODE='42501'; END IF;
 -- Inactive legacy rows cannot be assumed operational or previously onboarded.
 IF NEW.is_active AND NOT OLD.is_active AND (OLD.staff_onboarding IS NULL OR OLD.staff_onboarding->>'state'='legacy') THEN
  RAISE EXCEPTION 'Legacy activation requires Architecture reconciliation' USING ERRCODE='55000'; END IF;
 IF OLD.staff_onboarding IS NOT NULL AND (NEW.staff_onboarding IS NULL OR NEW.staff_onboarding->>'state' IS NULL
 OR (OLD.staff_onboarding->>'state' IS DISTINCT FROM NEW.staff_onboarding->>'state' AND NOT (OLD.staff_onboarding->>'state'='pending' AND NEW.staff_onboarding->>'state' IN ('completed','suspended')))) THEN
  RAISE EXCEPTION 'Initial onboarding state cannot be bypassed' USING ERRCODE='42501'; END IF;
 IF OLD.staff_onboarding->>'state' IN ('pending','suspended') AND (NEW.is_active OR NEW.staff_onboarding->>'state'='completed') THEN
  c:=NEW.staff_onboarding->'current';
  IF OLD.staff_onboarding->>'state'<>'pending' OR current_user<>'swiftpress_super_admin_branch_owner' OR NOT NEW.is_active OR NEW.staff_onboarding->>'state'<>'completed'
   OR c->>'generation' IS DISTINCT FROM OLD.staff_onboarding->'current'->>'generation'
   OR c->>'profile_id' IS DISTINCT FROM OLD.staff_onboarding->'current'->>'profile_id'
   OR NOT c ?& ARRAY['accepted_at','accepted_session_id','setup_at','signed_out_at','normal_session_id','completed_at']
   OR c->>'normal_session_id'=c->>'accepted_session_id' THEN
   RAISE EXCEPTION 'Initial activation requires verified setup and subsequent password login' USING ERRCODE='55000'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=(c->>'profile_id')::uuid AND branch_id=NEW.id AND role='branch_admin' AND is_active)
  OR (SELECT count(*) FROM public.profiles WHERE branch_id=NEW.id AND role='branch_admin' AND is_active)<>1 THEN
   RAISE EXCEPTION 'Current assigned administrator required' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_guard_initial_branch_activation() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_guard_initial_branch_activation() TO postgres;
RESET ROLE;
CREATE TRIGGER six_initial_branch_onboarding BEFORE INSERT OR UPDATE OF is_active,staff_onboarding ON public.branches
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_guard_initial_branch_activation();
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_guard_initial_branch_activation() FROM postgres;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_branch_owner,swiftpress_super_admin_staff_owner,swiftpress_function_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM onboarding_prior_memberships LOOP
  IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM onboarding_function_metadata old JOIN pg_proc p ON p.oid=old.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM old.metadata) THEN
  RAISE EXCEPTION 'Protected onboarding metadata drift' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM onboarding_all_memberships)
 UNION ALL (SELECT * FROM onboarding_all_memberships EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)) THEN
  RAISE EXCEPTION 'Onboarding role membership drift' USING ERRCODE='55000'; END IF;
END $restore$;
COMMIT;
