BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'MR-02 introduces no table');
SELECT ok(NOT has_schema_privilege('swiftpress_super_admin_configuration_owner','public','CREATE'),'configuration owner retains no schema CREATE');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_super_admin_configuration_owner'::regrole AND member='postgres'::regrole AND (inherit_option OR set_option OR grantor='postgres'::regrole)),'temporary owner authority removed');
SELECT ok((SELECT bool_and(pg_get_userbyid(proowner)='swiftpress_super_admin_configuration_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']) FROM pg_proc WHERE proname IN ('get_super_admin_standard_pricing','replace_super_admin_standard_pricing_group','swiftpress_standard_pricing_group')),'new pricing functions retain dedicated owner and fixed search path');
SELECT ok(NOT has_function_privilege('anon','public.get_super_admin_standard_pricing()','EXECUTE') AND NOT has_function_privilege('service_role','public.replace_super_admin_standard_pricing_group(text,public.paper_size,numeric,numeric,boolean,jsonb)','EXECUTE'),'anonymous and service roles cannot manage pricing');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_standard_pricing_group(text,public.paper_size)','EXECUTE'),'internal group projection is protected');
CREATE TEMP TABLE mr02_actor AS SELECT COALESCE((SELECT id FROM public.profiles WHERE role='super_admin' ORDER BY is_active DESC LIMIT 1),'00000000-0000-4000-8000-000000210011'::uuid) AS id;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT id,'authenticated','authenticated','mr02-super-210@example.invalid','',now(),'{}','{}',now(),now() FROM mr02_actor WHERE NOT EXISTS(SELECT 1 FROM auth.users u WHERE u.id=mr02_actor.id);
INSERT INTO public.profiles(id,full_name,role,is_active) SELECT id,'MR02 Super 210','super_admin',true FROM mr02_actor WHERE NOT EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=mr02_actor.id);
UPDATE public.profiles SET is_active=true WHERE id=(SELECT id FROM mr02_actor);
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000210001','MR02 notifications branch','Synthetic Test 210',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000210012','authenticated','authenticated','mr02-branch-210@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000210013','authenticated','authenticated','mr02-customer-210@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-4000-8000-000000210012','MR02 Branch','branch_admin','00000000-0000-4000-8000-000000210001',true),('00000000-0000-4000-8000-000000210013','MR02 Customer','customer',NULL,true);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM mr02_actor),'role','authenticated')::text,true);
CREATE TEMP TABLE mr02_state(k text PRIMARY KEY,v jsonb);
GRANT SELECT,INSERT,UPDATE ON mr02_state TO authenticated;
-- Rollback-only test authority for this exact internal helper.
CREATE TEMP TABLE helper_authority_210 AS SELECT p.proacl,m.set_option,m.inherit_option,m.admin_option
 FROM pg_proc p LEFT JOIN pg_auth_members m ON m.roleid=p.proowner
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE p.oid='public.swiftpress_standard_pricing_group(text,public.paper_size)'::regprocedure;
GRANT swiftpress_super_admin_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_configuration_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_standard_pricing_group(text,public.paper_size) TO postgres;
RESET ROLE;
INSERT INTO mr02_state VALUES('bw',public.swiftpress_standard_pricing_group('bw_base',NULL)),('visual',public.swiftpress_standard_pricing_group('bw_visual',NULL)),('colored',public.swiftpress_standard_pricing_group('colored','a4'));
CREATE TEMP TABLE mr02_before AS SELECT (SELECT count(*) FROM public.document_print_rates) rate_count,(SELECT count(*) FROM public.staff_notifications) notification_count;
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_super_admin_standard_pricing()->'groups'),6,'exactly six independent pairs');
SELECT is((SELECT v->>'base' FROM mr02_state WHERE k='bw'),'1.50','approved B&W Base');
SELECT is((SELECT v->>'surcharge' FROM mr02_state WHERE k='bw'),'1.50','approved B&W Surcharge');
SELECT is((SELECT string_agg(value->>'amount',',' ORDER BY ord) FROM mr02_state,jsonb_array_elements(v->'rates') WITH ORDINALITY a(value,ord) WHERE k='bw'),'1.50,3.00,4.50,6.00','approved derived B&W prices');
SELECT is((SELECT string_agg(value->>'amount',',' ORDER BY ord) FROM mr02_state,jsonb_array_elements(v->'rates') WITH ORDINALITY a(value,ord) WHERE k='visual'),'1.00,2.00,3.00','independent B&W Visual');
SELECT is((SELECT string_agg(value->>'amount',',' ORDER BY ord) FROM mr02_state,jsonb_array_elements(v->'rates') WITH ORDINALITY a(value,ord) WHERE k='colored'),'5.00,8.00,11.00,14.00','approved derived Colored prices');
SELECT lives_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,1.50,1.50,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'no-op succeeds');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,-1,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'negative money rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,1.001,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'excess precision rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,1.500,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'excess input scale rejected even with trailing zero');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,'NaN',1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'NaN rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,'Infinity',1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'nonfinite rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,9999999999,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'22023',NULL,'overflow rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('colored',NULL,5,3,false,(SELECT v->'rates' FROM mr02_state WHERE k='colored'))$$,'22023',NULL,'invalid paper selector rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,2,1,false,'[]')$$,'PT409',NULL,'stale token rejected safely');
SELECT throws_ok($$SELECT public.replace_super_admin_document_print_rate(((SELECT v->'rates' FROM mr02_state WHERE k='bw')->0->>'id')::uuid,2,false)$$,'55000',NULL,'individual-tier bypass rejected');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.document_print_rates),(SELECT rate_count FROM mr02_before),'no-op and failures preserve history count');
SELECT is((SELECT count(*) FROM public.staff_notifications),(SELECT notification_count FROM mr02_before),'no-op and failures emit no notification');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,2,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'atomic group save succeeds');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,3,1,false,(SELECT v->'rates' FROM mr02_state WHERE k='bw'))$$,'PT409',NULL,'second stale submission rejected');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.document_print_rates),(SELECT rate_count+3 FROM mr02_before),'only three changed values create versions');
SELECT is((SELECT count(*) FROM public.document_print_rates WHERE id IN(SELECT (value->>'id')::uuid FROM mr02_state,jsonb_array_elements(v->'rates') WHERE k='bw')),4::bigint,'historical IDs retained');
SELECT is((SELECT public.swiftpress_standard_pricing_group('bw_visual',NULL)),(SELECT v FROM mr02_state WHERE k='visual'),'visual group unaffected');
SELECT is((SELECT public.swiftpress_standard_pricing_group('colored','a4')),(SELECT v FROM mr02_state WHERE k='colored'),'Colored group unaffected');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000210012'),1::bigint,'one logical operational notification reaches synthetic Branch Admin');
SELECT is((SELECT jsonb_array_length(data->'changes') FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000210012'),3,'notification contains every changed operational tier');
SELECT ok((SELECT bool_and(jsonb_typeof(change->'old_value')='number' AND jsonb_typeof(change->'new_value')='number') FROM public.staff_notifications n,jsonb_array_elements(n.data->'changes') change WHERE recipient_profile_id='00000000-0000-4000-8000-000000210012'),'notification retains typed old/new amounts');
SELECT ok((SELECT bool_and(prosrc !~ 'ERRCODE\s*=\s*''40001''') FROM pg_proc WHERE proname IN ('replace_super_admin_standard_pricing_group','replace_super_admin_document_print_rate')),'no application 40001');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.replace_super_admin_standard_pricing_group(''colored'',%L::public.paper_size,%s,2,false,%L::jsonb)',g->>'paper_size',5+ord,g->'rates'),g->>'paper_size'||': independent selector saves') FROM jsonb_array_elements(public.get_super_admin_standard_pricing()->'groups') WITH ORDINALITY a(g,ord) WHERE g->>'group'='colored';
SELECT is((g->>'base')::numeric,5+ord::numeric,g->>'paper_size'||': distinct paper Base retained') FROM jsonb_array_elements(public.get_super_admin_standard_pricing()->'groups') WITH ORDINALITY a(g,ord) WHERE g->>'group'='colored';
RESET ROLE;
SELECT is(public.swiftpress_standard_pricing_group('bw_visual',NULL),(SELECT v FROM mr02_state WHERE k='visual'),'Colored selector saves retain independent Visual values');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE proname IN('calculate_bw_print_cost_engine','calculate_colored_print_cost_engine','calculate_registered_customer_colored_print_cost_engine') AND prosrc NOT LIKE '%pg_advisory_xact_lock_shared%swiftpress:super-admin:global-configuration%'),'cost readers share the group mutation lock');
SET LOCAL ROLE swiftpress_super_admin_configuration_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_standard_pricing_group(text,public.paper_size) FROM postgres;
RESET ROLE;
DO $restore_helper$ DECLARE b record; BEGIN
 SELECT * INTO STRICT b FROM pg_temp.helper_authority_210;
 IF b.set_option IS NULL THEN
  REVOKE swiftpress_super_admin_configuration_owner FROM postgres GRANTED BY postgres;
 ELSE
  EXECUTE format('GRANT swiftpress_super_admin_configuration_owner TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',b.admin_option,b.inherit_option,b.set_option);
 END IF;
END $restore_helper$;
SELECT ok((SELECT proacl IS NOT DISTINCT FROM (SELECT proacl FROM helper_authority_210) FROM pg_proc WHERE oid='public.swiftpress_standard_pricing_group(text,public.paper_size)'::regprocedure),'exact helper ACL restored');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000210012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_super_admin_standard_pricing()$$,'42501',NULL,'Branch Admin cannot manage pricing');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000210013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_base',NULL,2,1,false,'[]')$$,'42501',NULL,'Customer cannot change pricing');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM mr02_actor),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_visual',NULL,9999999999,0.40,false,(SELECT v->'rates' FROM mr02_state WHERE k='visual'))$$,'Visual uses two surcharge steps at the currency upper bound');
SELECT throws_ok($$SELECT public.replace_super_admin_standard_pricing_group('bw_visual',NULL,9999999999,0.50,false,public.get_super_admin_standard_pricing()->'groups'->1->'rates')$$,'22023',NULL,'Visual overflow fails atomically');
RESET ROLE;
UPDATE public.profiles SET is_active=false WHERE id=(SELECT id FROM mr02_actor);
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM mr02_actor),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_super_admin_standard_pricing()$$,'42501',NULL,'inactive Super Admin denied');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
