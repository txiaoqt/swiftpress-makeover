-- Disposable rollback-only regression: identity plans may be cached; identity results may not.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(14);
SELECT ok((SELECT l.lanname='plpgsql' AND p.prosecdef AND p.provolatile='s'
 AND NOT p.proisstrict AND NOT p.proleakproof AND p.proparallel='u' AND p.procost=100
 AND p.proconfig=ARRAY['search_path=pg_catalog'] AND p.proowner='swiftpress_function_owner'::regrole
 FROM pg_proc p JOIN pg_language l ON l.oid=p.prolang WHERE p.oid='public.current_profile_id()'::regprocedure),
 'reusable identity plan retains protected function characteristics');
SELECT ok(NOT has_function_privilege('anon','public.current_profile_id()','EXECUTE')
 AND NOT has_function_privilege('service_role','public.current_profile_id()','EXECUTE'),
 'anonymous and service callers receive no new helper authority');
SELECT ok(NOT (SELECT rolcanlogin OR rolsuper OR rolbypassrls FROM pg_roles WHERE rolname='swiftpress_function_owner'),
 'identity owner cannot log in or bypass RLS');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE'), 'installer CREATE authority is removed');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
 AND member='postgres'::regrole AND grantor='postgres'::regrole), 'installer self-membership is removed');

CREATE TEMP TABLE unified_identity_fixture(id uuid);
INSERT INTO unified_identity_fixture VALUES(gen_random_uuid());
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 SELECT id,'authenticated','authenticated','identity-'||id||'@example.invalid','','{}','{}',now(),now() FROM unified_identity_fixture;
INSERT INTO public.profiles(id,full_name,role,is_active) SELECT id,'Synthetic identity plan regression','customer',true FROM unified_identity_fixture;
GRANT SELECT ON unified_identity_fixture TO authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM unified_identity_fixture),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT is(public.current_profile_id(),(SELECT id FROM unified_identity_fixture),'active customer identity matches');
SELECT set_config('request.jwt.claims','{}',true);
SELECT is(public.current_profile_id(),NULL::uuid,'changed claims cannot reuse the earlier identity result');
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM unified_identity_fixture),true);
SELECT is(public.current_profile_id(),NULL::uuid,'present claims take precedence over legacy subject');
SELECT set_config('request.jwt.claims','',true);
SELECT is(public.current_profile_id(),(SELECT id FROM unified_identity_fixture),'empty claims retain legacy-sub compatibility');
SELECT set_config('request.jwt.claim.sub','',true);
SELECT is(public.current_profile_id(),NULL::uuid,'absent identity fails closed');
SELECT set_config('request.jwt.claims','{"sub":"invalid-uuid"}',true);
SELECT throws_ok('SELECT public.current_profile_id()','22P02',NULL::text,'malformed identity retains original SQLSTATE');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',gen_random_uuid())::text,true);
SELECT is(public.current_profile_id(),NULL::uuid,'unknown profile fails closed');
RESET ROLE;
UPDATE public.profiles SET is_active=false WHERE id=(SELECT id FROM unified_identity_fixture);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM unified_identity_fixture))::text,true);
SET LOCAL ROLE authenticated;
SELECT is(public.current_profile_id(),NULL::uuid,'inactive customer fails closed with the same cached plan');
RESET ROLE;
SELECT is((SELECT count(*)::integer FROM pg_policy WHERE polrelid='public.order_submissions'::regclass
 AND polname='order_submissions_guest_photo_initial_configuration_select'),1,'approved Guest Photo policy remains present');
SELECT * FROM finish();
ROLLBACK;
