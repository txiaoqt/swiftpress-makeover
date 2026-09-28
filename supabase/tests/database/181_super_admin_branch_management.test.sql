BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT has_function('public', 'create_branch_with_admin', ARRAY['text','text','uuid','text']);
SELECT has_function('public', 'get_super_admin_branch_management', ARRAY[]::text[]);
SELECT ok(EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'swiftpress_super_admin_branch_owner'), 'dedicated SA-1 owner exists');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls) FROM pg_roles WHERE rolname = 'swiftpress_super_admin_branch_owner'), 'SA-1 owner has all seven safe role attributes');
SELECT is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid = 'public.create_branch_with_admin(text,text,uuid,text)'::regprocedure), 'uuid', 'create returns uuid');
SELECT is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid = 'public.get_super_admin_branch_management()'::regprocedure), 'jsonb', 'read returns jsonb');
SELECT is((SELECT count(*)::int FROM pg_proc p JOIN pg_language l ON l.oid = p.prolang WHERE p.oid IN ('public.create_branch_with_admin(text,text,uuid,text)'::regprocedure, 'public.get_super_admin_branch_management()'::regprocedure) AND l.lanname = 'plpgsql' AND p.prosecdef AND p.proconfig = ARRAY['search_path=pg_catalog']::text[] AND p.proowner = 'swiftpress_super_admin_branch_owner'::regrole), 2, 'both protected functions have approved language, dedicated owner and search path');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid = 'public.create_branch_with_admin(text,text,uuid,text)'::regprocedure), 'v', 'create is volatile');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid = 'public.get_super_admin_branch_management()'::regprocedure), 's', 'read is stable');
SELECT ok(NOT has_function_privilege('anon', 'public.create_branch_with_admin(text,text,uuid,text)', 'EXECUTE') AND NOT has_function_privilege('service_role', 'public.create_branch_with_admin(text,text,uuid,text)', 'EXECUTE') AND has_function_privilege('authenticated', 'public.create_branch_with_admin(text,text,uuid,text)', 'EXECUTE'), 'create ACL');
SELECT ok(NOT has_function_privilege('anon', 'public.get_super_admin_branch_management()', 'EXECUTE') AND NOT has_function_privilege('service_role', 'public.get_super_admin_branch_management()', 'EXECUTE') AND has_function_privilege('authenticated', 'public.get_super_admin_branch_management()', 'EXECUTE'), 'read ACL');
SELECT ok(has_schema_privilege('swiftpress_super_admin_branch_owner', 'public', 'USAGE') AND has_type_privilege('swiftpress_super_admin_branch_owner', 'public.user_role', 'USAGE'), 'SA-1 owner has only required schema and enum usage');
SELECT ok(NOT has_schema_privilege('swiftpress_super_admin_branch_owner', 'public', 'CREATE'), 'SA-1 owner has no persistent schema create');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_auth_members m WHERE m.member = 'swiftpress_super_admin_branch_owner'::regrole OR (m.roleid = 'swiftpress_super_admin_branch_owner'::regrole AND (m.member <> 'postgres'::regrole OR m.inherit_option OR m.set_option))), 'SA-1 owner has no usable or unexpected persistent membership');
SELECT ok(has_function_privilege('swiftpress_super_admin_branch_owner','public.current_profile_id()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_branch_owner','public.current_user_role()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_branch_owner','public.is_super_admin()','EXECUTE'), 'SA-1 owner can execute exact authorization dependencies');
SELECT ok(NOT has_function_privilege('swiftpress_super_admin_branch_owner','public.current_branch_id()','EXECUTE') AND NOT has_function_privilege('swiftpress_super_admin_branch_owner','public.can_access_branch(uuid)','EXECUTE'), 'SA-1 owner has no unrelated authorization helper grants');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_branch_owner','public.branches',column_name,'SELECT')) FROM unnest(ARRAY['id','name','address','is_active','created_at']) AS column_name), 'SA-1 owner can read approved branch columns');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_branch_owner','public.branches',column_name,'INSERT')) FROM unnest(ARRAY['name','address','is_active']) AS column_name), 'SA-1 owner can insert only required branch fields');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_branch_owner','public.profiles',column_name,'SELECT')) FROM unnest(ARRAY['id','full_name','role','branch_id','is_active']) AS column_name), 'SA-1 owner can read required profile fields');
SELECT ok((SELECT bool_and(has_column_privilege('swiftpress_super_admin_branch_owner','public.profiles',column_name,'INSERT')) FROM unnest(ARRAY['id','full_name','role','branch_id','is_active']) AS column_name), 'SA-1 owner can insert required profile fields');
SELECT ok(NOT has_column_privilege('swiftpress_super_admin_branch_owner','public.branches','queue_paused','SELECT') AND NOT has_column_privilege('swiftpress_super_admin_branch_owner','public.branches','id','INSERT') AND NOT has_column_privilege('swiftpress_super_admin_branch_owner','public.profiles','created_at','SELECT'), 'SA-1 owner has no unrelated branch or profile column grants');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.branches','UPDATE') AND NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.branches','DELETE') AND NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.profiles','UPDATE') AND NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.profiles','DELETE'), 'SA-1 owner cannot update or delete branches or profiles');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN ('public.branches'::regclass,'public.profiles'::regclass) AND a.grantee = 'swiftpress_super_admin_branch_owner'::regrole AND a.privilege_type IN ('SELECT','INSERT','UPDATE','DELETE')), 'SA-1 owner has no broad table grants');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_branch_owner','public.branch_inventory','INSERT') AND NOT has_table_privilege('swiftpress_super_admin_branch_owner','auth.users','SELECT'), 'SA-1 owner has no inventory insert or Auth user read');
SELECT ok(NOT has_column_privilege('swiftpress_function_owner','public.profiles','full_name','SELECT') AND NOT has_column_privilege('swiftpress_function_owner','public.profiles','role','INSERT') AND NOT has_column_privilege('swiftpress_function_owner','public.profiles','branch_id','INSERT') AND NOT has_column_privilege('swiftpress_function_owner','public.profiles','is_active','INSERT') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','UPDATE') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','DELETE'), 'frozen helper owner lacks name reads and new staff mutation authority');
SELECT is((SELECT count(*)::int FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'), 40, 'exactly forty public application base tables remain');
SELECT ok(to_regclass('public.one_active_super_admin_idx') IS NOT NULL AND to_regclass('public.at_most_one_active_branch_admin_idx') IS NOT NULL, 'identity indexes remain');

ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active = false WHERE role = 'super_admin'::public.user_role AND is_active;
INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT id, 'authenticated','authenticated',email,'test-only',now(),'{}'::jsonb,'{}'::jsonb,now(),now() FROM (VALUES
('00000000-0000-0000-0000-000001810001'::uuid,'test181-super@swiftpress.invalid'),
('00000000-0000-0000-0000-000001810002'::uuid,'test181-admin@swiftpress.invalid'),
('00000000-0000-0000-0000-000001810003'::uuid,'test181-customer@swiftpress.invalid'),
('00000000-0000-0000-0000-000001810004'::uuid,'test181-noprofile@swiftpress.invalid')) x(id,email);
INSERT INTO auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-0000-0000-000001810005','authenticated','authenticated','test181-inactive-super@swiftpress.invalid','test-only',now(),'{}'::jsonb,'{}'::jsonb,now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-0000-0000-000001810001','Test 181 Super Admin','super_admin',NULL,true),
('00000000-0000-0000-0000-000001810003','Test 181 Customer','customer',NULL,true),
('00000000-0000-0000-0000-000001810005','Test 181 Inactive Super','super_admin',NULL,false);
ALTER TABLE public.profiles ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claim.sub','',true);
SELECT throws_ok($$SELECT public.get_super_admin_branch_management()$$,'42501','Active Super Admin required','anonymous read denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A','B','00000000-0000-0000-0000-000001810002','C')$$,'42501','Active Super Admin required','anonymous create denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810003',true);
SELECT throws_ok($$SELECT public.get_super_admin_branch_management()$$,'42501','Active Super Admin required','customer read denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('Customer branch','B','00000000-0000-0000-0000-000001810002','C')$$,'42501','Active Super Admin required','customer create denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810004',true);
SELECT throws_ok($$SELECT public.get_super_admin_branch_management()$$,'42501','Active Super Admin required','no profile read denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810005',true);
SELECT throws_ok($$SELECT public.get_super_admin_branch_management()$$,'42501','Active Super Admin required','inactive Super Admin denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810001',true);
SELECT throws_ok($$SELECT public.create_branch_with_admin(NULL,'A','00000000-0000-0000-0000-000001810002','B')$$,'22023','Branch and initial administrator details are required','null name denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('  ','A','00000000-0000-0000-0000-000001810002','B')$$,'22023','Branch and initial administrator details are required','blank name denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A','  ','00000000-0000-0000-0000-000001810002','B')$$,'22023','Branch and initial administrator details are required','blank address denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A',NULL,'00000000-0000-0000-0000-000001810002','B')$$,'22023','Branch and initial administrator details are required','null address denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A','B',NULL,'C')$$,'22023','Branch and initial administrator details are required','null identity denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A','B','00000000-0000-0000-0000-000001810002',' ')$$,'22023','Branch and initial administrator details are required','blank full name denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('A','B','00000000-0000-0000-0000-000001810002',NULL)$$,'22023','Branch and initial administrator details are required','null full name denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('Test 181 Customer Attempt','B','00000000-0000-0000-0000-000001810003','C')$$,'23505','The supplied identity already has a SwiftPress profile','customer identity cannot be reassigned');
CREATE TEMP TABLE failed_create_before AS SELECT
  (SELECT count(*) FROM public.branches WHERE name = 'Test 181 Missing Auth') AS branches,
  (SELECT count(*) FROM public.profiles WHERE id = '00000000-0000-0000-0000-000001819999') AS profiles,
  (SELECT count(*) FROM public.branch_inventory) AS inventory;
SELECT throws_ok($$SELECT public.create_branch_with_admin('Test 181 Missing Auth','B','00000000-0000-0000-0000-000001819999','C')$$,'23503',NULL,'missing Auth user rejected');
SELECT is((SELECT count(*)::int FROM public.branches WHERE name = 'Test 181 Missing Auth'),(SELECT branches::int FROM failed_create_before),'failed create left no branch');
SELECT is((SELECT count(*)::int FROM public.profiles WHERE id = '00000000-0000-0000-0000-000001819999'),(SELECT profiles::int FROM failed_create_before),'failed create left no Branch Admin profile');
SELECT is((SELECT count(*)::int FROM public.branch_inventory),(SELECT inventory::int FROM failed_create_before),'failed create rolled back branch inventory initialization');

CREATE TEMP TABLE created_branch(id uuid) ON COMMIT DROP;
INSERT INTO created_branch SELECT public.create_branch_with_admin('  Test 181 Branch  ','  Test 181 Address  ','00000000-0000-0000-0000-000001810002','  Test 181 Admin  ');
SELECT ok((SELECT id IS NOT NULL FROM created_branch),'create returned branch UUID');
SELECT is((SELECT name FROM public.branches WHERE id = (SELECT id FROM created_branch)),'Test 181 Branch','name trimmed');
SELECT is((SELECT address FROM public.branches WHERE id = (SELECT id FROM created_branch)),'Test 181 Address','address trimmed');
SELECT is((SELECT is_active FROM public.branches WHERE id = (SELECT id FROM created_branch)),false,'new branch inactive');
SELECT is((SELECT full_name FROM public.profiles WHERE id = '00000000-0000-0000-0000-000001810002'),'Test 181 Admin','admin name trimmed');
SELECT ok((SELECT role = 'branch_admin'::public.user_role AND is_active AND branch_id = (SELECT id FROM created_branch) FROM public.profiles WHERE id = '00000000-0000-0000-0000-000001810002'),'active branch admin assigned');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810002',true);
SELECT throws_ok($$SELECT public.get_super_admin_branch_management()$$,'42501','Active Super Admin required','Branch Admin read denied');
SELECT throws_ok($$SELECT public.create_branch_with_admin('Staff branch','B','00000000-0000-0000-0000-000001810004','D')$$,'42501','Active Super Admin required','Branch Admin create denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000001810001',true);
SELECT is((SELECT count(*)::int FROM public.branch_inventory WHERE branch_id = (SELECT id FROM created_branch)),(SELECT count(*)::int FROM public.inventory_items),'existing inventory trigger initialized branch');
SELECT throws_ok($$SELECT public.create_branch_with_admin('test 181 branch','B','00000000-0000-0000-0000-000001810004','D')$$,'23505',NULL,'case-insensitive duplicate rejected');
SELECT is((SELECT count(*)::int FROM public.branches WHERE lower(name) = 'test 181 branch'),1,'duplicate left no second branch');
SELECT is((SELECT count(*)::int FROM public.profiles WHERE id = '00000000-0000-0000-0000-000001810004'),0,'duplicate left unused Auth identity without a SwiftPress profile');
SELECT throws_ok($$SELECT public.create_branch_with_admin('Test 181 Staff Attempt','B','00000000-0000-0000-0000-000001810002','D')$$,'23505','The supplied identity already has a SwiftPress profile','existing staff cannot be reassigned');
SELECT is((public.get_super_admin_branch_management()->>'display_name'),'Test 181 Super Admin','display name from active profile');
SELECT ok((public.get_super_admin_branch_management()->'branches') @> '[{"name":"Test 181 Branch","is_active":false,"branch_admin":{"full_name":"Test 181 Admin"}}]'::jsonb,'read includes inactive branch and admin');
INSERT INTO public.branches(name,address,is_active) VALUES ('Test 181 Unstaffed','Address',false);
SELECT ok((public.get_super_admin_branch_management()->'branches') @> '[{"name":"Test 181 Unstaffed","branch_admin":null}]'::jsonb,'unstaffed branch remains in read');
SELECT ok((SELECT array_agg(value->>'name' ORDER BY ordinal) = array_agg(value->>'name' ORDER BY lower(value->>'name'), value->>'id') FROM jsonb_array_elements(public.get_super_admin_branch_management()->'branches') WITH ORDINALITY AS e(value,ordinal)), 'branch projection ordered by normalized name and UUID');
SELECT throws_ok($$SELECT public.activate_branch(id) FROM public.branches WHERE name = 'Test 181 Unstaffed'$$,'55000',NULL,'unstaffed branch cannot activate');
SELECT public.activate_branch((SELECT id FROM created_branch));
SELECT ok((public.get_super_admin_branch_management()->'branches') @> '[{"name":"Test 181 Branch","is_active":true}]'::jsonb,'read includes active branch');
SELECT public.deactivate_branch((SELECT id FROM created_branch));
SELECT ok((SELECT NOT is_active FROM public.branches WHERE id = (SELECT id FROM created_branch)) AND EXISTS (SELECT 1 FROM public.profiles WHERE branch_id = (SELECT id FROM created_branch)),'deactivation preserves branch and profile');
SELECT is((SELECT count(*)::int FROM public.branch_inventory WHERE branch_id = (SELECT id FROM created_branch)),(SELECT count(*)::int FROM public.inventory_items),'deactivation preserves inventory');
SELECT ok((SELECT (public.get_super_admin_branch_management()->'counts'->>'total')::int = count(*) FROM public.branches),'total count correct');
SELECT ok((SELECT (public.get_super_admin_branch_management()->'counts'->>'active')::int = count(*) FROM public.branches WHERE is_active),'active count correct');
SELECT ok((SELECT (public.get_super_admin_branch_management()->'counts'->>'inactive')::int = count(*) FROM public.branches WHERE NOT is_active),'inactive count correct');
SELECT * FROM finish();
ROLLBACK;
