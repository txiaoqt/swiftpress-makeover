BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

-- Six internal views, one protected reader, and no reporting persistence.
SELECT is((SELECT count(*) FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relname IN ('vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance') AND c.relkind='v'),6::bigint,'all six BA-7 reporting objects are views');
SELECT ok(to_regclass('public.vw_daily_sales') IS NOT NULL,'daily-sales view exists');
SELECT ok(to_regclass('public.vw_service_performance') IS NOT NULL,'service-performance view exists');
SELECT ok(to_regclass('public.vw_inventory_status') IS NOT NULL,'inventory-status view exists');
SELECT ok(to_regclass('public.vw_inventory_movement') IS NOT NULL,'inventory-movement view exists');
SELECT ok(to_regclass('public.vw_tarpaulin_production') IS NOT NULL,'tarpaulin-production view exists');
SELECT ok(to_regclass('public.vw_queue_performance') IS NOT NULL,'queue-performance view exists');
SELECT ok(EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.vw_branch_performance') AND relkind='v'),'approved branch-performance ordinary view exists');
SELECT ok(EXISTS (SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.vw_customer_activity') AND relkind='v'),'approved customer-activity ordinary view exists');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'BA-7 preserves exactly 40 public application tables');
SELECT ok(to_regprocedure('public.get_branch_admin_reports(date,date)') IS NOT NULL,'protected report reader has the approved signature');
SELECT is((SELECT pronargs FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.get_branch_admin_reports(date,date)')),2::smallint,'reader has no caller-supplied branch parameter');
SELECT ok((SELECT prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.get_branch_admin_reports(date,date)')),'reader is STABLE SECURITY DEFINER with a safe search_path');
SELECT is((SELECT r.rolname FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner WHERE p.oid=to_regprocedure('public.get_branch_admin_reports(date,date)')),'swiftpress_registered_order_owner','reader uses the existing protected non-login owner');
SELECT ok(NOT (SELECT rolcanlogin OR rolsuper OR rolbypassrls FROM pg_catalog.pg_roles WHERE rolname='swiftpress_registered_order_owner'),'reader owner cannot log in, is not superuser, and cannot bypass RLS');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_reports(date,date)','EXECUTE'),'authenticated can invoke the internally protected reader');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_reports(date,date)','EXECUTE'),'anon has no report-reader execute ACL');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_reports(date,date)','EXECUTE'),'service_role has no report-reader execute ACL');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) acl WHERE p.oid=to_regprocedure('public.get_branch_admin_reports(date,date)') AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),'PUBLIC has no report-reader execute ACL');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(c.relacl,pg_catalog.acldefault('r',c.relowner))) acl WHERE n.nspname='public' AND c.relname IN ('vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance') AND acl.grantee=0 AND acl.privilege_type='SELECT'),'PUBLIC has no direct reporting-view reads');
SELECT is((SELECT count(*) FROM unnest(ARRAY['vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance']) name WHERE has_table_privilege('authenticated','public.'||name,'SELECT')),0::bigint,'authenticated has no direct global reporting-view reads');
SELECT is((SELECT count(*) FROM unnest(ARRAY['vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance']) name WHERE has_table_privilege('anon','public.'||name,'SELECT')),0::bigint,'anon has no direct reporting-view reads');
SELECT is((SELECT count(*) FROM unnest(ARRAY['vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance']) name WHERE has_table_privilege('service_role','public.'||name,'SELECT')),0::bigint,'service_role has no direct global reporting-view reads');
SELECT is((SELECT count(*) FROM unnest(ARRAY['vw_daily_sales','vw_service_performance','vw_inventory_status','vw_inventory_movement','vw_tarpaulin_production','vw_queue_performance']) name WHERE has_table_privilege('authenticated','public.'||name,'INSERT,UPDATE,DELETE')),0::bigint,'reporting views expose no authenticated mutation ACL');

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
 ('00000000-0000-0000-0000-000000157001','Reports Branch A','157 Report Street',true),
 ('00000000-0000-0000-0000-000000157002','Reports Branch B','157 Hidden Street',true)
ON CONFLICT(id) DO NOTHING;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-0000-0000-000000157011','authenticated','authenticated','reports-admin-a@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000157012','authenticated','authenticated','reports-admin-b@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000157013','authenticated','authenticated','reports-customer-1@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000157014','authenticated','authenticated','reports-customer-2@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000157015','authenticated','authenticated','reports-super@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000157016','authenticated','authenticated','reports-inactive@example.invalid','',now(),'{}','{}',now(),now())
ON CONFLICT(id) DO NOTHING;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000157011','Reports Admin A','branch_admin','00000000-0000-0000-0000-000000157001',true),
 ('00000000-0000-0000-0000-000000157012','Reports Admin B','branch_admin','00000000-0000-0000-0000-000000157002',true),
 ('00000000-0000-0000-0000-000000157013','Reports Customer 1','customer',NULL,true),
 ('00000000-0000-0000-0000-000000157014','Reports Customer 2','customer',NULL,true),
 ('00000000-0000-0000-0000-000000157015','Reports Super','super_admin',NULL,true),
 ('00000000-0000-0000-0000-000000157016','Reports Inactive','branch_admin','00000000-0000-0000-0000-000000157001',false)
ON CONFLICT(id) DO UPDATE SET full_name=excluded.full_name,role=excluded.role,branch_id=excluded.branch_id,is_active=excluded.is_active;
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,created_at) VALUES
 ('00000000-0000-0000-0000-000000157021','00000000-0000-0000-0000-000000157001','REPORT-SECRET-A','open','2026-10-01 00:00+00','2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000157022','00000000-0000-0000-0000-000000157002','REPORT-SECRET-B','open','2026-10-01 00:00+00','2026-08-01 00:00+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot) VALUES
 ('00000000-0000-0000-0000-000000157101','00000000-0000-0000-0000-000000157001',NULL,'00000000-0000-0000-0000-000000157021','bw_print','walk_in','converted',2,5,100,100,'{}'),
 ('00000000-0000-0000-0000-000000157102','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'colored_print','registered','converted',1,4,200,200,'{}'),
 ('00000000-0000-0000-0000-000000157103','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'book_binding','registered','converted',1,20,400,400,'{}'),
 ('00000000-0000-0000-0000-000000157104','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157014',NULL,'photo_print','registered','converted',3,NULL,50,50,'{}'),
 ('00000000-0000-0000-0000-000000157105','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'tarpaulin_printing','registered','converted',2,1,300,300,'{}'),
 ('00000000-0000-0000-0000-000000157106','00000000-0000-0000-0000-000000157002',NULL,'00000000-0000-0000-0000-000000157022','bw_print','walk_in','converted',1,1,999,999,'{}')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at) VALUES
 ('00000000-0000-0000-0000-000000157201','R157-BW-A','00000000-0000-0000-0000-000000157101','00000000-0000-0000-0000-000000157001',NULL,'00000000-0000-0000-0000-000000157021','bw_print','walk_in','ready_for_claiming','standard',2,5,100,'Walk-In Customer','B&W Print','{}','2026-08-31 16:00+00','2026-08-31 16:00+00','2026-08-31 16:10+00','2026-08-31 16:30+00',NULL),
 ('00000000-0000-0000-0000-000000157202','R157-COLOR-A','00000000-0000-0000-0000-000000157102','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'colored_print','registered','completed','standard',1,4,200,'Reports Customer 1','Colored Print','{}','2026-08-31 15:59:59+00','2026-08-31 16:00+00','2026-08-31 16:20+00','2026-08-31 16:50+00','2026-09-01 01:00+00'),
 ('00000000-0000-0000-0000-000000157203','R157-BOOK-A','00000000-0000-0000-0000-000000157103','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'book_binding','registered','confirmed','standard',1,20,400,'Reports Customer 1','Book Binding','{}','2026-09-01 16:00+00','2026-09-01 16:00+00',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000157204','R157-PHOTO-A','00000000-0000-0000-0000-000000157104','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157014',NULL,'photo_print','registered','confirmed','standard',3,NULL,50,'Reports Customer 2','Photo Print','{"version":1,"service_code":"photo_print","photo_configuration":{"mode":"package","option_code":"package_2x2","option_name":"2×2 Photo Package","dimensions":"2 × 2 in","sets_or_pieces":3,"quantity_label":"Sets","included_quantity_per_set":4,"components":[{"size_code":"2x2","display_name":"2×2","quantity":4,"total_quantity":12}],"total_physical_pieces":12,"material":"matte","material_display_name":"Matte Photo Paper","white_background_required":true,"selected_add_ons":[],"name_to_display":null,"base_unit_amount":50,"preparation_seconds":0,"add_on_seconds":0,"per_piece_seconds":0,"etc_seconds":0}}','2026-09-01 02:00+00','2026-09-01 02:05+00',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000157205','R157-TARP-A','00000000-0000-0000-0000-000000157105','00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157013',NULL,'tarpaulin_printing','registered','completed','tarpaulin',2,1,300,'Reports Customer 1','Tarpaulin Printing','{}','2026-09-01 03:00+00','2026-09-01 03:00+00','2026-09-01 04:00+00','2026-09-01 05:00+00','2026-09-01 06:00+00'),
 ('00000000-0000-0000-0000-000000157206','R157-BW-B','00000000-0000-0000-0000-000000157106','00000000-0000-0000-0000-000000157002',NULL,'00000000-0000-0000-0000-000000157022','bw_print','walk_in','completed','standard',1,1,999,'Hidden Customer','B&W Print','{}','2026-09-01 04:00+00','2026-09-01 04:00+00','2026-09-01 04:10+00','2026-09-01 04:20+00','2026-09-01 04:30+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at,failed_at,expires_at,created_at) VALUES
 ('00000000-0000-0000-0000-000000157301','00000000-0000-0000-0000-000000157101','00000000-0000-0000-0000-000000157201','00000000-0000-0000-0000-000000157001','cash','successful',100,'r157-success-cash','2026-08-31 16:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000157302','00000000-0000-0000-0000-000000157102','00000000-0000-0000-0000-000000157202','00000000-0000-0000-0000-000000157001','gcash_online','successful',200,'r157-success-online','2026-09-01 01:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000157303','00000000-0000-0000-0000-000000157103','00000000-0000-0000-0000-000000157203','00000000-0000-0000-0000-000000157001','cash','successful',400,'r157-success-end','2026-09-01 16:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000157304','00000000-0000-0000-0000-000000157104','00000000-0000-0000-0000-000000157204','00000000-0000-0000-0000-000000157001','cash','pending',50,'r157-pending',NULL,NULL,NULL,'2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000157305','00000000-0000-0000-0000-000000157104',NULL,'00000000-0000-0000-0000-000000157001','cash','failed',50,'r157-failed',NULL,'2026-09-01 03:00+00',NULL,'2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000157306','00000000-0000-0000-0000-000000157104',NULL,'00000000-0000-0000-0000-000000157001','cash','expired',50,'r157-expired',NULL,NULL,'2026-09-01 03:00+00','2026-09-01 02:00+00'),
 ('00000000-0000-0000-0000-000000157307','00000000-0000-0000-0000-000000157105','00000000-0000-0000-0000-000000157205','00000000-0000-0000-0000-000000157001','gcash_counter','successful',300,'r157-success-counter','2026-09-01 06:00+00',NULL,NULL,'2026-08-01 00:00+00'),
 ('00000000-0000-0000-0000-000000157308','00000000-0000-0000-0000-000000157106','00000000-0000-0000-0000-000000157206','00000000-0000-0000-0000-000000157002','cash','successful',999,'r157-hidden-payment','2026-09-01 07:00+00',NULL,NULL,'2026-08-01 00:00+00')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.queue_entries(id,order_id,branch_id,queue_lane,position,enqueued_at,removed_at) VALUES
 ('00000000-0000-0000-0000-000000157401','00000000-0000-0000-0000-000000157201','00000000-0000-0000-0000-000000157001','standard',1,'2026-08-31 16:00+00',NULL),
 ('00000000-0000-0000-0000-000000157402','00000000-0000-0000-0000-000000157202','00000000-0000-0000-0000-000000157001','standard',2,'2026-08-31 16:00+00','2026-09-01 01:00+00'),
 ('00000000-0000-0000-0000-000000157403','00000000-0000-0000-0000-000000157205','00000000-0000-0000-0000-000000157001','tarpaulin',1,'2026-09-01 03:00+00','2026-09-01 06:00+00'),
 ('00000000-0000-0000-0000-000000157404','00000000-0000-0000-0000-000000157206','00000000-0000-0000-0000-000000157002','standard',1,'2026-09-01 04:00+00',NULL)
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.submission_tarpaulin_details(submission_id,tarpaulin_size_id,tarpaulin_material_id,requested_width_ft,requested_height_ft,size_label_snapshot,material_name_snapshot,material_weight_oz_snapshot)
SELECT '00000000-0000-0000-0000-000000157105',size_record.id,material_record.id,2,3,'2 × 3 ft',material_record.display_name,material_record.weight_oz
FROM (SELECT id FROM public.tarpaulin_sizes WHERE is_active ORDER BY sort_order LIMIT 1) size_record
CROSS JOIN (SELECT id,display_name,weight_oz FROM public.tarpaulin_materials WHERE is_active ORDER BY weight_oz LIMIT 1) material_record
ON CONFLICT(submission_id) DO NOTHING;

INSERT INTO public.release_records(id,order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,occurred_at) OVERRIDING SYSTEM VALUE VALUES
 (157001,'00000000-0000-0000-0000-000000157201','00000000-0000-0000-0000-000000157001','order_released','pin_entry','00000000-0000-0000-0000-000000157011','R157-BW-A','Walk-In Customer','walk_in','safe-fingerprint-157-a','2026-09-01 08:00+00'),
 (157002,'00000000-0000-0000-0000-000000157201','00000000-0000-0000-0000-000000157001','token_regenerated',NULL,'00000000-0000-0000-0000-000000157011','R157-BW-A','Walk-In Customer','walk_in','safe-fingerprint-157-b','2026-09-01 09:00+00'),
 (157003,'00000000-0000-0000-0000-000000157206','00000000-0000-0000-0000-000000157002','order_released','pin_entry','00000000-0000-0000-0000-000000157012','R157-BW-B','Hidden Customer','walk_in','safe-fingerprint-157-c','2026-09-01 10:00+00');

INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES
 ('00000000-0000-0000-0000-000000157501','report_paper_157','Report Paper 157','paper','sheet','ream',500,5,true,false)
ON CONFLICT(id) DO NOTHING;
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold) VALUES
 ('00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157501',5,5),
 ('00000000-0000-0000-0000-000000157002','00000000-0000-0000-0000-000000157501',999,1)
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE SET quantity_on_hand=excluded.quantity_on_hand,minimum_threshold=excluded.minimum_threshold;
INSERT INTO public.inventory_transactions(id,branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,created_at) OVERRIDING SYSTEM VALUE VALUES
 (157001,'00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157501',NULL,NULL,'manual_restock',10,0,10,'00000000-0000-0000-0000-000000157011','r157-restock','2026-08-31 16:00+00'),
 (157002,'00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157501',NULL,NULL,'manual_adjustment',-2,10,8,'00000000-0000-0000-0000-000000157011','r157-adjust','2026-09-01 01:00+00'),
 (157003,'00000000-0000-0000-0000-000000157001','00000000-0000-0000-0000-000000157501','00000000-0000-0000-0000-000000157201',157001,'automatic_deduction',-3,8,5,NULL,'r157-auto','2026-09-01 02:00+00'),
 (157004,'00000000-0000-0000-0000-000000157002','00000000-0000-0000-0000-000000157501',NULL,NULL,'manual_restock',999,0,999,'00000000-0000-0000-0000-000000157012','r157-hidden-stock','2026-09-01 03:00+00');

SELECT throws_ok($$SELECT public.get_branch_admin_reports('2026-09-02','2026-09-01')$$,'22023','SwiftPress reporting start date must not follow end date','reader rejects reversed date ranges');
SELECT throws_ok($$SELECT public.get_branch_admin_reports(NULL,'2026-09-01')$$,'22023','SwiftPress reporting dates are required','reader rejects missing dates');

RESET ROLE;
SELECT pg_catalog.set_config('request.jwt.claims','',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01')$$,'42501',NULL,'authless authenticated request is denied');
RESET ROLE;
SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000157013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01')$$,'42501',NULL,'customer is denied');
RESET ROLE;
SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000157015","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01')$$,'42501',NULL,'Super Admin is denied on the Branch-Admin-only reader');
RESET ROLE;
SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000157016","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01')$$,'42501',NULL,'inactive Branch Admin is denied');
RESET ROLE;

CREATE TEMP TABLE ba7_before AS SELECT
 (SELECT count(*) FROM public.orders) orders_count,(SELECT count(*) FROM public.payments) payments_count,
 (SELECT count(*) FROM public.queue_entries) queue_count,(SELECT count(*) FROM public.release_records) releases_count,
 (SELECT count(*) FROM public.inventory_transactions) inventory_count;

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000157011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE ba7_result AS SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01') AS report;
SELECT lives_ok($$SELECT public.get_branch_admin_reports('2026-09-01','2026-09-01')$$,'active assigned Branch Admin can generate the report');
SELECT is((SELECT report->'report'->>'branch_name' FROM ba7_result),'Reports Branch A','reader derives the assigned branch internally');
SELECT ok((SELECT report::text NOT LIKE '%Reports Branch B%' AND report::text NOT LIKE '%Hidden Customer%' AND report::text NOT LIKE '%999.00%' FROM ba7_result),'other-branch names and values never enter the projection');
SELECT is((SELECT (report->'kpis'->>'orders_received')::integer FROM ba7_result),3,'Orders Received uses created_at with Manila start inclusive and next-day end exclusive');
SELECT is((SELECT (report->'kpis'->>'confirmed_orders')::integer FROM ba7_result),4,'Orders Confirmed uses confirmed_at independently of creation date');
SELECT is((SELECT (report->'kpis'->>'completed_orders')::integer FROM ba7_result),2,'Orders Completed uses completed_at independently and excludes the next-day boundary');
SELECT is((SELECT (report->'kpis'->>'registered_orders')::integer FROM ba7_result),2,'selected-period Registered orders use the received cohort');
SELECT is((SELECT (report->'kpis'->>'walk_in_orders')::integer FROM ba7_result),1,'selected-period Walk-In orders use canonical orders');
SELECT is((SELECT (report->'kpis'->>'unique_registered_customers')::integer FROM ba7_result),2,'registered customer activity counts distinct non-null customer IDs');
SELECT is((SELECT (report->'kpis'->>'walk_in_customer_visits')::integer FROM ba7_result),1,'Walk-In activity counts order/session visits rather than claimed unique people');
SELECT is((SELECT (report->'kpis'->>'total_customers_served')::integer FROM ba7_result),3,'total customers served combines unique Registered customers and Walk-In visits');
SELECT is((SELECT (report->'kpis'->>'released_orders')::integer FROM ba7_result),1,'only order_released audit events count as releases');
SELECT is((SELECT (report->'kpis'->>'successful_payment_count')::integer FROM ba7_result),3,'only successful payments with paid_at in the period count');
SELECT is((SELECT (report->'kpis'->>'collected_revenue')::numeric FROM ba7_result),600::numeric,'revenue uses paid_at, excludes pending failed expired and boundary payments, and is not join-multiplied');
SELECT is((SELECT (report->'kpis'->>'average_order_value')::numeric FROM ba7_result),200::numeric,'average order value uses successful-payment cardinality');
SELECT is((SELECT pg_catalog.array_agg(status_key ORDER BY status_key) FROM ba7_result CROSS JOIN LATERAL jsonb_object_keys(report->'order_operations'->'current_status_counts') status_key),ARRAY['completed','confirmed','pending','processing','ready_for_claiming']::text[],'status projection contains exactly the five canonical report statuses and does not invent cancelled');
SELECT is((SELECT (report->'revenue_payments'->'by_payment_method'->>'cash')::numeric FROM ba7_result),100::numeric,'cash revenue is correct');
SELECT is((SELECT (report->'revenue_payments'->'by_payment_method'->>'gcash_counter')::numeric FROM ba7_result),300::numeric,'counter GCash revenue is correct');
SELECT is((SELECT (report->'revenue_payments'->'by_payment_method'->>'gcash_online')::numeric FROM ba7_result),200::numeric,'online GCash revenue is correct');
SELECT is((SELECT (report->'revenue_payments'->'by_order_type'->>'registered')::numeric FROM ba7_result),500::numeric,'Registered-order revenue is correctly classified');
SELECT is((SELECT (report->'revenue_payments'->'by_order_type'->>'walk_in')::numeric FROM ba7_result),100::numeric,'Walk-In-order revenue is correctly classified');
SELECT is((SELECT jsonb_array_length(report->'daily_sales') FROM ba7_result),1,'single-day report returns one Manila calendar row');
SELECT is((SELECT (report->'daily_sales'->0->>'orders_received')::integer FROM ba7_result),3,'daily sales uses Manila day grouping');
SELECT is((SELECT jsonb_array_length(report->'service_performance') FROM ba7_result),5,'exactly five services remain represented, including zero-activity services');
SELECT ok((SELECT NOT EXISTS(SELECT 1 FROM jsonb_array_elements(report->'service_performance') item WHERE item->>'service_code' IN ('scanned','photo_studio')) FROM ba7_result),'no Scanned service or Photo Studio operational row is invented');
SELECT is((SELECT (item->>'orders_received')::integer FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'service_performance') item WHERE item->>'service_code'='book_binding'),0,'zero-activity Book Binding remains represented');
SELECT is((SELECT (item->>'output_quantity')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'service_performance') item WHERE item->>'service_code'='photo_print'),12::numeric,'Photo received output uses twelve immutable physical pieces rather than three package sets');
SELECT is((SELECT (item->>'collected_revenue')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'service_performance') item WHERE item->>'service_code'='tarpaulin_printing'),300::numeric,'service revenue remains assigned to Tarpaulin');
SELECT is((SELECT (report->'queue_performance'->>'queue_entries')::integer FROM ba7_result),2,'Standard Queue entry count excludes Tarpaulin and other branches');
SELECT is((SELECT (report->'queue_performance'->>'current_queue_count')::integer FROM ba7_result),1,'current Standard Queue count includes only active assigned-branch entries');
SELECT is((SELECT (report->'queue_performance'->>'average_queue_wait_seconds')::numeric FROM ba7_result),900::numeric,'average queue wait uses only valid processing-start and enqueue pairs');
SELECT is((SELECT (report->'tarpaulin_production'->>'orders_received')::integer FROM ba7_result),1,'Tarpaulin production is reported separately');
SELECT is((SELECT (report->'tarpaulin_production'->>'pieces_received')::integer FROM ba7_result),2,'Tarpaulin piece output uses immutable order quantity');
SELECT is((SELECT (report->'tarpaulin_production'->>'square_feet_received')::numeric FROM ba7_result),12::numeric,'Tarpaulin area output uses immutable dimensions times quantity');
SELECT is((SELECT (report->'kpis'->>'low_stock_items')::integer FROM ba7_result),1,'low stock includes equality with the threshold');
SELECT is((SELECT item->>'stock_status' FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'inventory_status') item WHERE item->>'item_code'='report_paper_157'),'low_stock','inventory status encodes equality as Low Stock');
SELECT is((SELECT (item->>'manual_restock')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),10::numeric,'inventory movement aggregates manual restock per item and unit');
SELECT is((SELECT (item->>'manual_adjustment')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),-2::numeric,'inventory movement preserves signed manual adjustment');
SELECT is((SELECT (item->>'automatic_consumption')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),3::numeric,'inventory movement derives automatic consumption from the ledger');
SELECT is((SELECT (item->>'net_movement')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),5::numeric,'net inventory movement includes restock, adjustment, and automatic consumption');
SELECT is((SELECT (item->>'transaction_count')::integer FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),3,'inventory transaction count includes the three selected-period Report Paper movements');
SELECT is((SELECT (item->>'consumption_in_reporting_unit')::numeric FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE item->>'item_code'='report_paper_157'),0.006::numeric,'reporting-unit conversion uses configured units_per_reporting_unit');
SELECT ok((SELECT report::text NOT LIKE '%access_token_hash%' AND report::text NOT LIKE '%REPORT-SECRET%'
  AND report::text NOT LIKE '%idempotency_key%' AND report::text NOT LIKE '%token_fingerprint%'
  AND report::text NOT LIKE '%performed_by%' AND report::text NOT LIKE '%@example.invalid%' FROM ba7_result),'projection excludes PII, Guest tokens, payment/inventory keys, claim fingerprints, and actor UUID fields');
RESET ROLE;

SELECT is((SELECT row(orders_count,payments_count,queue_count,releases_count,inventory_count)::text FROM ba7_before),
 (SELECT row((SELECT count(*) FROM public.orders),(SELECT count(*) FROM public.payments),(SELECT count(*) FROM public.queue_entries),(SELECT count(*) FROM public.release_records),(SELECT count(*) FROM public.inventory_transactions))::text),
 'report invocation does not mutate representative operational records');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected owner does not retain schema CREATE');


SELECT ok(NOT EXISTS(SELECT 1 FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE NOT item ? 'system_adjustment'),'Branch report includes signed System category');
SELECT ok(NOT EXISTS(SELECT 1 FROM ba7_result CROSS JOIN LATERAL jsonb_array_elements(report->'resource_utilization') item WHERE (item->>'net_movement')::numeric<>(item->>'manual_restock')::numeric+(item->>'manual_adjustment')::numeric+(item->>'system_adjustment')::numeric-(item->>'automatic_consumption')::numeric),'Branch report net arithmetic includes System');

SELECT * FROM finish();
ROLLBACK;
