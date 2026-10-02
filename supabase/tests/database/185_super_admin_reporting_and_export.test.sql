BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(77);
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),40::bigint,'40 public tables');
SELECT ok(EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner'),'SA-5 owner exists');
SELECT ok(NOT (SELECT rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls FROM pg_roles WHERE rolname='swiftpress_super_admin_reporting_owner'),'owner has seven safe attributes');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='swiftpress_super_admin_reporting_owner'::regrole OR (m.roleid='swiftpress_super_admin_reporting_owner'::regrole AND (m.member<>'postgres'::regrole OR m.inherit_option OR m.set_option))),'no unsafe membership');
SELECT ok(has_schema_privilege('swiftpress_super_admin_reporting_owner','public','USAGE') AND NOT has_schema_privilege('swiftpress_super_admin_reporting_owner','public','CREATE'),'owner has usage, no create');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='v' AND relname IN ('vw_daily_sales','vw_service_performance','vw_branch_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_customer_activity','vw_queue_performance')),8::bigint,'eight ordinary reporting views');
SELECT ok(NOT EXISTS (SELECT 1 FROM (VALUES ('vw_daily_sales'),('vw_service_performance'),('vw_branch_performance'),('vw_inventory_status'),('vw_inventory_movement'),('vw_tarpaulin_production'),('vw_customer_activity'),('vw_queue_performance')) AS approved_view(name) WHERE NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.'||approved_view.name,'SELECT')),'SA-5 owner can read all eight approved reporting views');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind IN ('r','m') AND relname LIKE 'vw_%'),'no reporting tables or materialized views');
SELECT ok(EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure AND proowner='swiftpress_registered_order_owner'::regrole AND prosecdef AND provolatile='s' AND pronargs=2),'BA reader preserved');
SELECT ok(EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure AND proowner='swiftpress_super_admin_reporting_owner'::regrole AND prorettype='jsonb'::regtype AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[]),'SA-5 reader contract');
SELECT ok(has_function_privilege('authenticated','public.get_super_admin_reports(uuid,date,date)','EXECUTE') AND NOT has_function_privilege('anon','public.get_super_admin_reports(uuid,date,date)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_super_admin_reports(uuid,date,date)','EXECUTE'),'RPC ACL');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'no PUBLIC execution');
SELECT ok(NOT EXISTS(SELECT 1 FROM (VALUES ('vw_daily_sales'),('vw_service_performance'),('vw_branch_performance'),('vw_inventory_status'),('vw_inventory_movement'),('vw_tarpaulin_production'),('vw_customer_activity'),('vw_queue_performance')) x(name) WHERE has_table_privilege('authenticated','public.'||x.name,'SELECT') OR has_table_privilege('anon','public.'||x.name,'SELECT') OR has_table_privilege('service_role','public.'||x.name,'SELECT')),'browser and service roles cannot read views');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) a WHERE c.relnamespace='public'::regnamespace AND c.relname IN ('vw_daily_sales','vw_service_performance','vw_branch_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_customer_activity','vw_queue_performance') AND a.grantee=0 AND a.privilege_type='SELECT'),'no PUBLIC view reads');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.orders','INSERT,UPDATE,DELETE') AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.payments','INSERT,UPDATE,DELETE') AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.queue_entries','INSERT,UPDATE,DELETE') AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.inventory_transactions','INSERT,UPDATE,DELETE'),'owner cannot mutate operations');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.orders'::regclass) AND (SELECT relrowsecurity FROM pg_class WHERE oid='public.queue_entries'::regclass),'orders and queue RLS retained');
SELECT is((SELECT count(*) FROM pg_policies WHERE schemaname='public' AND policyname IN ('orders_sa5_reporting_select','queue_entries_sa5_reporting_select') AND cmd='SELECT'),2::bigint,'SA-5 SELECT policies');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='v' AND relname IN ('vw_daily_sales','vw_service_performance','vw_branch_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_customer_activity','vw_queue_performance') AND relowner='swiftpress_registered_order_owner'::regrole),8::bigint,'all reporting views retain common owner');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.branches','INSERT,UPDATE,DELETE') AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.profiles','INSERT,UPDATE,DELETE') AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.release_records','INSERT,UPDATE,DELETE'),'owner has no identity, branch or release mutation');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.inventory_usage_rules','SELECT,INSERT,UPDATE,DELETE'),'owner has no inventory rule authority');
SELECT ok((SELECT count(*)>2 FROM pg_policies WHERE schemaname='public' AND tablename IN ('orders','queue_entries')),'existing RLS policies remain');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.current_profile_id()','EXECUTE'),'SA-5 owner can execute profile identity helper');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.current_branch_id()','EXECUTE'),'SA-5 owner can execute branch identity helper');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.is_branch_admin_for(uuid)','EXECUTE'),'SA-5 owner can execute branch-admin policy helper');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.can_access_branch(uuid)','EXECUTE'),'SA-5 owner can execute branch-access policy helper');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.swiftpress_is_service_role_request()','EXECUTE'),'SA-5 owner can execute service-request policy helper');
SELECT ok(has_function_privilege('swiftpress_super_admin_reporting_owner','public.swiftpress_standard_lane_requires_registered(uuid)','EXECUTE'),'SA-5 owner can execute Standard-lane policy helper');
SELECT ok((SELECT count(*)=7 AND bool_and(has_column_privilege('swiftpress_super_admin_reporting_owner','public.orders',column_name,'SELECT')) FROM unnest(ARRAY['id','order_type','customer_id','guest_session_id','service_code','queue_lane','processing_started_at']) AS required(column_name)),'SA-5 owner can read seven additional orders policy-dependency columns');
SELECT ok((SELECT count(*)=8 AND bool_and(has_column_privilege('swiftpress_super_admin_reporting_owner','public.order_submissions',column_name,'SELECT')) FROM unnest(ARRAY['id','branch_id','customer_id','order_type','guest_session_id','service_code','status','configuration_locked_at']) AS required(column_name)) AND (SELECT count(*)=8 FROM pg_attribute a WHERE a.attrelid='public.order_submissions'::regclass AND a.attnum>0 AND NOT a.attisdropped AND has_column_privilege('swiftpress_super_admin_reporting_owner',a.attrelid,a.attnum,'SELECT')) AND NOT has_table_privilege('swiftpress_super_admin_reporting_owner','public.order_submissions','SELECT'),'SA-5 owner reads exactly eight approved submission policy-dependency columns');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid='public.order_submissions'::regclass AND 'swiftpress_super_admin_reporting_owner'::regrole=ANY(p.polroles)),'SA-5 owner has no submission row-visibility policy');
SELECT ok(EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid='public.payments'::regclass AND p.polname='payments_sa5_reporting_view_select' AND p.polcmd='r' AND p.polpermissive AND p.polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND pg_get_expr(p.polqual,p.polrelid) LIKE '%CURRENT_USER%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%swiftpress_super_admin_reporting_owner%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%is_super_admin()%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '% AND %'),'payments view-owner policy requires SA-5 context and Super Admin');
SELECT ok(EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid='public.release_records'::regclass AND p.polname='release_records_sa5_reporting_view_select' AND p.polcmd='r' AND p.polpermissive AND p.polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND pg_get_expr(p.polqual,p.polrelid) LIKE '%CURRENT_USER%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%swiftpress_super_admin_reporting_owner%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%is_super_admin()%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '% AND %'),'releases view-owner policy requires SA-5 context and Super Admin');
SELECT ok(EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid='public.branch_inventory'::regclass AND p.polname='branch_inventory_sa5_reporting_view_select' AND p.polcmd='r' AND p.polpermissive AND p.polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND pg_get_expr(p.polqual,p.polrelid) LIKE '%CURRENT_USER%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%swiftpress_super_admin_reporting_owner%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%is_super_admin()%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '% AND %'),'inventory snapshot view-owner policy requires SA-5 context and Super Admin');
SELECT ok(EXISTS(SELECT 1 FROM pg_policy p WHERE p.polrelid='public.inventory_transactions'::regclass AND p.polname='inventory_transactions_sa5_reporting_view_select' AND p.polcmd='r' AND p.polpermissive AND p.polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND pg_get_expr(p.polqual,p.polrelid) LIKE '%CURRENT_USER%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%swiftpress_super_admin_reporting_owner%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '%is_super_admin()%' AND pg_get_expr(p.polqual,p.polrelid) LIKE '% AND %'),'inventory movement view-owner policy requires SA-5 context and Super Admin');
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.release_records DISABLE TRIGGER USER;
ALTER TABLE public.inventory_items DISABLE TRIGGER USER;
ALTER TABLE public.branch_inventory DISABLE TRIGGER USER;
ALTER TABLE public.inventory_transactions DISABLE TRIGGER USER;
ALTER TABLE public.submission_tarpaulin_details DISABLE TRIGGER USER;

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-0000-0000-000000185001','Reports Branch A','185 Report Street',true),
 ('00000000-0000-0000-0000-000000185002','Reports Branch B','185 Hidden Street',false),
 ('00000000-0000-0000-0000-000000185003','Reports Branch C','185 Quiet Street',true)
ON CONFLICT(id) DO NOTHING;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-0000-0000-000000185011','authenticated','authenticated','reports-admin-a@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000185012','authenticated','authenticated','reports-admin-b@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000185013','authenticated','authenticated','reports-customer-1@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000185014','authenticated','authenticated','reports-customer-2@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000185015','authenticated','authenticated','reports-super@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000185016','authenticated','authenticated','reports-inactive@example.invalid','',now(),'{}','{}',now(),now())
ON CONFLICT(id) DO NOTHING;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000185011','Reports Admin A','branch_admin','00000000-0000-0000-0000-000000185001',true),
 ('00000000-0000-0000-0000-000000185012','Reports Admin B','branch_admin','00000000-0000-0000-0000-000000185002',true),
 ('00000000-0000-0000-0000-000000185013','Reports Customer 1','customer',NULL,true),
 ('00000000-0000-0000-0000-000000185014','Reports Customer 2','customer',NULL,true),
 ('00000000-0000-0000-0000-000000185015','Reports Super','super_admin',NULL,true),
 ('00000000-0000-0000-0000-000000185016','Reports Inactive','super_admin',NULL,false)
ON CONFLICT(id) DO UPDATE SET full_name=excluded.full_name,role=excluded.role,branch_id=excluded.branch_id,is_active=excluded.is_active;
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,created_at) VALUES
 ('00000000-0000-0000-0000-000000185021','00000000-0000-0000-0000-000000185001','REPORT-SECRET-A','open','2026-10-01 00:00+00','2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000185022','00000000-0000-0000-0000-000000185002','REPORT-SECRET-B','open','2026-10-01 00:00+00','2026-08-01 00:00+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot) VALUES
 ('00000000-0000-0000-0000-000000185101','00000000-0000-0000-0000-000000185001',NULL,'00000000-0000-0000-0000-000000185021','bw_print','walk_in','converted',2,5,100,100,'{}'),
 ('00000000-0000-0000-0000-000000185102','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'colored_print','registered','converted',1,4,200,200,'{}'),
 ('00000000-0000-0000-0000-000000185103','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'book_binding','registered','converted',1,20,400,400,'{}'),
 ('00000000-0000-0000-0000-000000185104','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185014',NULL,'photo_print','registered','converted',3,NULL,50,50,'{}'),
 ('00000000-0000-0000-0000-000000185105','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'tarpaulin_printing','registered','converted',2,1,300,300,'{}'),
 ('00000000-0000-0000-0000-000000185106','00000000-0000-0000-0000-000000185002',NULL,'00000000-0000-0000-0000-000000185022','bw_print','walk_in','converted',1,1,999,999,'{}')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at) VALUES
 ('00000000-0000-0000-0000-000000185201','R185-BW-A','00000000-0000-0000-0000-000000185101','00000000-0000-0000-0000-000000185001',NULL,'00000000-0000-0000-0000-000000185021','bw_print','walk_in','ready_for_claiming','standard',2,5,100,'Walk-In Customer','B&W Print','{}','2026-08-31 16:00+00','2026-08-31 16:00+00','2026-08-31 16:10+00','2026-08-31 16:30+00',NULL),
 ('00000000-0000-0000-0000-000000185202','R185-COLOR-A','00000000-0000-0000-0000-000000185102','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'colored_print','registered','completed','standard',1,4,200,'Reports Customer 1','Colored Print','{}','2026-08-31 15:59:59+00','2026-08-31 16:00+00','2026-08-31 16:20+00','2026-08-31 16:50+00','2026-09-01 01:00+00'),
 ('00000000-0000-0000-0000-000000185203','R185-BOOK-A','00000000-0000-0000-0000-000000185103','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'book_binding','registered','confirmed','standard',1,20,400,'Reports Customer 1','Book Binding','{}','2026-09-01 16:00+00','2026-09-01 16:00+00',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000185204','R185-PHOTO-A','00000000-0000-0000-0000-000000185104','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185014',NULL,'photo_print','registered','confirmed','standard',3,NULL,50,'Reports Customer 2','Photo Print','{"version":1,"service_code":"photo_print","photo_configuration":{"mode":"package","option_code":"package_2x2","option_name":"2Ã—2 Photo Package","dimensions":"2 Ã— 2 in","sets_or_pieces":3,"quantity_label":"Sets","included_quantity_per_set":4,"components":[{"size_code":"2x2","display_name":"2Ã—2","quantity":4,"total_quantity":12}],"total_physical_pieces":12,"material":"matte","material_display_name":"Matte Photo Paper","white_background_required":true,"selected_add_ons":[],"name_to_display":null,"base_unit_amount":50,"preparation_seconds":0,"add_on_seconds":0,"per_piece_seconds":0,"etc_seconds":0}}','2026-09-01 02:00+00','2026-09-01 02:05+00',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000185205','R185-TARP-A','00000000-0000-0000-0000-000000185105','00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185013',NULL,'tarpaulin_printing','registered','completed','tarpaulin',2,1,300,'Reports Customer 1','Tarpaulin Printing','{}','2026-09-01 03:00+00','2026-09-01 03:00+00','2026-09-01 04:00+00','2026-09-01 05:00+00','2026-09-01 06:00+00'),
 ('00000000-0000-0000-0000-000000185206','R185-BW-B','00000000-0000-0000-0000-000000185106','00000000-0000-0000-0000-000000185002',NULL,'00000000-0000-0000-0000-000000185022','bw_print','walk_in','completed','standard',1,1,999,'Hidden Customer','B&W Print','{}','2026-09-01 04:00+00','2026-09-01 04:00+00','2026-09-01 04:10+00','2026-09-01 04:20+00','2026-09-01 04:30+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at,failed_at,expires_at,created_at) VALUES
 ('00000000-0000-0000-0000-000000185301','00000000-0000-0000-0000-000000185101','00000000-0000-0000-0000-000000185201','00000000-0000-0000-0000-000000185001','cash','successful',100,'r185-success-cash','2026-08-31 16:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000185302','00000000-0000-0000-0000-000000185102','00000000-0000-0000-0000-000000185202','00000000-0000-0000-0000-000000185001','gcash_online','successful',200,'r185-success-online','2026-09-01 01:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000185303','00000000-0000-0000-0000-000000185103','00000000-0000-0000-0000-000000185203','00000000-0000-0000-0000-000000185001','cash','successful',400,'r185-success-end','2026-09-01 16:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000185304','00000000-0000-0000-0000-000000185104','00000000-0000-0000-0000-000000185204','00000000-0000-0000-0000-000000185001','cash','pending',50,'r185-pending',NULL,NULL,NULL,'2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000185305','00000000-0000-0000-0000-000000185104',NULL,'00000000-0000-0000-0000-000000185001','cash','failed',50,'r185-failed',NULL,'2026-09-01 03:00+00',NULL,'2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000185306','00000000-0000-0000-0000-000000185104',NULL,'00000000-0000-0000-0000-000000185001','cash','expired',50,'r185-expired',NULL,NULL,'2026-09-01 03:00+00','2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000185307','00000000-0000-0000-0000-000000185105','00000000-0000-0000-0000-000000185205','00000000-0000-0000-0000-000000185001','gcash_counter','successful',300,'r185-success-counter','2026-09-01 06:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000185308','00000000-0000-0000-0000-000000185106','00000000-0000-0000-0000-000000185206','00000000-0000-0000-0000-000000185002','cash','successful',999,'r185-hidden-payment','2026-09-01 07:00+00',NULL,NULL,'2026-08-01 00:00+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.queue_entries(id,order_id,branch_id,queue_lane,position,enqueued_at,removed_at) VALUES
 ('00000000-0000-0000-0000-000000185401','00000000-0000-0000-0000-000000185201','00000000-0000-0000-0000-000000185001','standard',1,'2026-08-31 16:00+00',NULL),
 ('00000000-0000-0000-0000-000000185402','00000000-0000-0000-0000-000000185202','00000000-0000-0000-0000-000000185001','standard',2,'2026-08-31 16:00+00','2026-09-01 01:00+00'),
 ('00000000-0000-0000-0000-000000185403','00000000-0000-0000-0000-000000185205','00000000-0000-0000-0000-000000185001','tarpaulin',1,'2026-09-01 03:00+00','2026-09-01 06:00+00'),
 ('00000000-0000-0000-0000-000000185404','00000000-0000-0000-0000-000000185206','00000000-0000-0000-0000-000000185002','standard',1,'2026-09-01 04:00+00',NULL)
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.submission_tarpaulin_details(submission_id,tarpaulin_size_id,tarpaulin_material_id,requested_width_ft,requested_height_ft,size_label_snapshot,material_name_snapshot,material_weight_oz_snapshot)
SELECT '00000000-0000-0000-0000-000000185105',size_record.id,material_record.id,2,3,'2 Ã— 3 ft',material_record.display_name,material_record.weight_oz
FROM (SELECT id FROM public.tarpaulin_sizes WHERE is_active ORDER BY sort_order LIMIT 1) size_record
CROSS JOIN (SELECT id,display_name,weight_oz FROM public.tarpaulin_materials WHERE is_active ORDER BY weight_oz LIMIT 1) material_record
ON CONFLICT(submission_id) DO NOTHING;

INSERT INTO public.release_records(id,order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,occurred_at) OVERRIDING SYSTEM VALUE VALUES
 (185001,'00000000-0000-0000-0000-000000185201','00000000-0000-0000-0000-000000185001','order_released','pin_entry','00000000-0000-0000-0000-000000185011','R185-BW-A','Walk-In Customer','walk_in','safe-fingerprint-185-a','2026-09-01 08:00+00'),
 (185002,'00000000-0000-0000-0000-000000185201','00000000-0000-0000-0000-000000185001','token_regenerated',NULL,'00000000-0000-0000-0000-000000185011','R185-BW-A','Walk-In Customer','walk_in','safe-fingerprint-185-b','2026-09-01 09:00+00'),
 (185003,'00000000-0000-0000-0000-000000185206','00000000-0000-0000-0000-000000185002','order_released','pin_entry','00000000-0000-0000-0000-000000185012','R185-BW-B','Hidden Customer','walk_in','safe-fingerprint-185-c','2026-09-01 10:00+00');

INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES
 ('00000000-0000-0000-0000-000000185501','report_paper_185','Report Paper 185','paper','sheet','ream',500,5,true,false)
ON CONFLICT(id) DO NOTHING;
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold) VALUES
 ('00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185501',5,5),
 ('00000000-0000-0000-0000-000000185002','00000000-0000-0000-0000-000000185501',999,1)
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE SET quantity_on_hand=excluded.quantity_on_hand,minimum_threshold=excluded.minimum_threshold;
INSERT INTO public.inventory_transactions(id,branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,created_at) OVERRIDING SYSTEM VALUE VALUES
 (185001,'00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185501',NULL,NULL,'manual_restock',10,0,10,'00000000-0000-0000-0000-000000185011','r185-restock','2026-08-31 16:00+00'),
 (185002,'00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185501',NULL,NULL,'manual_adjustment',-2,10,8,'00000000-0000-0000-0000-000000185011','r185-adjust','2026-09-01 01:00+00'),
 (185003,'00000000-0000-0000-0000-000000185001','00000000-0000-0000-0000-000000185501','00000000-0000-0000-0000-000000185201',185001,'automatic_deduction',-3,8,5,NULL,'r185-auto','2026-09-01 02:00+00'),
 (185004,'00000000-0000-0000-0000-000000185002','00000000-0000-0000-0000-000000185501',NULL,NULL,'manual_restock',999,0,999,'00000000-0000-0000-0000-000000185012','r185-hidden-stock','2026-09-01 03:00+00');


SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000185011',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')$$,'42501','Active Super Admin required','Branch Admin denied');
SELECT set_config('request.jwt.claim.sub','',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')$$,'42501','Active Super Admin required','authless request denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000185013',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')$$,'42501','Active Super Admin required','customer denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000185016',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')$$,'42501','Active Super Admin required','inactive profile denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000185099',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')$$,'42501','Active Super Admin required','missing profile denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000185015',true);
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,'2026-09-02','2026-09-01')$$,'22023','Valid inclusive reporting dates required','reversed range denied');
SELECT throws_ok($$SELECT public.get_super_admin_reports(NULL,NULL,'2026-09-01')$$,'22023','Valid inclusive reporting dates required','null date denied');
SELECT throws_ok($$SELECT public.get_super_admin_reports('00000000-0000-0000-0000-000000185999','2026-09-01','2026-09-01')$$,'P0002','Branch does not exist','unknown branch denied');
SELECT is((public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')->'report'->>'scope'),'all_branches','consolidated scope');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'report'->>'scope'),'branch','exact branch scope');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'orders_received')::int,3,'Manila received date');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'collected_revenue')::numeric,600::numeric,'successful paid-at revenue');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'revenue_payments'->'by_payment_method'->>'gcash_counter')::numeric,300::numeric,'counter payment breakdown');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'released_orders')::int,1,'real release action only');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'confirmed_orders')::int,4,'confirmed-at event date');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'completed_orders')::int,2,'completed-at event date');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'revenue_payments'->'by_payment_method'->>'gcash_online')::numeric,200::numeric,'online payment breakdown');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'revenue_payments'->'by_order_type'->>'registered')::numeric,500::numeric,'registered payment breakdown');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'current_standard_queue_count')::int,1,'current Standard queue snapshot');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'order_operations'->>'peak_ordering_hour')::int,0,'peak Manila hour includes midnight boundary');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'service_performance')),5::bigint,'five services');
SELECT ok(position('Reports Branch B' in (public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'branch_performance')::text)=0,'selected branch excludes B comparison');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'customer_activity'->'registered_customers') x WHERE x->>'branch_id'<>'00000000-0000-0000-0000-000000185001'),'selected customer rows belong to A');
SELECT is((public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')->'kpis'->>'collected_revenue')::numeric,1599::numeric,'all-branch revenue includes B');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185002','2026-09-01','2026-09-01')->'report'->>'selected_branch_name'),'Reports Branch B','inactive branch history allowed');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'queue_performance'->>'queue_entries')::int,2,'Tarpaulin excluded from Standard queue day');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'tarpaulin_production'->>'orders_received')::int,1,'Tarpaulin separate');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'kpis'->>'low_stock_items')::int,1,'low stock snapshot');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')->'branch_performance')),3::bigint,'zero-activity branch included in comparison');
SELECT is((SELECT (x->>'orders_received')::int FROM jsonb_array_elements(public.get_super_admin_reports(NULL,'2026-09-01','2026-09-01')->'branch_performance') x WHERE x->>'branch_id'='00000000-0000-0000-0000-000000185003'),0,'zero-activity branch has zero orders');
SELECT is((SELECT (x->>'orders_received')::int FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'customer_activity'->'registered_customers') x WHERE x->>'customer_id'='00000000-0000-0000-0000-000000185013'),1,'registered customer period orders');
SELECT is((SELECT (x->>'successful_payments')::int FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'customer_activity'->'registered_customers') x WHERE x->>'customer_id'='00000000-0000-0000-0000-000000185013'),2,'registered customer successful payments');
SELECT is((SELECT (x->>'collected_revenue')::numeric FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'customer_activity'->'registered_customers') x WHERE x->>'customer_id'='00000000-0000-0000-0000-000000185013'),500::numeric,'registered customer collected revenue');
SELECT is((SELECT (x->>'transaction_count')::int FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'resource_utilization') x WHERE x->>'item_code'='report_paper_185'),3,'inventory transaction count');
SELECT is((SELECT (x->>'automatic_consumption')::numeric FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'resource_utilization') x WHERE x->>'item_code'='report_paper_185'),3::numeric,'recorded automatic consumption');
SELECT is((SELECT (x->>'net_movement')::numeric FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'resource_utilization') x WHERE x->>'item_code'='report_paper_185'),5::numeric,'item net movement');
SELECT ok(position('report_paper_185' in (public.get_super_admin_reports('00000000-0000-0000-0000-000000185002','2026-09-01','2026-09-01')->'inventory_status')::text)>0,'inactive branch inventory remains visible');
SELECT ok(position('Reports Branch B' in (public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'queue_performance')::text)=0,'branch A queue excludes B');
SELECT ok(position('Reports Branch B' in (public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'tarpaulin_production')::text)=0,'branch A Tarpaulin excludes B');
SELECT is((public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'order_operations'->'current_status_counts'->>'completed')::int,2,'current status snapshot counts completed');
SELECT is((SELECT count(*) FROM public.orders WHERE id::text LIKE '%1852%'),6::bigint,'report read did not mutate orders');

SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'resource_utilization') x WHERE NOT x ? 'system_adjustment'),'Super Admin report includes signed System category');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_super_admin_reports('00000000-0000-0000-0000-000000185001','2026-09-01','2026-09-01')->'resource_utilization') x WHERE (x->>'net_movement')::numeric<>(x->>'manual_restock')::numeric+(x->>'manual_adjustment')::numeric+(x->>'system_adjustment')::numeric-(x->>'automatic_consumption')::numeric),'Super Admin report net reconciles every ledger category');

ROLLBACK;