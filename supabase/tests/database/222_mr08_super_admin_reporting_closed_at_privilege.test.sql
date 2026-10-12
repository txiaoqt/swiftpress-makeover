-- Narrow additive reporting regression; disposable, rollback-only fixtures.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'41-table application contract retained');
SELECT ok(has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders','closed_at','SELECT'),'reporting owner can read closed_at');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.orders','SELECT'),'reporting owner has no whole-table SELECT');
SELECT is((SELECT array_agg(attname::text ORDER BY attname) FROM pg_attribute WHERE attrelid='public.orders'::regclass AND attnum>0 AND NOT attisdropped AND has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders',attname,'SELECT')),
  ARRAY['branch_id','closed_at','created_at','customer_id','guest_session_id','id','order_type','processing_started_at','queue_lane','service_code','status','total_amount']::text[],
  'compiled authority is exactly the ten preserved columns plus closed_at and total_amount');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x WHERE a.attrelid='public.orders'::regclass AND x.grantee='swiftpress_super_admin_reporting_owner'::regrole AND (x.privilege_type<>'SELECT' OR x.is_grantable OR x.grantor<>'postgres'::regrole)),'reporting column grants retain owner grantor and no grant option');
SELECT ok(NOT has_any_column_privilege('anon','public.orders','SELECT') AND NOT has_any_column_privilege('authenticated','public.orders','SELECT') AND NOT has_any_column_privilege('service_role','public.orders','SELECT'),'browser and service roles gain no direct order-column read');
SELECT ok((SELECT relrowsecurity AND NOT relforcerowsecurity AND relowner='postgres'::regrole FROM pg_class WHERE oid='public.orders'::regclass),'orders owner and RLS remain unchanged');
SELECT ok((SELECT polcmd='r' AND polpermissive AND polroles=ARRAY['swiftpress_super_admin_reporting_owner'::regrole::oid] AND pg_get_expr(polqual,polrelid) IN ('is_super_admin()','public.is_super_admin()') AND polwithcheck IS NULL FROM pg_policy WHERE polrelid='public.orders'::regclass AND polname='orders_sa5_reporting_select'),'Super Admin reporting RLS is preserved');
SELECT ok((SELECT proowner='swiftpress_super_admin_reporting_owner'::regrole AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure),'report RPC retains protected owner, definer and fixed search path');
SELECT is(md5(replace(pg_get_functiondef('public.get_super_admin_reports(uuid,date,date)'::regprocedure),chr(13),'')),'a9079fb4a7d2a986ef561a53bcfee1dc','Super Admin report body and formulas are unchanged');
SELECT is(md5(replace(pg_get_functiondef('public.get_branch_admin_reports(date,date)'::regprocedure),chr(13),'')),'020c50f3cb38238f32331027e98aa203','Branch Admin report body and metadata remain unchanged');
SELECT ok(has_table_privilege('swiftpress_registered_order_owner','public.orders','SELECT'),'existing Branch Admin report owner retains its order read');
SELECT ok(NOT has_function_privilege('anon','public.get_super_admin_reports(uuid,date,date)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_super_admin_reports(uuid,date,date)','EXECUTE'),'report RPC grants remain authenticated-only');
SELECT ok(NOT (SELECT rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls FROM pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner'),'reporting owner retains all seven safe role attributes');
SELECT ok(NOT has_schema_privilege('swiftpress_super_admin_reporting_owner','public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_super_admin_reporting_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)),'no schema CREATE or temporary owner membership is introduced');
SELECT ok(has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders','total_amount','SELECT'),'reporting invoker can read canonical quotation total');
SELECT ok((SELECT NOT prosecdef AND proowner='swiftpress_registered_order_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(replace(pg_get_functiondef(oid),chr(13),''))='760b010f4d7307b825823c3510ab43cd' FROM pg_proc WHERE oid='public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)'::regprocedure),'quotation helper retains invoker behavior, owner, body and fixed search path');
SELECT ok(NOT has_function_privilege('anon','public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)','EXECUTE') AND NOT has_function_privilege('authenticated','public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_mr08_average_order_value(uuid,timestamptz,timestamptz,text)','EXECUTE'),'quotation helper cannot be executed by browser or service roles');
CREATE TEMP TABLE reports222(scope text PRIMARY KEY,result jsonb);
GRANT SELECT,INSERT ON reports222 TO authenticated;
-- Only fixture construction suppresses lifecycle side effects. All CHECK/FK constraints
-- remain active, and triggers are restored before exercising protected RPCs.
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000222001','Reporting 222 A','Synthetic only',true),
 ('00000000-0000-4000-8000-000000222002','Reporting 222 B','Synthetic only',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-0000002220'||n)::uuid,'authenticated','authenticated','report222-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(11,15) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000222011','Report 222 Super Admin','super_admin',NULL,true),
 ('00000000-0000-4000-8000-000000222012','Report 222 Customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000222013','Report 222 Branch A','branch_admin','00000000-0000-4000-8000-000000222001',true),
 ('00000000-0000-4000-8000-000000222014','Report 222 Branch B','branch_admin','00000000-0000-4000-8000-000000222002',true),
 ('00000000-0000-4000-8000-000000222015','Report 222 Inactive Admin','super_admin',NULL,false);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,configuration_locked_at,calculation_snapshot)
SELECT ('00000000-0000-4000-8000-00000022210'||n)::uuid,
 CASE WHEN n=3 THEN '00000000-0000-4000-8000-000000222002'::uuid ELSE '00000000-0000-4000-8000-000000222001'::uuid END,
 '00000000-0000-4000-8000-000000222012','bw_print','registered','converted','a4',1,1,10,10,now(),'{"locked_total_amount":"10.00","copies":1}' FROM generate_series(1,3) n;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,closed_at,closure_actor,closure_approval_reference)
SELECT ('00000000-0000-4000-8000-00000022220'||n)::uuid,'REPORT-222-'||n,('00000000-0000-4000-8000-00000022210'||n)::uuid,
 CASE WHEN n=3 THEN '00000000-0000-4000-8000-000000222002'::uuid ELSE '00000000-0000-4000-8000-000000222001'::uuid END,
 '00000000-0000-4000-8000-000000222012','bw_print','registered',CASE WHEN n=3 THEN 'processing'::public.order_status ELSE 'confirmed'::public.order_status END,
 'standard',1,'a4',1,10,'B&W Print','{"locked_total_amount":"10.00","copies":1}',now(),now(),CASE WHEN n=3 THEN now() END,
 CASE WHEN n=2 THEN now() END,CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000222011'::uuid END,CASE WHEN n=2 THEN 'Synthetic approved closure 222' END
FROM generate_series(1,3) n;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000222011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$INSERT INTO reports222 SELECT 'all',public.get_super_admin_reports(NULL,(now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)$$,'active Super Admin reads all branches including closed history');
SELECT lives_ok($$INSERT INTO reports222 SELECT 'A',public.get_super_admin_reports('00000000-0000-4000-8000-000000222001',(now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)$$,'active Super Admin reads exact branch A');
SELECT lives_ok($$INSERT INTO reports222 SELECT 'B',public.get_super_admin_reports('00000000-0000-4000-8000-000000222002',(now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)$$,'active Super Admin reads exact branch B');
RESET ROLE;
SELECT is((SELECT result->'report'->>'scope' FROM reports222 WHERE scope='all'),'all_branches','consolidated scope is retained');
SELECT is((SELECT result->'report'->>'scope' FROM reports222 WHERE scope='A'),'branch','single-branch scope is retained');
SELECT is((SELECT (result->'kpis'->>'active_orders')::bigint FROM reports222 WHERE scope='A'),1::bigint,'closed branch-A order is excluded from active count');
SELECT is((SELECT (result->'order_operations'->'current_status_counts'->>'confirmed')::bigint FROM reports222 WHERE scope='A'),1::bigint,'closed Confirmed order is excluded from current status');
SELECT is((SELECT (result->'kpis'->>'active_orders')::bigint FROM reports222 WHERE scope='B'),1::bigint,'branch B retains its own active order');
SELECT is((SELECT (result->'order_operations'->'current_status_counts'->>'confirmed')::bigint FROM reports222 WHERE scope='B'),0::bigint,'branch B does not receive branch-A orders');
SELECT is((SELECT (result->'kpis'->>'orders_received')::bigint FROM reports222 WHERE scope='A'),2::bigint,'closed historical quotation still counts as received');
SELECT is((SELECT (result->'kpis'->>'average_order_value')::numeric FROM reports222 WHERE scope='A'),10::numeric,'closure does not rewrite quotation-based report formula');
SELECT is((SELECT (result->'kpis'->>'average_order_value')::numeric FROM reports222 WHERE scope='all'),10::numeric,'all-branch quotation average counts full canonical orders once');
SELECT is((SELECT (result->'kpis'->>'average_order_value')::numeric FROM reports222 WHERE scope='B'),10::numeric,'branch-B quotation average is independently scoped');
SELECT is((SELECT (result->'kpis'->>'collected_revenue')::numeric FROM reports222 WHERE scope='A'),0::numeric,'historical quotations without receipts do not invent gross collected funds');
SELECT is((SELECT (result->'kpis'->>'successful_payment_count')::bigint FROM reports222 WHERE scope='A'),0::bigint,'closed historical order values do not invent successful receipts');
SELECT is((SELECT closed_at IS NOT NULL FROM public.orders WHERE id='00000000-0000-4000-8000-000000222202'),true,'closed evidence remains stored');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000222012","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,current_date,current_date)$$,'42501','Active Super Admin required','customer denied');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000222013","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,current_date,current_date)$$,'42501','Active Super Admin required','Branch Admin denied Super Admin reports');
SELECT lives_ok($$INSERT INTO reports222 SELECT 'BA',public.get_branch_admin_reports((now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)$$,'Branch Admin retains authorized report access without new grants');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000222015","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,current_date,current_date)$$,'42501','Active Super Admin required','inactive Super Admin denied');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000222099","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,current_date,current_date)$$,'42501','Active Super Admin required','missing Super Admin profile denied');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,current_date,current_date)$$,'42501','Active Super Admin required','invalid authless Super Admin context denied');
RESET ROLE;
SELECT is((SELECT result->'report'->>'branch_name' FROM reports222 WHERE scope='BA'),'Reporting 222 A','Branch Admin reporting stays bound to its assigned branch');
SELECT is((SELECT (result->'kpis'->>'orders_received')::bigint FROM reports222 WHERE scope='BA'),2::bigint,'Branch Admin reporting excludes branch-B history');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'rollback fixtures add no public table');
SELECT * FROM finish();
ROLLBACK;
