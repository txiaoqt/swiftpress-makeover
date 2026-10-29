-- Focused synthetic staff authorization regression. Disposable local database only; all data rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles) OR EXISTS(SELECT 1 FROM public.branches) THEN RAISE EXCEPTION 'Test 251 requires an empty disposable fixture'; END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 SELECT ('00000000-0000-4000-8000-0000002510'||lpad(n::text,2,'0'))::uuid,'authenticated','authenticated','staff251-'||n||'@example.invalid','','{}','{}',now(),now() FROM generate_series(1,10)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
 ('00000000-0000-4000-8000-000000251001','Super','super_admin',true),
 ('00000000-0000-4000-8000-000000251006','Customer','customer',true);
SELECT throws_ok($$INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000251007','Unassigned','branch_admin',false)$$,'23514',NULL::text,'existing constraint prevents an unassigned Branch Admin profile');
CREATE TEMP TABLE ctx251(id uuid);GRANT SELECT,INSERT ON ctx251 TO authenticated,service_role;
CREATE FUNCTION pg_temp.actor251(id uuid,service boolean DEFAULT false) RETURNS void LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claims',jsonb_build_object('sub',id,'role',CASE WHEN service THEN 'service_role' ELSE 'authenticated' END)::text,true)::text::void
$f$;
-- Initial prospective invitation.
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
INSERT INTO ctx251 SELECT public.create_branch_with_invited_admin('Staff 251','Synthetic','00000000-0000-4000-8000-000000251002','Initial','00000000-0000-4000-8000-000000251101');
SELECT is(public.get_super_admin_staff_management()#>>'{counts,pending}','1','fresh invitation counts as pending');
SELECT is(public.get_super_admin_staff_management()#>>'{staff,0,operational_status}','pending_invitation','fresh invitation is never Active');
RESET ROLE;
SELECT ok((SELECT staff_onboarding->'current'->>'invitation_required'='true' FROM branches b JOIN ctx251 c ON c.id=b.id),'protected invitation workflow records provenance');
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),NULL::public.user_role,'initial invite has no operational role');
SELECT is(public.current_branch_id(),NULL::uuid,'initial invite has no operational branch');
SELECT is(public.current_profile_id(),NULL::uuid,'initial invite cannot bypass via current profile');
SELECT throws_ok($$SELECT public.get_branch_inventory()$$,'42501',NULL::text,'pending administrator cannot read protected operations');
SELECT throws_ok($$SELECT public.get_staff_onboarding_assignment('00000000-0000-4000-8000-000000251002')$$,'42501',NULL::text,'browser cannot call server onboarding assignment');
RESET ROLE;
CREATE FUNCTION pg_temp.event251(profile uuid,generation uuid,event text,session uuid DEFAULT '00000000-0000-4000-8000-000000251201') RETURNS boolean LANGUAGE sql AS $f$
 SELECT public.swiftpress_record_staff_onboarding(profile,id,generation,session,event) FROM ctx251
$f$;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002',true);
SET LOCAL ROLE service_role;
SELECT is(public.get_staff_onboarding_assignment('00000000-0000-4000-8000-000000251002'),(SELECT id FROM ctx251),'onboarding-only path resolves pending current assignment');
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251199','accepted')$$,'PT409',NULL::text,'mismatched invitation generation rejected');
SELECT lives_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','accepted')$$,'acceptance succeeds despite operational gate');
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','check_setup','00000000-0000-4000-8000-000000251299')$$,'42501',NULL::text,'setup cannot reuse another session');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_super_admin_staff_management()#>>'{staff,0,operational_status}','pending_setup','accepted incomplete invitation remains Pending Setup');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','setup');
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','login','00000000-0000-4000-8000-000000251202')$$,'42501',NULL::text,'setup without signout cannot activate');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','signout');
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','login')$$,'42501',NULL::text,'invitation session cannot count as normal login');
SELECT is(pg_temp.event251('00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251101','login','00000000-0000-4000-8000-000000251202'),true,'full separate initial sequence activates branch');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'branch_admin'::public.user_role,'completed initial onboarding grants role');
SELECT is(public.current_branch_id(),(SELECT id FROM ctx251),'completed initial onboarding grants correct branch');
SELECT lives_ok($$SELECT public.get_branch_inventory()$$,'completed administrator can use protected operation');
RESET ROLE;
-- Fresh replacement preserves the one-active-profile invariant while denying effective authority.
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT public.replace_branch_admin_with_invitation(id,'00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251003','Replacement','00000000-0000-4000-8000-000000251103') FROM ctx251;
SELECT is(public.get_super_admin_staff_management()#>>'{counts,total}','1','replaced historical administrator is excluded');
SELECT is(public.get_super_admin_staff_management()#>>'{counts,active}','0','pending replacement is not counted Active');
SELECT is(public.get_super_admin_staff_management()#>>'{staff,0,profile_id}','00000000-0000-4000-8000-000000251003','current pending replacement appears');
SELECT throws_ok($$SELECT public.replace_branch_admin(id,'00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251004','Stale') FROM ctx251$$,'PT409',NULL::text,'stale replacement expectation rejected');
SELECT throws_ok($$SELECT public.deactivate_branch_admin('00000000-0000-4000-8000-000000251003')$$,'55000',NULL::text,'active branch assignment invariant remains protected');
RESET ROLE;
SELECT is((SELECT count(*) FROM profiles p JOIN ctx251 c ON c.id=p.branch_id WHERE p.role='branch_admin' AND p.is_active),1::bigint,'exactly one active profile remains assigned');
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251003');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),NULL::public.user_role,'fresh replacement has no operational role');
SELECT throws_ok($$SELECT public.get_branch_inventory()$$,'42501',NULL::text,'fresh replacement cannot access protected RPC');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251003',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251103','accepted');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251103','setup');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251003');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),NULL::public.user_role,'accepted setup alone still denies replacement operations');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251003',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251103','signout');
SELECT is(pg_temp.event251('00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251103','login','00000000-0000-4000-8000-000000251203'),true,'replacement completes verified sequence without changing branch activation');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251003');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'branch_admin'::public.user_role,'completed replacement becomes operational');
RESET ROLE;
-- Protected existing-account reassignment is deliberately distinct from a fresh invitation.
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT public.replace_branch_admin(id,'00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251002','Initial') FROM ctx251;
SELECT is(public.get_super_admin_staff_management()#>>'{counts,active}','1','existing-account assignment is counted operational');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'branch_admin'::public.user_role,'existing-account reassignment is not falsely blocked');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251002',true);
SET LOCAL ROLE service_role;
SELECT is(pg_temp.event251('00000000-0000-4000-8000-000000251002',NULL,'login','00000000-0000-4000-8000-000000251204'),false,'ordinary reassigned login needs no fabricated acceptance');
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251003','00000000-0000-4000-8000-000000251103','accepted')$$,'42501',NULL::text,'replaced invitation cannot reuse old evidence');
RESET ROLE;
-- A later fresh invitation has its own generation and cannot inherit prior setup evidence.
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT public.replace_branch_admin_with_invitation(id,'00000000-0000-4000-8000-000000251002','00000000-0000-4000-8000-000000251004','Reinvited','00000000-0000-4000-8000-000000251104') FROM ctx251;
SELECT is(public.get_super_admin_staff_management()#>>'{staff,0,operational_status}','pending_invitation','later fresh invitation cannot inherit old completion');
SELECT throws_ok($$SELECT public.replace_branch_admin_with_invitation(id,'00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251002','Old identity','00000000-0000-4000-8000-000000251105') FROM ctx251$$,'22023',NULL::text,'fresh invitation cannot silently reuse a historical account');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251004',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251101','accepted')$$,'PT409',NULL::text,'new invitation rejects earlier generation');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251104','accepted');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251104','setup');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251104','signout');
SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251104','login','00000000-0000-4000-8000-000000251204');
RESET ROLE;
-- Explicit synthetic historical legacy fixture: no onboarding completion is manufactured.
-- Disable only the prospective-onboarding guard during this historical fixture insertion.
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000251301','Legacy historical','Synthetic',false);
INSERT INTO profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000251008','Legacy active','branch_admin','00000000-0000-4000-8000-000000251301',true),
 ('00000000-0000-4000-8000-000000251009','Legacy superseded without timestamp','branch_admin','00000000-0000-4000-8000-000000251301',false);
UPDATE branches SET is_active=true WHERE id='00000000-0000-4000-8000-000000251301';
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251008');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'branch_admin'::public.user_role,'legacy NULL-onboarding administrator retains operational role');
SELECT lives_ok($$SELECT public.get_branch_inventory()$$,'legacy administrator retains protected operation');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_super_admin_staff_management()#>>'{counts,total}','2','unassigned and superseded legacy inactive accounts are excluded');
SELECT public.deactivate_branch('00000000-0000-4000-8000-000000251301');
SELECT public.deactivate_branch_admin('00000000-0000-4000-8000-000000251008');
RESET ROLE;
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') p WHERE p->>'profile_id'='00000000-0000-4000-8000-000000251008'),1::bigint,'known legacy current assignment survives deactivation despite inactive historical peers');
-- Protected current inactive assignment with historical peers stays identifiable.
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251001');
SET LOCAL ROLE authenticated;
SELECT public.deactivate_branch(id) FROM ctx251;
SELECT public.deactivate_branch_admin('00000000-0000-4000-8000-000000251004');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') p WHERE p->>'profile_id'='00000000-0000-4000-8000-000000251004'),1::bigint,'legitimate current inactive administrator remains in directory');
SELECT is(public.current_user_role(),'super_admin'::public.user_role,'Super Admin authority is unchanged');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251006');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'customer'::public.user_role,'customer role is unchanged');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251004');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),NULL::public.user_role,'deactivated administrator loses operational role');
RESET ROLE;
SELECT pg_temp.actor251('00000000-0000-4000-8000-000000251004',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT pg_temp.event251('00000000-0000-4000-8000-000000251004','00000000-0000-4000-8000-000000251104','login','00000000-0000-4000-8000-000000251205')$$,'42501',NULL::text,'old completed invitation cannot reactivate a deactivated profile');
RESET ROLE;
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','auth','USAGE') AND NOT has_column_privilege('swiftpress_function_owner','auth.users','raw_app_meta_data','SELECT'),'no Auth authority added');
SELECT is((SELECT count(*) FROM pg_policies WHERE schemaname='auth' AND tablename='users'),0::bigint,'no Auth RLS policies introduced');
SELECT ok((SELECT count(*)=43 FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),'43 existing public tables preserved');
SELECT * FROM finish();
ROLLBACK;
