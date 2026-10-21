BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT ok(EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_configuration_owner'),'dedicated configuration owner exists');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls) FROM pg_roles WHERE rolname='swiftpress_super_admin_configuration_owner'),'all seven owner attributes are safe');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='swiftpress_super_admin_configuration_owner'::regrole OR (m.roleid='swiftpress_super_admin_configuration_owner'::regrole AND (m.member<>'postgres'::regrole OR m.inherit_option OR m.set_option))),'no persistent owner membership');
SELECT ok(has_schema_privilege('swiftpress_super_admin_configuration_owner','public','USAGE') AND NOT has_schema_privilege('swiftpress_super_admin_configuration_owner','public','CREATE'),'no persistent schema CREATE');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_configuration_owner','auth.users','SELECT') AND NOT has_table_privilege('swiftpress_super_admin_configuration_owner','storage.objects','SELECT'),'no Auth or Storage access');
SELECT ok((SELECT bool_and(NOT has_table_privilege('swiftpress_super_admin_configuration_owner',tablename,privilege)) FROM (VALUES ('public.profiles','UPDATE'),('public.orders','UPDATE'),('public.order_submissions','UPDATE'),('public.payments','UPDATE'),('public.order_files','UPDATE'),('public.branch_inventory','UPDATE'),('public.inventory_transactions','UPDATE'),('public.inventory_usage_rules','INSERT'),('public.inventory_usage_rules','DELETE')) x(tablename,privilege)),'unrelated writes and usage-rule creation denied');
SELECT ok((SELECT bool_and(NOT has_table_privilege('swiftpress_super_admin_configuration_owner',format('%I.%I',n.nspname,c.relname),'DELETE')) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.relkind='r' AND n.nspname IN ('public','auth','storage')),'owner has no table DELETE privilege');
SELECT ok(has_column_privilege('swiftpress_super_admin_configuration_owner','public.inventory_usage_rules','is_active','UPDATE') AND NOT has_column_privilege('swiftpress_super_admin_configuration_owner','public.inventory_usage_rules','formula_parameters','UPDATE') AND NOT has_column_privilege('swiftpress_super_admin_configuration_owner','public.inventory_usage_rules','inventory_item_id','UPDATE'),'usage rule write restricted to is_active');
SELECT ok(has_column_privilege('swiftpress_super_admin_configuration_owner','public.shop_settings','shop_name','UPDATE') AND NOT has_column_privilege('swiftpress_super_admin_configuration_owner','public.shop_settings','currency_code','UPDATE') AND NOT has_column_privilege('swiftpress_super_admin_configuration_owner','public.shop_settings','logo_object_path','UPDATE'),'shop write columns narrow');
SELECT ok(has_column_privilege('swiftpress_super_admin_configuration_owner','public.document_print_rates','amount','INSERT') AND NOT has_column_privilege('swiftpress_super_admin_configuration_owner','public.document_print_rates','amount','UPDATE'),'rate amounts versioned only');
SELECT ok(has_function_privilege('swiftpress_super_admin_configuration_owner','public.current_profile_id()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_configuration_owner','public.current_user_role()','EXECUTE') AND has_function_privilege('swiftpress_super_admin_configuration_owner','public.is_super_admin()','EXECUTE'),'authorization helpers available');
SELECT ok(NOT has_column_privilege('swiftpress_function_owner','public.profiles','full_name','SELECT') AND NOT has_table_privilege('swiftpress_function_owner','public.profiles','UPDATE'),'shared helper owner remains frozen');

SELECT is((SELECT count(*)::int FROM pg_proc WHERE oid IN (
  'public.get_super_admin_global_configuration()'::regprocedure,
  'public.update_super_admin_shop_settings(text,text,boolean,timestamptz)'::regprocedure,
  'public.set_super_admin_service_active(text,boolean,boolean)'::regprocedure,
  'public.replace_super_admin_document_print_rate(uuid,numeric,boolean)'::regprocedure,
  'public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean)'::regprocedure,
  'public.replace_super_admin_photo_print_rate(uuid,numeric,boolean)'::regprocedure,
  'public.set_super_admin_finishing_active(text,boolean,boolean)'::regprocedure,
  'public.replace_super_admin_finishing_rate(uuid,numeric,boolean)'::regprocedure,
  'public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz)'::regprocedure,
  'public.create_super_admin_tarpaulin_size(text,numeric,numeric,text,integer,boolean,jsonb)'::regprocedure,
  'public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb)'::regprocedure,
  'public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb)'::regprocedure,
  'public.set_super_admin_tarpaulin_default_material(uuid,uuid)'::regprocedure,
  'public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text)'::regprocedure,
  'public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean)'::regprocedure,
  'public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean)'::regprocedure,
  'public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean)'::regprocedure,
  'public.promote_super_admin_configuration_item(text,text)'::regprocedure,
  'public.set_super_admin_photo_etc(uuid,integer,integer,jsonb)'::regprocedure
) AND proowner='swiftpress_super_admin_configuration_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]),19,'all nineteen external functions including Photo ETC use the dedicated owner and security contract');
SELECT ok((SELECT provolatile='s' FROM pg_proc WHERE oid='public.get_super_admin_global_configuration()'::regprocedure),'projection is stable');
SELECT ok((SELECT provolatile='v' FROM pg_proc WHERE oid='public.set_super_admin_photo_etc(uuid,integer,integer,jsonb)'::regprocedure),'Photo ETC mutation is volatile');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE '%super_admin_%' AND proowner='swiftpress_super_admin_configuration_owner'::regrole AND provolatile='v'),18,'all eighteen mutations including V5 Photo ETC are volatile');
SELECT ok((SELECT bool_and(NOT has_function_privilege('anon',oid,'EXECUTE') AND NOT has_function_privilege('service_role',oid,'EXECUTE') AND has_function_privilege('authenticated',oid,'EXECUTE') AND NOT EXISTS(SELECT 1 FROM aclexplode(COALESCE(proacl,acldefault('f',proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE')) FROM pg_proc WHERE proowner='swiftpress_super_admin_configuration_owner'::regrole AND proname IN ('get_super_admin_global_configuration','update_super_admin_shop_settings','set_super_admin_service_active','replace_super_admin_document_print_rate','replace_super_admin_book_binding_rate','replace_super_admin_photo_print_rate','set_super_admin_finishing_active','replace_super_admin_finishing_rate','update_super_admin_tarpaulin_settings','create_super_admin_tarpaulin_size','set_super_admin_tarpaulin_size_active','set_super_admin_tarpaulin_material_active','set_super_admin_tarpaulin_default_material','replace_super_admin_tarpaulin_rate','set_super_admin_tarpaulin_addon_active','replace_super_admin_tarpaulin_addon_rate','replace_super_admin_global_etc_baseline','promote_super_admin_configuration_item','set_super_admin_photo_etc')),'external ACL allows authenticated only');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND NOT has_function_privilege('anon','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND has_function_privilege('swiftpress_book_binding_cost_owner','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND has_function_privilege('swiftpress_bw_cost_owner','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND has_function_privilege('swiftpress_colored_cost_owner','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND has_function_privilege('swiftpress_photo_cost_owner','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE') AND has_function_privilege('swiftpress_registered_order_owner','public.swiftpress_require_active_service_for_proceed(text)','EXECUTE'),'internal Proceed helper has exact execution roles');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE oid IN ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure,'public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure) AND prosecdef AND provolatile='v' AND prorettype='jsonb'::regtype AND proconfig=ARRAY['search_path=pg_catalog','statement_timeout=60s']::text[] AND pg_get_functiondef(oid) LIKE '%swiftpress_require_active_service_for_proceed%'),5,'five Proceed definitions retain security and include the gate');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_book_binding_cost_owner' FROM pg_proc WHERE oid='public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) AND (SELECT pg_get_userbyid(proowner)='swiftpress_bw_cost_owner' FROM pg_proc WHERE oid='public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) AND (SELECT pg_get_userbyid(proowner)='swiftpress_colored_cost_owner' FROM pg_proc WHERE oid='public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) AND (SELECT pg_get_userbyid(proowner)='swiftpress_photo_cost_owner' FROM pg_proc WHERE oid='public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure) AND (SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure),'Proceed owners preserved');
SELECT ok(has_function_privilege('swiftpress_registered_order_owner','public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND has_function_privilege('swiftpress_registered_order_owner','public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND has_function_privilege('swiftpress_registered_order_owner','public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)','EXECUTE') AND has_function_privilege('authenticated','public.proceed_registered_customer_colored_print_submission(uuid)','EXECUTE'),'Proceed external ACLs preserved');
SELECT ok(pg_get_functiondef('public.proceed_registered_customer_tarpaulin_submission(uuid)'::regprocedure) NOT LIKE '%swiftpress_require_active_service_for_proceed%','Tarpaulin Proceed unchanged');
SELECT is((SELECT count(*)::int FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END),'forty-three public tables include MR04 transfer tables');
SELECT is((SELECT count(*)::int FROM pg_type WHERE typnamespace='public'::regnamespace AND typtype='e'),34,'no new public enum');
SELECT ok(to_regclass('public.one_active_super_admin_idx') IS NOT NULL,'one-active-Super-Admin index preserved');

INSERT INTO public.shop_settings(id) VALUES(1) ON CONFLICT(id) DO NOTHING;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000183001','authenticated','authenticated','sa3-super@swiftpress.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000183002','authenticated','authenticated','sa3-customer@swiftpress.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000183003','authenticated','authenticated','sa3-branch@swiftpress.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000183004','authenticated','authenticated','sa3-inactive@swiftpress.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000183005','authenticated','authenticated','sa3-noprofile@swiftpress.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000183010','SA3 Test Branch','Test',false);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000183010';
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000183001','SA3 Super','super_admin',NULL,true),
('00000000-0000-4000-8000-000000183002','SA3 Customer','customer',NULL,true),
('00000000-0000-4000-8000-000000183003','SA3 Branch','branch_admin','00000000-0000-4000-8000-000000183010',true),
('00000000-0000-4000-8000-000000183004','SA3 Inactive','super_admin',NULL,false);
ALTER TABLE public.profiles ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claim.sub','',true);
SELECT throws_ok($$SELECT public.get_super_admin_global_configuration()$$,'42501','Active Super Admin required','anonymous projection denied');
SELECT throws_ok($$SELECT public.set_super_admin_service_active('bw_print',true,false)$$,'42501','Active Super Admin required','anonymous mutation denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183002',true);
SELECT throws_ok($$SELECT public.get_super_admin_global_configuration()$$,'42501','Active Super Admin required','customer projection denied');
SELECT throws_ok($$SELECT public.replace_super_admin_photo_print_rate(NULL,1,false)$$,'42501','Active Super Admin required','customer mutation denied');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_photo_etc(NULL,90,420,'{}')$$,'42501','Active Super Admin required','ordinary authenticated customer cannot edit Photo ETC');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183003',true);
SELECT throws_ok($$SELECT public.get_super_admin_global_configuration()$$,'42501','Active Super Admin required','Branch Admin projection denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183004',true);
SELECT throws_ok($$SELECT public.get_super_admin_global_configuration()$$,'42501','Active Super Admin required','inactive Super Admin denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183005',true);
SELECT throws_ok($$SELECT public.get_super_admin_global_configuration()$$,'42501','Active Super Admin required','identity without profile denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183001',true);

SELECT is((public.get_super_admin_global_configuration()->>'display_name'),'SA3 Super','active Super Admin projection succeeds');
CREATE TEMP TABLE sa3_photo_etc_before ON COMMIT DROP AS SELECT id,configuration FROM public.photo_print_options WHERE code='package_2x2';
GRANT SELECT ON sa3_photo_etc_before TO authenticated;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_photo_etc(id,95,420,configuration) FROM sa3_photo_etc_before$$,'active authenticated Super Admin edits Photo ETC with valid expected state');
SELECT throws_ok($$SELECT public.set_super_admin_photo_etc(id,96,420,configuration) FROM sa3_photo_etc_before$$,'PT409','Photo ETC changed; refresh and retry','stale Photo ETC expected state fails');
RESET ROLE;
SELECT is(pg_catalog.jsonb_array_length(public.get_super_admin_global_configuration()->'services'),5,'exactly five services projected');
SELECT ok((SELECT array_agg(value->>'code' ORDER BY ordinal)=array_agg(value->>'code' ORDER BY (value->>'sort_order')::integer,value->>'code') FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'services') WITH ORDINALITY e(value,ordinal)),'services projected in deterministic order');
SELECT ok((public.get_super_admin_global_configuration() ?& ARRAY['shop_settings','services','coverage_tiers','document_print_rates','book_binding_rates','photo_print_options','photo_print_rates','finishing_options','finishing_rates','tarpaulin_settings','tarpaulin_sizes','tarpaulin_materials','tarpaulin_rates','tarpaulin_addon_options','tarpaulin_addon_rates','etc_baselines','provisional_summary']),'every approved section projected');
SELECT ok(NOT (public.get_super_admin_global_configuration() ?| ARRAY['orders','payments','auth_users','customer_profiles','claim_tokens']),'projection excludes transaction and Auth data');
SELECT ok((SELECT bool_and(e.value->>'branch_id' IS NULL) FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'etc_baselines') e),'only global ETC rows projected');
SELECT ok((SELECT count(*)=1 FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'tarpaulin_materials') e WHERE (e.value->>'is_active')::boolean AND (e.value->>'is_default')::boolean),'one active default material projected');

CREATE TEMP TABLE sa3_shop_before ON COMMIT DROP AS SELECT updated_at,logo_bucket,logo_object_path,currency_code FROM public.shop_settings WHERE id=1;
SELECT public.update_super_admin_shop_settings('  SwiftPress SA3  ','  Test tagline  ',true,(SELECT updated_at FROM sa3_shop_before));
SELECT ok((SELECT shop_name='SwiftPress SA3' AND tagline='Test tagline' AND currency_code='PHP' FROM public.shop_settings WHERE id=1),'shop update normalizes and preserves PHP');
SELECT ok((SELECT s.logo_bucket IS NOT DISTINCT FROM b.logo_bucket AND s.logo_object_path IS NOT DISTINCT FROM b.logo_object_path FROM public.shop_settings s,sa3_shop_before b WHERE s.id=1),'shop logo references unchanged');
SELECT throws_ok($$SELECT public.update_super_admin_shop_settings('Again','',true,'2000-01-01'::timestamptz)$$,'PT409','Shop settings changed; refresh and retry','stale shop timestamp rejected');

SELECT public.set_super_admin_service_active('bw_print',true,false);
SELECT ok((SELECT NOT is_active FROM public.services WHERE code='bw_print'),'service deactivated');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.public_service_catalog WHERE code='bw_print'),'inactive service hidden from public catalog');
SELECT throws_ok($$SELECT public.set_super_admin_service_active('bw_print',true,true)$$,'PT409','Service changed; refresh and retry','stale service state rejected');
SELECT public.set_super_admin_service_active('bw_print',false,true);
SELECT ok(EXISTS(SELECT 1 FROM public.public_service_catalog WHERE code='bw_print'),'service restored to public catalog');
SELECT throws_ok($$SELECT public.set_super_admin_service_active('unknown',true,false)$$,'22023','Invalid service activation','unknown service rejected');

UPDATE public.branches SET is_active=true WHERE id='00000000-0000-4000-8000-000000183010';
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES('00000000-0000-4000-8000-000000183011','00000000-0000-4000-8000-000000183010','sa3-test-hash','open',now()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,expires_at) VALUES
('00000000-0000-4000-8000-000000183101','00000000-0000-4000-8000-000000183010','00000000-0000-4000-8000-000000183002',NULL,'book_binding','registered','draft','a4',1,1,1,0,0,1,'{"files":[]}'::jsonb,now(),NULL),
('00000000-0000-4000-8000-000000183102','00000000-0000-4000-8000-000000183010','00000000-0000-4000-8000-000000183002',NULL,'bw_print','registered','draft','a4',1,NULL,0,0,0,0,'{}'::jsonb,now(),NULL),
('00000000-0000-4000-8000-000000183103','00000000-0000-4000-8000-000000183010',NULL,'00000000-0000-4000-8000-000000183011','colored_print','walk_in','draft','a4',1,NULL,0,0,0,0,'{}'::jsonb,now(),now()+interval '30 minutes'),
('00000000-0000-4000-8000-000000183104','00000000-0000-4000-8000-000000183010','00000000-0000-4000-8000-000000183002',NULL,'colored_print','registered','draft','a4',1,NULL,0,0,0,0,'{}'::jsonb,now(),NULL),
('00000000-0000-4000-8000-000000183105','00000000-0000-4000-8000-000000183010','00000000-0000-4000-8000-000000183002',NULL,'photo_print','registered','draft',NULL,1,NULL,0,0,0,0,'{}'::jsonb,now(),NULL);
UPDATE public.branches SET is_active=false WHERE id='00000000-0000-4000-8000-000000183010';
SELECT public.set_super_admin_service_active('book_binding',true,false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183002',true);
SELECT throws_ok($$SELECT public.proceed_registered_customer_book_binding_submission('00000000-0000-4000-8000-000000183101')$$,'55000','Service is unavailable for Proceed','unlocked Book Binding draft blocked');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183001',true);
SELECT public.set_super_admin_service_active('book_binding',false,true);
SELECT public.set_super_admin_service_active('bw_print',true,false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183002',true);
SELECT throws_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-4000-8000-000000183102')$$,'55000','Service is unavailable for Proceed','unlocked B&W draft blocked');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183001',true);
SELECT public.set_super_admin_service_active('bw_print',false,true);
SELECT public.set_super_admin_service_active('colored_print',true,false);
GRANT swiftpress_colored_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT USAGE ON SCHEMA extensions TO swiftpress_colored_cost_owner;
SET LOCAL ROLE swiftpress_colored_cost_owner;
SELECT throws_ok($$SELECT public.proceed_colored_print_submission_engine('00000000-0000-4000-8000-000000183103',NULL,'00000000-0000-4000-8000-000000183011','00000000-0000-4000-8000-000000183010')$$,'55000','Service is unavailable for Proceed','unlocked Guest Colored draft blocked');
RESET ROLE;
REVOKE swiftpress_colored_cost_owner FROM postgres;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183002',true);
SELECT throws_ok($$SELECT public.proceed_registered_customer_colored_print_submission('00000000-0000-4000-8000-000000183104')$$,'55000','Service is unavailable for Proceed','unlocked Registered Colored draft blocked');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183001',true);
SELECT public.set_super_admin_service_active('colored_print',false,true);
SELECT public.set_super_admin_service_active('photo_print',true,false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183002',true);
SELECT throws_ok($$SELECT public.proceed_registered_customer_photo_print_submission('00000000-0000-4000-8000-000000183105')$$,'55000','Service is unavailable for Proceed','unlocked Photo draft blocked');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000183001',true);
SELECT public.set_super_admin_service_active('photo_print',false,true);
SELECT is((SELECT count(*)::int FROM public.order_submissions WHERE id IN ('00000000-0000-4000-8000-000000183101','00000000-0000-4000-8000-000000183102','00000000-0000-4000-8000-000000183103','00000000-0000-4000-8000-000000183104','00000000-0000-4000-8000-000000183105') AND status='draft' AND configuration_locked_at IS NULL),5,'blocked drafts remain unlocked');

CREATE TEMP TABLE sa3_document_before ON COMMIT DROP AS SELECT r.* FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id WHERE r.is_active AND t.tier_code NOT IN ('bw_blank','bw_logo','colored_blank') ORDER BY r.id LIMIT 1;
CREATE TEMP TABLE sa3_document_new ON COMMIT DROP AS SELECT public.replace_super_admin_document_print_rate((SELECT id FROM sa3_document_before),(SELECT amount+1 FROM sa3_document_before),true) AS id;
SELECT ok((SELECT NOT is_active FROM public.document_print_rates WHERE id=(SELECT id FROM sa3_document_before)),'old document rate retained inactive');
SELECT ok((SELECT n.is_active AND n.service_code=b.service_code AND n.paper_size IS NOT DISTINCT FROM b.paper_size AND n.coverage_tier_id=b.coverage_tier_id AND n.amount=b.amount+1 FROM public.document_print_rates n,sa3_document_before b WHERE n.id=(SELECT id FROM sa3_document_new)),'new document rate keeps selector and changes amount');
SELECT throws_ok($$SELECT public.replace_super_admin_document_print_rate((SELECT id FROM sa3_document_before),1,false)$$,'PT409','Rate changed; refresh and retry','stale document rate rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_document_print_rate((SELECT r.id FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id WHERE t.tier_code='bw_blank' AND r.is_active LIMIT 1),1,false)$$,'55000','Fixed document rate cannot be replaced','B&W blank fixed');
SELECT throws_ok($$SELECT public.replace_super_admin_document_print_rate((SELECT r.id FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id WHERE t.tier_code='bw_logo' AND r.is_active LIMIT 1),1,false)$$,'55000','Fixed document rate cannot be replaced','B&W logo fixed');
SELECT throws_ok($$SELECT public.replace_super_admin_document_print_rate((SELECT r.id FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id WHERE t.tier_code='colored_blank' AND r.is_active LIMIT 1),1,false)$$,'55000','Fixed document rate cannot be replaced','Colored blank fixed');

CREATE TEMP TABLE sa3_book_before ON COMMIT DROP AS SELECT * FROM public.book_binding_rates WHERE is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE sa3_book_new ON COMMIT DROP AS SELECT public.replace_super_admin_book_binding_rate((SELECT id FROM sa3_book_before),201,101,51,51,'started_block'::public.book_binding_block_policy,2::smallint,5::smallint,21,true) AS id;
SELECT ok((SELECT NOT is_active FROM public.book_binding_rates WHERE id=(SELECT id FROM sa3_book_before)),'old Book Binding rule retained');
SELECT ok((SELECT n.paper_size=b.paper_size AND n.is_active AND n.base_page_limit=201 AND n.base_amount=101 FROM public.book_binding_rates n,sa3_book_before b WHERE n.id=(SELECT id FROM sa3_book_new)),'new Book Binding rule preserves paper selector');
CREATE TEMP TABLE sa3_photo_before ON COMMIT DROP AS SELECT * FROM public.photo_print_rates WHERE is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE sa3_photo_new ON COMMIT DROP AS SELECT public.replace_super_admin_photo_print_rate((SELECT id FROM sa3_photo_before),(SELECT amount+1 FROM sa3_photo_before),true) AS id;
SELECT ok((SELECT NOT is_active FROM public.photo_print_rates WHERE id=(SELECT id FROM sa3_photo_before)),'old Photo rate retained');
SELECT ok((SELECT n.photo_option_id=b.photo_option_id AND n.material IS NOT DISTINCT FROM b.material AND n.is_active FROM public.photo_print_rates n,sa3_photo_before b WHERE n.id=(SELECT id FROM sa3_photo_new)),'new Photo selector unchanged');
SELECT public.set_super_admin_finishing_active('staple',true,false);
SELECT ok((SELECT NOT is_active AND charging_basis='per_copy'::public.finishing_charging_basis FROM public.finishing_options WHERE code='staple'),'finishing activation preserves charging basis');
SELECT public.set_super_admin_finishing_active('staple',false,true);
CREATE TEMP TABLE sa3_finish_before ON COMMIT DROP AS SELECT * FROM public.finishing_rates WHERE is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE sa3_finish_new ON COMMIT DROP AS SELECT public.replace_super_admin_finishing_rate((SELECT id FROM sa3_finish_before),(SELECT amount+1 FROM sa3_finish_before),true) AS id;
SELECT ok((SELECT NOT is_active FROM public.finishing_rates WHERE id=(SELECT id FROM sa3_finish_before)) AND (SELECT is_active FROM public.finishing_rates WHERE id=(SELECT id FROM sa3_finish_new)),'finishing rate versioned');

SELECT throws_ok($$SELECT public.update_super_admin_tarpaulin_settings(1,1,1,1,1,1,10,150,(SELECT updated_at FROM public.tarpaulin_settings WHERE id=1))$$,'55000','Active Tarpaulin size conflicts with proposed settings','settings reject active size inconsistency');
SELECT public.update_super_admin_tarpaulin_settings((SELECT minimum_short_side_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT minimum_long_side_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT maximum_short_side_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT maximum_long_side_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT minimum_billable_area_sq_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT dimension_increment_ft FROM public.tarpaulin_settings WHERE id=1),(SELECT maximum_quantity FROM public.tarpaulin_settings WHERE id=1),(SELECT recommended_resolution_dpi FROM public.tarpaulin_settings WHERE id=1),(SELECT updated_at FROM public.tarpaulin_settings WHERE id=1));
SELECT ok((SELECT maximum_quantity>0 AND recommended_resolution_dpi>0 FROM public.tarpaulin_settings WHERE id=1),'valid Tarpaulin settings update succeeds');
SELECT ok((SELECT measurement_unit='ft' AND production_day_basis='calendar_days'::public.day_basis FROM public.tarpaulin_settings WHERE id=1),'Tarpaulin unit and day basis frozen');
CREATE TEMP TABLE sa3_size_new ON COMMIT DROP AS SELECT public.create_super_admin_tarpaulin_size('sa3_1x24',1,24,'SA3 1 x 24',999,true,(SELECT jsonb_agg(jsonb_build_object('material_id',id,'amount',100,'is_provisional',true)) FROM public.tarpaulin_materials WHERE is_active)) AS id;
SELECT ok((SELECT count(*) FROM public.tarpaulin_rates WHERE tarpaulin_size_id=(SELECT id FROM sa3_size_new) AND is_active)=(SELECT count(*) FROM public.tarpaulin_materials WHERE is_active),'new size has complete rate matrix');
SELECT throws_ok($$SELECT public.create_super_admin_tarpaulin_size('sa3_bad',1,23,'Bad',999,true,'[]'::jsonb)$$,'22023','Incomplete Tarpaulin rate matrix','incomplete size matrix rejected');
SELECT throws_ok($$SELECT public.create_super_admin_tarpaulin_size('sa3_duplicate',1,23,'Duplicate',999,true,(SELECT jsonb_agg(jsonb_build_object('material_id',(SELECT id FROM public.tarpaulin_materials WHERE is_active ORDER BY code LIMIT 1),'amount',100,'is_provisional',true)) FROM public.tarpaulin_materials WHERE is_active))$$,'22023','Duplicate Tarpaulin rate matrix entry','duplicate matrix material rejected');
SELECT is((SELECT count(*)::int FROM public.tarpaulin_sizes WHERE code='sa3_bad'),0,'failed size has no persisted row');
SELECT is((SELECT count(*)::int FROM public.tarpaulin_sizes WHERE code='sa3_duplicate'),0,'duplicate matrix leaves no size');
SELECT public.set_super_admin_tarpaulin_size_active((SELECT id FROM sa3_size_new),true,false,NULL);
SELECT ok((SELECT NOT is_active FROM public.tarpaulin_sizes WHERE id=(SELECT id FROM sa3_size_new)) AND NOT EXISTS(SELECT 1 FROM public.tarpaulin_rates WHERE tarpaulin_size_id=(SELECT id FROM sa3_size_new) AND is_active),'size deactivation retains history and deactivates rates');
SELECT ok((SELECT count(*) FROM jsonb_array_elements(public.get_super_admin_global_configuration()->'tarpaulin_sizes') e WHERE e.value->>'id'=(SELECT id::text FROM sa3_size_new) AND (e.value->>'is_active')::boolean=false)=1,'inactive size remains visible in projection');
SELECT is((public.get_super_admin_global_configuration()->'provisional_summary'->>'tarpaulin_sizes')::integer,(SELECT count(*)::integer FROM public.tarpaulin_sizes WHERE is_provisional),'provisional summary includes inactive current size');
SELECT public.promote_super_admin_configuration_item('tarpaulin_size',(SELECT id::text FROM sa3_size_new));
SELECT ok((SELECT NOT is_active AND NOT is_provisional FROM public.tarpaulin_sizes WHERE id=(SELECT id FROM sa3_size_new)),'inactive current size promotes without activation');
SELECT public.set_super_admin_tarpaulin_size_active((SELECT id FROM sa3_size_new),false,true,(SELECT jsonb_agg(jsonb_build_object('material_id',id,'amount',101,'is_provisional',false)) FROM public.tarpaulin_materials WHERE is_active));
SELECT ok((SELECT count(*) FROM public.tarpaulin_rates WHERE tarpaulin_size_id=(SELECT id FROM sa3_size_new))=2*(SELECT count(*) FROM public.tarpaulin_materials WHERE is_active),'size reactivation inserts new versions');

CREATE TEMP TABLE sa3_default_before ON COMMIT DROP AS SELECT id FROM public.tarpaulin_materials WHERE is_active AND is_default;
CREATE TEMP TABLE sa3_other_material ON COMMIT DROP AS SELECT id FROM public.tarpaulin_materials WHERE is_active AND NOT is_default ORDER BY code LIMIT 1;
CREATE TEMP TABLE sa3_inventory_before ON COMMIT DROP AS SELECT (SELECT count(*) FROM public.inventory_transactions) AS transaction_count,(SELECT coalesce(jsonb_agg(to_jsonb(b) ORDER BY to_jsonb(b)::text),'[]'::jsonb) FROM public.branch_inventory b) AS balances;
SELECT throws_ok($$SELECT public.set_super_admin_tarpaulin_material_active((SELECT id FROM sa3_default_before),true,false,NULL)$$,'55000','Default Tarpaulin material cannot be deactivated','default material cannot deactivate');
SELECT public.set_super_admin_tarpaulin_default_material((SELECT id FROM sa3_default_before),(SELECT id FROM sa3_other_material));
SELECT is((SELECT count(*)::int FROM public.tarpaulin_materials WHERE is_active AND is_default),1,'default switch keeps one active default');
CREATE TEMP TABLE sa3_material_contract_before ON COMMIT DROP AS SELECT m.inventory_item_id, r.id AS rule_id, to_jsonb(r)-'is_active'-'updated_at' AS rule_contract FROM public.tarpaulin_materials m JOIN public.inventory_usage_rules r ON r.service_code='tarpaulin_printing' AND r.tarpaulin_material_id=m.id WHERE m.id=(SELECT id FROM sa3_default_before);
UPDATE public.inventory_items SET is_active=false WHERE id=(SELECT inventory_item_id FROM sa3_material_contract_before);
SELECT ok((SELECT NOT is_active FROM public.inventory_items WHERE id=(SELECT inventory_item_id FROM sa3_material_contract_before)),'material fixture inventory item is inactive');
SELECT public.set_super_admin_tarpaulin_material_active((SELECT id FROM sa3_default_before),true,false,NULL);
SELECT ok((SELECT NOT is_active FROM public.tarpaulin_materials WHERE id=(SELECT id FROM sa3_default_before)) AND NOT EXISTS(SELECT 1 FROM public.tarpaulin_rates WHERE tarpaulin_material_id=(SELECT id FROM sa3_default_before) AND is_active),'material deactivation keeps material and deactivates rates');
SELECT ok((SELECT NOT is_active AND consumption_basis='per_square_foot'::public.inventory_consumption_basis AND formula_parameters='{"policy":"printed_area"}'::jsonb FROM public.inventory_usage_rules WHERE tarpaulin_material_id=(SELECT id FROM sa3_default_before)),'exact material usage rule disabled without formula change');
SELECT ok((SELECT NOT is_active FROM public.inventory_items WHERE id=(SELECT inventory_item_id FROM sa3_material_contract_before)) AND (SELECT inventory_item_id=(SELECT inventory_item_id FROM sa3_material_contract_before) FROM public.tarpaulin_materials WHERE id=(SELECT id FROM sa3_default_before)),'deactivation preserves inactive inventory item and mapping');
SELECT ok((SELECT NOT r.is_active AND r.id=b.rule_id AND to_jsonb(r)-'is_active'-'updated_at'=b.rule_contract FROM public.inventory_usage_rules r CROSS JOIN sa3_material_contract_before b WHERE r.id=b.rule_id),'deactivation preserves exact usage rule identity and frozen contract');
SELECT ok((SELECT transaction_count=(SELECT count(*) FROM public.inventory_transactions) AND balances=(SELECT coalesce(jsonb_agg(to_jsonb(b) ORDER BY to_jsonb(b)::text),'[]'::jsonb) FROM public.branch_inventory b) FROM sa3_inventory_before),'deactivation leaves inventory history and branch balances unchanged');
SELECT throws_ok($$SELECT public.set_super_admin_tarpaulin_material_active((SELECT id FROM sa3_default_before),false,true,(SELECT jsonb_agg(jsonb_build_object('size_id',id,'amount',102,'is_provisional',true)) FROM public.tarpaulin_sizes WHERE is_active))$$,'55000','Material inventory item unavailable','reactivation requires active mapped inventory item');
SELECT ok((SELECT NOT is_active FROM public.inventory_items WHERE id=(SELECT inventory_item_id FROM sa3_material_contract_before)) AND (SELECT NOT is_active FROM public.tarpaulin_materials WHERE id=(SELECT id FROM sa3_default_before)),'failed reactivation leaves inventory and material inactive');
UPDATE public.inventory_items SET is_active=true WHERE id=(SELECT inventory_item_id FROM sa3_material_contract_before);
SELECT public.set_super_admin_tarpaulin_material_active((SELECT id FROM sa3_default_before),false,true,(SELECT jsonb_agg(jsonb_build_object('size_id',id,'amount',102,'is_provisional',true)) FROM public.tarpaulin_sizes WHERE is_active));
SELECT ok((SELECT is_active FROM public.inventory_usage_rules WHERE tarpaulin_material_id=(SELECT id FROM sa3_default_before)) AND (SELECT count(*) FROM public.tarpaulin_rates WHERE tarpaulin_material_id=(SELECT id FROM sa3_default_before) AND is_active)=(SELECT count(*) FROM public.tarpaulin_sizes WHERE is_active),'material reactivation restores existing rule and full matrix');
SELECT ok((SELECT transaction_count=(SELECT count(*) FROM public.inventory_transactions) AND balances=(SELECT coalesce(jsonb_agg(to_jsonb(b) ORDER BY to_jsonb(b)::text),'[]'::jsonb) FROM public.branch_inventory b) FROM sa3_inventory_before),'material lifecycle leaves inventory quantities and history unchanged');
CREATE TEMP TABLE sa3_tarp_rate_before ON COMMIT DROP AS SELECT * FROM public.tarpaulin_rates WHERE is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE sa3_tarp_rate_new ON COMMIT DROP AS SELECT public.replace_super_admin_tarpaulin_rate((SELECT id FROM sa3_tarp_rate_before),(SELECT amount+1 FROM sa3_tarp_rate_before),true,'SA3 review') AS id;
SELECT ok((SELECT NOT is_active FROM public.tarpaulin_rates WHERE id=(SELECT id FROM sa3_tarp_rate_before)) AND (SELECT is_active FROM public.tarpaulin_rates WHERE id=(SELECT id FROM sa3_tarp_rate_new)),'Tarpaulin rate replacement retains old row');
SELECT throws_ok($$SELECT public.set_super_admin_tarpaulin_addon_active('four_corner_eyelets',true,false)$$,'55000','Included add-on cannot be deactivated','included add-on cannot deactivate');
SELECT throws_ok($$SELECT public.replace_super_admin_tarpaulin_addon_rate((SELECT id FROM public.tarpaulin_addon_rates WHERE addon_code='four_corner_eyelets' AND is_active),1,0,0,false)$$,'55000','Included add-on rate is fixed','included add-on rate cannot change');
CREATE TEMP TABLE sa3_addon_before ON COMMIT DROP AS SELECT * FROM public.tarpaulin_addon_rates WHERE is_active AND addon_code='layout_design' LIMIT 1;
CREATE TEMP TABLE sa3_addon_new ON COMMIT DROP AS SELECT public.replace_super_admin_tarpaulin_addon_rate((SELECT id FROM sa3_addon_before),(SELECT amount+1 FROM sa3_addon_before),60,120,true) AS id;
SELECT ok((SELECT NOT is_active FROM public.tarpaulin_addon_rates WHERE id=(SELECT id FROM sa3_addon_before)) AND (SELECT is_active AND minimum_extra_seconds=60 AND maximum_extra_seconds=120 FROM public.tarpaulin_addon_rates WHERE id=(SELECT id FROM sa3_addon_new)),'add-on rate versioned with timing');
CREATE TEMP TABLE sa3_etc_before ON COMMIT DROP AS SELECT * FROM public.etc_baselines WHERE branch_id IS NULL AND is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE sa3_etc_new ON COMMIT DROP AS SELECT public.replace_super_admin_global_etc_baseline((SELECT id FROM sa3_etc_before),60,120,true) AS id;
SELECT ok((SELECT NOT is_active FROM public.etc_baselines WHERE id=(SELECT id FROM sa3_etc_before)) AND (SELECT is_active AND branch_id IS NULL AND minimum_duration_seconds=60 AND maximum_duration_seconds=120 FROM public.etc_baselines WHERE id=(SELECT id FROM sa3_etc_new)),'global ETC baseline versioned');
CREATE TEMP TABLE sa3_branch_etc ON COMMIT DROP AS WITH inserted AS (INSERT INTO public.etc_baselines(baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) SELECT baseline_code,'00000000-0000-4000-8000-000000183010',baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,true,true FROM sa3_etc_before RETURNING id) SELECT id FROM inserted;
SELECT throws_ok($$SELECT public.replace_super_admin_global_etc_baseline((SELECT id FROM sa3_branch_etc),1,2,false)$$,'PT409','Global ETC baseline changed; refresh and retry','branch-specific ETC baseline rejected');
SELECT throws_ok($$SELECT public.replace_super_admin_global_etc_baseline('00000000-0000-4000-8000-000000183099',1,2,false)$$,'PT409','Global ETC baseline changed; refresh and retry','noncurrent ETC baseline rejected');
SELECT public.promote_super_admin_configuration_item('tarpaulin_rate',(SELECT id::text FROM sa3_tarp_rate_new));
SELECT ok((SELECT NOT is_provisional FROM public.tarpaulin_rates WHERE id=(SELECT id FROM sa3_tarp_rate_new)),'current provisional value promoted');
SELECT throws_ok($$SELECT public.promote_super_admin_configuration_item('tarpaulin_rate',(SELECT id::text FROM sa3_tarp_rate_new))$$,'PT409','Provisional item changed; refresh and retry','promoted value cannot be demoted or re-promoted');
SELECT throws_ok($$SELECT public.promote_super_admin_configuration_item('tarpaulin_rate',(SELECT id::text FROM sa3_tarp_rate_before))$$,'PT409','Provisional item changed; refresh and retry','inactive historical rate cannot promote');
SELECT throws_ok($$SELECT public.promote_super_admin_configuration_item('all','1')$$,'22023','Invalid provisional identifier','bulk promotion unavailable');

SELECT * FROM finish();
ROLLBACK;
