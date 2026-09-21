BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(18);

SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'swiftpress_registered_order_owner','finalizer owner remains protected');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'finalizer remains SECURITY DEFINER');
SELECT ok((SELECT provolatile='v' FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'finalizer remains VOLATILE');
SELECT ok((SELECT 'search_path=pg_catalog'=ANY(COALESCE(proconfig,ARRAY[]::text[])) FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'finalizer search_path remains pg_catalog');
SELECT ok((SELECT 'statement_timeout=60s'=ANY(COALESCE(proconfig,ARRAY[]::text[])) FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'finalizer statement timeout remains 60 seconds');
SELECT ok(has_function_privilege('service_role','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'service role retains finalizer execution');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'PUBLIC has no finalizer execution');
SELECT ok(NOT has_function_privilege('anon','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'anon has no finalizer execution');
SELECT ok(NOT has_function_privilege('authenticated','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'authenticated has no finalizer execution');

CREATE TEMP TABLE snapshots_162(kind text PRIMARY KEY,snapshot jsonb);
INSERT INTO snapshots_162 VALUES
('v4',jsonb_build_object('version',4,'service_code','colored_print','algorithm_version','colored-printable-color-v4','branch_id','00000000-0000-0000-0000-000000162001','paper_size','a4','paper_stock',NULL,'paper_stock_display_name','Standard Bond','copies',1,'source_pages_per_copy',3,'printable_pages_per_copy',2,'blank_pages_skipped_per_copy',1,'monochrome_pages_per_copy',0,'scanned_pages_per_copy',1,'actual_color_pages_per_copy',1,'subtotal_amount',10.00,'finishing_amount',0.00,'total_amount',10.00,'locked_total_amount','10.00','locked_at',now(),'files',jsonb_build_array(jsonb_build_object('file_id','00000000-0000-0000-0000-000000162201','canonical_artifact_contract',1,'canonical_mime_type','application/pdf','canonical_sha256_hex',repeat('a',64),'canonical_object_identity_sha256',repeat('b',64),'canonical_page_count',3)),'page_analyses',jsonb_build_array(jsonb_build_object('analysis_payload',jsonb_build_object('algorithm_version','colored-printable-color-v4','page_classification','BLANK')),jsonb_build_object('analysis_payload',jsonb_build_object('algorithm_version','colored-printable-color-v4','page_classification','SCANNED')),jsonb_build_object('analysis_payload',jsonb_build_object('algorithm_version','colored-printable-color-v4','page_classification','ACTUAL_COLOR'))),'finishing_items','[]'::jsonb)),
('v5',jsonb_build_object('version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5','branch_id','00000000-0000-0000-0000-000000162001','paper_size','a4','paper_stock',NULL,'paper_stock_display_name','Standard Bond','copies',1,'source_pages_per_copy',2,'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',1,'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',1,'subtotal_amount',20.00,'finishing_amount',0.00,'total_amount',20.00,'locked_total_amount','20.00','locked_at',now(),'files',jsonb_build_array(jsonb_build_object('file_id','00000000-0000-0000-0000-000000162202','canonical_artifact_contract',1,'canonical_mime_type','application/pdf','canonical_sha256_hex',repeat('c',64),'canonical_object_identity_sha256',repeat('d',64),'canonical_page_count',2)),'page_analyses',jsonb_build_array(jsonb_build_object('analysis_payload',jsonb_build_object('algorithm_version','colored-printable-color-v5','page_classification','BLANK')),jsonb_build_object('analysis_payload',jsonb_build_object('algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR'))),'finishing_items','[]'::jsonb));
INSERT INTO snapshots_162
SELECT 'bad_v4',jsonb_set(jsonb_set(snapshot,'{files,0,file_id}',to_jsonb('00000000-0000-0000-0000-000000162203'::text)),'{files,0,canonical_sha256_hex}',to_jsonb(repeat('e',64)))||'{"source_pages_per_copy":4,"total_amount":30,"locked_total_amount":"30.00"}'::jsonb FROM snapshots_162 WHERE kind='v4';
INSERT INTO snapshots_162
SELECT 'unsupported',jsonb_set(jsonb_set(snapshot,'{files,0,file_id}',to_jsonb('00000000-0000-0000-0000-000000162204'::text)),'{files,0,canonical_sha256_hex}',to_jsonb(repeat('f',64)))||'{"version":6}'::jsonb FROM snapshots_162 WHERE kind='v5';

GRANT SELECT ON snapshots_162 TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE TEMP TABLE helper_results_162 AS SELECT s.kind,c.* FROM snapshots_162 s CROSS JOIN LATERAL public.swiftpress_colored_snapshot_production_counts(s.snapshot) c WHERE s.kind IN('v4','v5');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-0000-0000-000000162001','Colored Compatibility 162','QA',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-0000-0000-000000162011','authenticated','authenticated','colored-162@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-0000-0000-000000162011','Colored Customer 162','customer',NULL,true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,configuration_locked_at,branch_locked_at,calculation_snapshot) VALUES
('00000000-0000-0000-0000-000000162101','00000000-0000-0000-0000-000000162001','00000000-0000-0000-0000-000000162011','colored_print','registered','payment_pending',1,'a4',3,10,0,0,10,now(),now(),(SELECT snapshot FROM snapshots_162 WHERE kind='v4')),
('00000000-0000-0000-0000-000000162102','00000000-0000-0000-0000-000000162001','00000000-0000-0000-0000-000000162011','colored_print','registered','payment_pending',1,'a4',2,20,0,0,20,now(),now(),(SELECT snapshot FROM snapshots_162 WHERE kind='v5')),
('00000000-0000-0000-0000-000000162103','00000000-0000-0000-0000-000000162001','00000000-0000-0000-0000-000000162011','colored_print','registered','payment_pending',1,'a4',3,30,0,0,30,now(),now(),(SELECT snapshot FROM snapshots_162 WHERE kind='bad_v4')),
('00000000-0000-0000-0000-000000162104','00000000-0000-0000-0000-000000162001','00000000-0000-0000-0000-000000162011','colored_print','registered','payment_pending',1,'a4',2,20,0,0,20,now(),now(),(SELECT snapshot FROM snapshots_162 WHERE kind='unsupported'));
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,page_count,original_bucket,original_object_path,validation_status) VALUES
('00000000-0000-0000-0000-000000162201','00000000-0000-0000-0000-000000162101',1,'registered','V4.pdf','application/pdf','pdf',4096,repeat('a',64),repeat('a',64),3,'order-files','registered/162/101/1','valid'),
('00000000-0000-0000-0000-000000162202','00000000-0000-0000-0000-000000162102',1,'registered','V5.pdf','application/pdf','pdf',4096,repeat('c',64),repeat('c',64),2,'order-files','registered/162/102/1','valid'),
('00000000-0000-0000-0000-000000162203','00000000-0000-0000-0000-000000162103',1,'registered','BadV4.pdf','application/pdf','pdf',4096,repeat('e',64),repeat('e',64),3,'order-files','registered/162/103/1','valid'),
('00000000-0000-0000-0000-000000162204','00000000-0000-0000-0000-000000162104',1,'registered','Unsupported.pdf','application/pdf','pdf',4096,repeat('f',64),repeat('f',64),2,'order-files','registered/162/104/1','valid');
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key) VALUES
('00000000-0000-0000-0000-000000162301','00000000-0000-0000-0000-000000162101','00000000-0000-0000-0000-000000162001','gcash_online','pending',10,'paymongo','cs_colored162v4','162-v4'),
('00000000-0000-0000-0000-000000162302','00000000-0000-0000-0000-000000162102','00000000-0000-0000-0000-000000162001','gcash_online','pending',20,'paymongo','cs_colored162v5','162-v5'),
('00000000-0000-0000-0000-000000162303','00000000-0000-0000-0000-000000162103','00000000-0000-0000-0000-000000162001','gcash_online','pending',30,'paymongo','cs_colored162bad','162-bad'),
('00000000-0000-0000-0000-000000162304','00000000-0000-0000-0000-000000162104','00000000-0000-0000-0000-000000162001','gcash_online','pending',20,'paymongo','cs_colored162unsupported','162-unsupported');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000162301','cs_colored162v4','pay_colored162v4',1000,now(),'evt_colored162v4',false)$$,'complete locked V4 finalizes successfully');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000162101'),1::bigint,'V4 creates exactly one order');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT id FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000162101') AND queue_lane='standard'),1::bigint,'V4 creates exactly one Standard queue entry');
SET LOCAL ROLE service_role;
CREATE TEMP TABLE repeated_v4_162 AS SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000162301','cs_colored162v4','pay_colored162v4',1000,now(),'evt_colored162v4',false) result;
RESET ROLE;
SELECT ok((SELECT (result->>'already_finalized')::boolean FROM repeated_v4_162)
 AND (SELECT count(*)=1 FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000162101')
 AND (SELECT count(*)=1 FROM public.queue_entries WHERE order_id=(SELECT id FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000162101')),
 'repeated identical V4 finalization is idempotent');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000162302','cs_colored162v5','pay_colored162v5',2000,now(),'evt_colored162v5',false)$$,'complete locked V5 finalizes successfully');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000162303','cs_colored162bad','pay_colored162bad',3000,now(),'evt_colored162bad',false)$$,'55000','SwiftPress Colored production snapshot is invalid','malformed V4 fails closed');
SELECT throws_ok($$SELECT public.confirm_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000162304','cs_colored162unsupported','pay_colored162unsupported',2000,now(),'evt_colored162unsupported',false)$$,'55000','SwiftPress Colored production snapshot is invalid','unsupported Colored generation fails closed');
RESET ROLE;

SELECT results_eq($$SELECT source_pages,printable_pages,blank_pages,monochrome_pages,scanned_pages,actual_color_pages FROM helper_results_162 WHERE kind='v4'$$,$$SELECT 3,2,1,0,1,1$$,'helper preserves V4 scanned-page counts');
SELECT results_eq($$SELECT source_pages,printable_pages,blank_pages,monochrome_pages,scanned_pages,actual_color_pages FROM helper_results_162 WHERE kind='v5'$$,$$SELECT 2,1,1,0,0,1$$,'helper returns zero scanned pages for V5');

SELECT * FROM finish();
ROLLBACK;
