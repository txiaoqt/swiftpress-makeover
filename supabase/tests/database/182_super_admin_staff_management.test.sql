BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT ok(EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'swiftpress_super_admin_staff_owner'), 'dedicated staff owner exists');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls) FROM pg_roles WHERE rolname = 'swiftpress_super_admin_staff_owner'), 'all seven staff owner attributes safe');
SELECT ok(has_schema_privilege('swiftpress_super_admin_staff_owner','public','USAGE') AND NOT has_schema_privilege('swiftpress_super_admin_staff_owner','public','CREATE') AND has_type_privilege('swiftpress_super_admin_staff_owner','public.user_role','USAGE'), 'schema and type privileges narrow');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_auth_members m WHERE m.member = 'swiftpress_super_admin_staff_owner'::regrole OR (m.roleid = 'swiftpress_super_admin_staff_owner'::regrole AND (m.member <> 'postgres'::regrole OR m.inherit_option OR m.set_option))), 'no usable membership persists');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_staff_owner','auth.users','SELECT') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branch_inventory','INSERT'), 'no Auth or inventory authority');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','INSERT') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','UPDATE') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','DELETE') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','TRUNCATE') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','REFERENCES') AND NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.branches','TRIGGER'), 'no broad or unrelated branch authority');
SELECT ok(has_column_privilege('swiftpress_super_admin_staff_owner','public.branches','updated_at','UPDATE'), 'updated_at UPDATE supports branch row lock');
SELECT ok((SELECT bool_and(NOT has_column_privilege('swiftpress_super_admin_staff_owner','public.branches',v,'UPDATE')) FROM unnest(ARRAY['id','name','address','is_active','queue_paused','queue_paused_at','queue_paused_by','queue_resumed_at','queue_resumed_by','created_at']) v), 'all operational branch UPDATE columns denied');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid='public.branches'::regclass AND a.grantee='swiftpress_super_admin_staff_owner'::regrole AND a.privilege_type='UPDATE'), 'no table-level branch UPDATE ACL');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_staff_owner','public.profiles','DELETE') AND NOT has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','role','UPDATE') AND NOT has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','full_name','UPDATE'), 'no profile delete, role or name update');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN ('public.branches'::regclass,'public.profiles'::regclass) AND a.grantee = 'swiftpress_super_admin_staff_owner'::regrole AND a.privilege_type IN ('SELECT','INSERT','UPDATE','DELETE')), 'no broad table grants');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_staff_owner','public.branches',v,'SELECT')) FROM unnest(ARRAY['id','name','address','is_active']) v), 'exact branch reads available');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles',v,'SELECT')) FROM unnest(ARRAY['id','full_name','role','branch_id','is_active','created_at','updated_at']) v), 'exact profile reads available');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles',v,'INSERT')) FROM unnest(ARRAY['id','full_name','role','branch_id','is_active']) v), 'exact profile inserts available');
SELECT ok(has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','branch_id','UPDATE') AND has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','is_active','UPDATE'), 'exact profile updates available');
SELECT ok(NOT has_column_privilege('swiftpress_super_admin_staff_owner','public.branches','created_at','SELECT') AND NOT has_column_privilege('swiftpress_super_admin_staff_owner','public.profiles','updated_at','INSERT'), 'unrelated columns unavailable');
SELECT ok(has_function_privilege('swiftpress_super_admin_staff_owner','public.current_profile_id()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_staff_owner','public.current_user_role()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_staff_owner','public.is_super_admin()','EXECUTE') AND NOT has_function_privilege('swiftpress_super_admin_staff_owner','public.current_branch_id()','EXECUTE'), 'only required helpers');
SELECT ok(has_column_privilege('swiftpress_function_owner','public.profiles','id','SELECT') AND has_column_privilege('swiftpress_function_owner','public.profiles','role','SELECT') AND has_column_privilege('swiftpress_function_owner','public.profiles','branch_id','SELECT') AND has_column_privilege('swiftpress_function_owner','public.profiles','is_active','SELECT') AND NOT has_column_privilege('swiftpress_function_owner','public.profiles','full_name','SELECT') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','INSERT') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','UPDATE') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','DELETE'), 'frozen helper owner contract');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.profiles','UPDATE') AND NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.profiles','DELETE'), 'SA-1 owner unchanged');
SELECT has_function('public','get_super_admin_staff_management',ARRAY[]::text[]);
SELECT has_function('public','replace_branch_admin',ARRAY['uuid','uuid','uuid','text']);
SELECT has_function('public','deactivate_branch_admin',ARRAY['uuid']);
SELECT is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid = 'public.get_super_admin_staff_management()'::regprocedure),'jsonb','projection returns jsonb');
SELECT is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid = 'public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure),'uuid','replace returns uuid');
SELECT is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid = 'public.deactivate_branch_admin(uuid)'::regprocedure),'void','deactivate returns void');
SELECT is((SELECT count(*)::int FROM pg_proc p JOIN pg_language l ON l.oid = p.prolang WHERE p.oid IN ('public.get_super_admin_staff_management()'::regprocedure,'public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure,'public.deactivate_branch_admin(uuid)'::regprocedure) AND l.lanname = 'plpgsql' AND p.prosecdef AND p.proconfig = ARRAY['search_path=pg_catalog']::text[] AND p.proowner = 'swiftpress_super_admin_staff_owner'::regrole),3,'all functions protected and dedicated');
SELECT ok((SELECT bool_and(pg_get_functiondef(p.oid) !~* '(INSERT[[:space:]]+INTO|UPDATE|DELETE[[:space:]]+FROM|MERGE[[:space:]]+INTO|TRUNCATE)[[:space:]]+public[[:space:]]*[.][[:space:]]*branches' AND pg_get_functiondef(p.oid) !~* '[[:space:]]EXECUTE[[:space:]]') FROM pg_proc p WHERE p.oid IN ('public.get_super_admin_staff_management()'::regprocedure,'public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure,'public.deactivate_branch_admin(uuid)'::regprocedure)), 'SA-2 functions contain no branch DML or dynamic SQL');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid = 'public.get_super_admin_staff_management()'::regprocedure),'s','projection stable');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE oid IN ('public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure,'public.deactivate_branch_admin(uuid)'::regprocedure) AND provolatile = 'v'),2,'mutations volatile');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_super_admin_staff_management()'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE') AND NOT has_function_privilege('anon','public.get_super_admin_staff_management()','EXECUTE') AND NOT has_function_privilege('service_role','public.get_super_admin_staff_management()','EXECUTE') AND has_function_privilege('authenticated','public.get_super_admin_staff_management()','EXECUTE'), 'read ACL');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.replace_branch_admin(uuid,uuid,uuid,text)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE') AND NOT has_function_privilege('anon','public.replace_branch_admin(uuid,uuid,uuid,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.replace_branch_admin(uuid,uuid,uuid,text)','EXECUTE') AND has_function_privilege('authenticated','public.replace_branch_admin(uuid,uuid,uuid,text)','EXECUTE'), 'replace ACL');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.deactivate_branch_admin(uuid)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE') AND NOT has_function_privilege('anon','public.deactivate_branch_admin(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.deactivate_branch_admin(uuid)','EXECUTE') AND has_function_privilege('authenticated','public.deactivate_branch_admin(uuid)','EXECUTE'), 'deactivate ACL');
SELECT is((SELECT count(*)::int FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),40,'forty public tables');
SELECT ok(to_regclass('public.one_active_super_admin_idx') IS NOT NULL AND to_regclass('public.at_most_one_active_branch_admin_idx') IS NOT NULL,'identity indexes preserved');
SELECT is((SELECT count(*)::int FROM pg_type WHERE typnamespace = 'public'::regnamespace AND typtype = 'e'),34,'no new public enum');
SELECT ok(to_regtype('public.user_role') IS NOT NULL, 'existing user role enum preserved');

ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active = false WHERE role = 'super_admin'::public.user_role AND is_active;
INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT id,'authenticated','authenticated',email,'test-only',now(),'{}'::jsonb,'{}'::jsonb,now(),now() FROM (VALUES
('00000000-0000-0000-0000-000001820001'::uuid,'test182-super@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820002'::uuid,'test182-old@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820003'::uuid,'test182-fresh@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820004'::uuid,'test182-inactive@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820005'::uuid,'test182-customer@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820006'::uuid,'test182-noprofile@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820007'::uuid,'test182-inactive-super@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820008'::uuid,'test182-other-admin@swiftpress.invalid'),
('00000000-0000-0000-0000-000001820009'::uuid,'test182-inactive-branch@swiftpress.invalid')) x(id,email);
INSERT INTO public.branches(name,address,is_active) VALUES
('Test 182 Active','Address',false),('Test 182 Other','Address',false),('Test 182 Inactive','Address',false);
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-0000-0000-000001820001','Test 182 Super','super_admin',NULL,true),
('00000000-0000-0000-0000-000001820002','Test 182 Old','branch_admin',(SELECT id FROM public.branches WHERE name='Test 182 Active'),true),
('00000000-0000-0000-0000-000001820004','Test 182 Inactive Staff','branch_admin',(SELECT id FROM public.branches WHERE name='Test 182 Other'),false),
('00000000-0000-0000-0000-000001820005','Test 182 Customer','customer',NULL,true),
('00000000-0000-0000-0000-000001820007','Test 182 Inactive Super','super_admin',NULL,false),
('00000000-0000-0000-0000-000001820008','Test 182 Other Admin','branch_admin',(SELECT id FROM public.branches WHERE name='Test 182 Other'),true),
('00000000-0000-0000-0000-000001820009','Test 182 Inactive Branch Admin','branch_admin',(SELECT id FROM public.branches WHERE name='Test 182 Inactive'),true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
UPDATE public.branches SET is_active = true WHERE name IN ('Test 182 Active','Test 182 Other');

SELECT set_config('request.jwt.claim.sub','',true);
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501','Active Super Admin required','anonymous read denied');
SELECT throws_ok($$SELECT public.replace_branch_admin(NULL,NULL,NULL,NULL)$$,'42501','Active Super Admin required','anonymous replace denied');
SELECT throws_ok($$SELECT public.deactivate_branch_admin(NULL)$$,'42501','Active Super Admin required','anonymous deactivate denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001820005',true);
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501','Active Super Admin required','customer read denied');
SELECT throws_ok($$SELECT public.replace_branch_admin(NULL,NULL,NULL,NULL)$$,'42501','Active Super Admin required','customer replace denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001820002',true);
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501','Active Super Admin required','Branch Admin read denied');
SELECT throws_ok($$SELECT public.deactivate_branch_admin(NULL)$$,'42501','Active Super Admin required','Branch Admin deactivate denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001820007',true);
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501','Active Super Admin required','inactive Super Admin denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001820006',true);
SELECT throws_ok($$SELECT public.get_super_admin_staff_management()$$,'42501','Active Super Admin required','identity without profile denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001820001',true);

SELECT is((public.get_super_admin_staff_management()->>'display_name'),'Test 182 Super','display name from profile');
SELECT ok((public.get_super_admin_staff_management()->'staff') @> '[{"full_name":"Test 182 Inactive Staff","is_active":false},{"full_name":"Test 182 Old","is_active":true}]'::jsonb,'active and inactive staff listed');
SELECT ok(NOT (public.get_super_admin_staff_management()->'staff') @> '[{"full_name":"Test 182 Customer"}]'::jsonb AND NOT (public.get_super_admin_staff_management()->'staff') @> '[{"full_name":"Test 182 Super"}]'::jsonb,'nonstaff excluded');
SELECT ok((public.get_super_admin_staff_management()->'branches') @> '[{"name":"Test 182 Active","is_active":true,"current_branch_admin_profile_id":"00000000-0000-0000-0000-000001820002"}]'::jsonb,'branch current administrator included');
SELECT ok((SELECT (public.get_super_admin_staff_management()->'counts'->>'total')::int = count(*) FROM public.profiles WHERE role='branch_admin'::public.user_role),'total count correct');
SELECT ok((SELECT (public.get_super_admin_staff_management()->'counts'->>'active')::int = count(*) FROM public.profiles WHERE role='branch_admin'::public.user_role AND is_active),'active count correct');
SELECT ok((SELECT (public.get_super_admin_staff_management()->'counts'->>'inactive')::int = count(*) FROM public.profiles WHERE role='branch_admin'::public.user_role AND NOT is_active),'inactive count correct');
SELECT ok((SELECT array_agg(value->>'name' ORDER BY ordinal) = array_agg(value->>'name' ORDER BY lower(value->>'name'),value->>'id') FROM jsonb_array_elements(public.get_super_admin_staff_management()->'branches') WITH ORDINALITY e(value,ordinal)),'branches ordered');
SELECT ok((SELECT array_agg(value->>'full_name' ORDER BY ordinal) = array_agg(value->>'full_name' ORDER BY lower(value->>'full_name'),value->>'profile_id') FROM jsonb_array_elements(public.get_super_admin_staff_management()->'staff') WITH ORDINALITY e(value,ordinal)),'staff ordered');
SELECT throws_ok($$SELECT public.replace_branch_admin(NULL,NULL,'00000000-0000-0000-0000-000001820003','Fresh')$$,'22023','Branch and replacement identity are required','null branch rejected');
SELECT throws_ok($$SELECT public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820008','00000000-0000-0000-0000-000001820003','Fresh')$$,'40001','Current administrator changed; refresh and retry','stale expected rejected');
SELECT is((SELECT count(*)::int FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820003'),0,'stale attempt made no profile');
SELECT throws_ok($$SELECT public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820002','00000000-0000-0000-0000-000001820005','Customer')$$,'22023','Replacement must already be a Branch Admin','customer conversion denied');
SELECT throws_ok($$SELECT public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820002','00000000-0000-0000-0000-000001820001','Super')$$,'22023','Replacement must already be a Branch Admin','Super Admin conversion denied');
SELECT throws_ok($$SELECT public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820002','00000000-0000-0000-0000-000001820008','Other')$$,'55000','Active administrator cannot be moved','other active Branch Admin cannot move');
SELECT throws_ok($$SELECT public.deactivate_branch_admin('00000000-0000-0000-0000-000001820002')$$,'55000','Replace the administrator or deactivate the branch first','active branch administrator cannot deactivate');
SELECT ok((SELECT is_active FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820002'),'active staffing invariant preserved');
CREATE TEMP TABLE test182_active_branch_before ON COMMIT DROP AS SELECT to_jsonb(b) AS state FROM public.branches b WHERE name='Test 182 Active';
SELECT is(public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820002','00000000-0000-0000-0000-000001820003','  Fresh Staff  '),'00000000-0000-0000-0000-000001820003'::uuid,'fresh replacement returns id');
SELECT is((SELECT to_jsonb(b) FROM public.branches b WHERE name='Test 182 Active'),(SELECT state FROM test182_active_branch_before),'replacement leaves every branch field unchanged including updated_at');
SELECT ok((SELECT NOT is_active AND role='branch_admin'::public.user_role AND branch_id=(SELECT id FROM public.branches WHERE name='Test 182 Active') FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820002'),'old administrator retained inactive with role and branch');
SELECT ok((SELECT is_active AND role='branch_admin'::public.user_role AND full_name='Fresh Staff' AND branch_id=(SELECT id FROM public.branches WHERE name='Test 182 Active') FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820003'),'new active staff profile inserted');
SELECT ok((SELECT is_active FROM public.branches WHERE name='Test 182 Active'),'active branch unchanged');
SELECT is((SELECT count(*)::int FROM public.profiles WHERE branch_id=(SELECT id FROM public.branches WHERE name='Test 182 Active') AND role='branch_admin'::public.user_role AND is_active),1,'one active administrator after replacement');
SELECT ok(EXISTS(SELECT 1 FROM auth.users WHERE id='00000000-0000-0000-0000-000001820002'),'old Auth identity retained');
SELECT is(public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820003','00000000-0000-0000-0000-000001820003',NULL),'00000000-0000-0000-0000-000001820003'::uuid,'same administrator replacement idempotent');
SELECT is(public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Active'),'00000000-0000-0000-0000-000001820003','00000000-0000-0000-0000-000001820004','Ignored'),'00000000-0000-0000-0000-000001820004'::uuid,'inactive staff reactivated as replacement');
SELECT ok((SELECT is_active AND full_name='Test 182 Inactive Staff' AND role='branch_admin'::public.user_role AND branch_id=(SELECT id FROM public.branches WHERE name='Test 182 Active') FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820004'),'existing inactive identity retains name and role with new assignment');
SELECT ok((SELECT NOT is_active FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820003'),'previous replacement deactivated atomically');
SELECT is(public.replace_branch_admin((SELECT id FROM public.branches WHERE name='Test 182 Inactive'),'00000000-0000-0000-0000-000001820009','00000000-0000-0000-0000-000001820002',NULL),'00000000-0000-0000-0000-000001820002'::uuid,'inactive branch replacement with reused staff');
SELECT ok((SELECT NOT is_active FROM public.branches WHERE name='Test 182 Inactive'),'replacement did not activate branch');
CREATE TEMP TABLE test182_inactive_branch_before ON COMMIT DROP AS SELECT to_jsonb(b) AS state FROM public.branches b WHERE name='Test 182 Inactive';
SELECT public.deactivate_branch_admin('00000000-0000-0000-0000-000001820002');
SELECT is((SELECT to_jsonb(b) FROM public.branches b WHERE name='Test 182 Inactive'),(SELECT state FROM test182_inactive_branch_before),'deactivation leaves every branch field unchanged including updated_at');
SELECT ok((SELECT NOT is_active AND role='branch_admin'::public.user_role AND branch_id=(SELECT id FROM public.branches WHERE name='Test 182 Inactive') FROM public.profiles WHERE id='00000000-0000-0000-0000-000001820002'),'deactivation preserves profile role and branch');
SELECT ok(EXISTS(SELECT 1 FROM auth.users WHERE id='00000000-0000-0000-0000-000001820002'),'deactivation preserves Auth identity');
SELECT lives_ok($$SELECT public.deactivate_branch_admin('00000000-0000-0000-0000-000001820002')$$,'repeat deactivation safe');
SELECT throws_ok($$SELECT public.activate_branch(id) FROM public.branches WHERE name='Test 182 Inactive'$$,'55000',NULL,'existing branch activation still needs administrator');
SELECT ok((public.get_super_admin_branch_management()->'branches') @> '[{"name":"Test 182 Active","branch_admin":{"profile_id":"00000000-0000-0000-0000-000001820004"}}]'::jsonb,'SA-1 projection sees replacement');
SELECT * FROM finish();
ROLLBACK;
