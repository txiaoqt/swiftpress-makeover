BEGIN;
SELECT * FROM no_plan();

SELECT has_function('public','swiftpress_bw_submission_production_counts',ARRAY['uuid'],'trusted B&W production-count derivation exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.swiftpress_bw_submission_production_counts(uuid)'::regprocedure),'swiftpress_registered_order_owner','production-count helper uses the isolated Registered-order owner');
SELECT ok((SELECT prosecdef FROM pg_proc WHERE oid='public.swiftpress_bw_submission_production_counts(uuid)'::regprocedure),'production-count helper is SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.swiftpress_bw_submission_production_counts(uuid)'::regprocedure),'search_path=pg_catalog','production-count helper has a safe search path');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_bw_submission_production_counts(uuid)','EXECUTE'),'browser cannot invoke internal production-count helper');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enforce_bw_printable_output_on_submission' AND NOT tgisinternal),'Proceed transition has a zero-output guard');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enforce_bw_printable_output_on_payment' AND NOT tgisinternal),'payment creation has a zero-output guard');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enforce_bw_printable_output_on_order' AND NOT tgisinternal),'order creation has a zero-output guard');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgname='enforce_bw_lamination_printable_target' AND NOT tgisinternal),'blank lamination targets are guarded');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='order_submissions' AND policyname='order_submissions_bw_registered_order_owner_operations_select'),'staff production derivation uses a narrow protected-owner policy');
SELECT ok(NOT has_table_privilege('authenticated','public.order_submissions','SELECT'),'correction adds no browser SELECT grant on order_submissions');
SELECT ok(NOT has_table_privilege('authenticated','public.orders','SELECT'),'correction adds no browser SELECT grant on orders');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'exactly 43 public application tables remain');

INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-0000-0000-000000550001','B&W Production Branch 055','Synthetic Address 055',true);

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
('00000000-0000-0000-0000-000000550011','authenticated','authenticated','bw-customer-055@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-0000-0000-000000550012','authenticated','authenticated','bw-admin-055@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-0000-0000-000000550011','B&W Customer 055','customer',NULL,true),
('00000000-0000-0000-0000-000000550012','B&W Admin 055','branch_admin','00000000-0000-0000-0000-000000550001',true);

UPDATE public.branch_inventory SET quantity_on_hand=100
WHERE branch_id='00000000-0000-0000-0000-000000550001'
  AND inventory_item_id IN (SELECT id FROM public.inventory_items WHERE code IN ('a4_bond_paper','black_toner_yield','lamination_unit','staple_piece'));

-- Five source pages: pages 2 and 4 are true blank pages, leaving three
-- printable pages. Two copies must therefore consume six sheets.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-0000-0000-000000550101','00000000-0000-0000-0000-000000550001','00000000-0000-0000-0000-000000550011','bw_print','registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000550201','00000000-0000-0000-0000-000000550101',1,'registered','mixed-blank-055.pdf','application/pdf','pdf',4096,repeat('5',64),repeat('5',64),'order-files','test/055/mixed.pdf',5,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000550301','00000000-0000-0000-0000-000000550201','bw_print','completed','bw-printable-visual-v8',5,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-0000-0000-000000550301',configured.page_number,tier_record.id,tier_record.tier_code,tier_record.display_name,false,configured.black_coverage,0,configured.payload
FROM (VALUES
  (1,'bw_minimum',5.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'bw_blank',0.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (3,'bw_quarter',10.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":40,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (4,'bw_blank',0.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (5,'bw_half',15.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":60,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) AS configured(page_number,tier_code,black_coverage,payload)
JOIN public.coverage_tiers AS tier_record ON tier_record.service_code='bw_print' AND tier_record.tier_code=configured.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-0000-0000-000000550101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-0000-0000-000000550201","page_number":2,"quantity":2}]'::jsonb)$$,
  '22023','SwiftPress B&W Lamination targets must be printable pages','blank page cannot be selected for Lamination');
SELECT lives_ok(
  $$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-0000-0000-000000550101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-0000-0000-000000550201","page_number":1,"quantity":2}]'::jsonb)$$,
  'printable page remains eligible for Lamination');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000550101')$$,'mixed source document costs successfully');
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000550101')$$,'mixed source document can Proceed');
RESET ROLE;

SELECT is((SELECT total_pages FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101'),5,'submission total_pages remains source truth');
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101')->>'printable_pages_per_copy')::integer,3,'accepted snapshot records three printable pages');
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101')->>'blank_pages_skipped_per_copy')::integer,2,'accepted snapshot records two skipped blank pages');
SELECT is(((SELECT calculation_snapshot FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101')->>'version')::integer,4,'production metadata retains the current pricing snapshot version 4');

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at)
SELECT '00000000-0000-0000-0000-000000550401','ORD-055-MIXED',id,branch_id,customer_id,service_code,order_type,'confirmed','standard',quantity,paper_size,total_pages,total_amount,'B&W Customer 055','Black-and-White Printing',calculation_snapshot,now(),now()
FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101';
UPDATE public.order_files SET order_id='00000000-0000-0000-0000-000000550401' WHERE submission_id='00000000-0000-0000-0000-000000550101';
INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,provider,idempotency_key,paid_at)
SELECT '00000000-0000-0000-0000-000000550501',id,'00000000-0000-0000-0000-000000550401',branch_id,'gcash_online','successful',total_amount,'paymongo','payment-055-mixed',now()
FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550101';
INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position)
VALUES('00000000-0000-0000-0000-000000550401','00000000-0000-0000-0000-000000550001','standard',1);

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT (row.value->>'printable_pages')::integer FROM pg_catalog.jsonb_array_elements(public.get_branch_bw_print_queue()) AS row(value) WHERE row.value->>'id'='00000000-0000-0000-0000-000000550401'),3,'staff queue exposes three printable pages');
SELECT is((SELECT (row.value->>'blank_pages')::integer FROM pg_catalog.jsonb_array_elements(public.get_branch_bw_print_queue()) AS row(value) WHERE row.value->>'id'='00000000-0000-0000-0000-000000550401'),2,'staff queue exposes two skipped blank pages');
SELECT lives_ok($$SELECT public.start_next_bw_print_order('00000000-0000-0000-0000-000000550401')$$,'mixed B&W order starts through the protected FCFS path');
RESET ROLE;
SELECT is((SELECT job_duration_seconds FROM public.order_estimates WHERE order_id='00000000-0000-0000-0000-000000550401'),438,'ETC uses 3 printable pages x 2 copies plus setup and two Lamination pieces');
UPDATE public.orders SET status='ready_for_claiming',ready_at=pg_catalog.clock_timestamp() WHERE id='00000000-0000-0000-0000-000000550401';
INSERT INTO public.claim_tokens(id,order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
VALUES('00000000-0000-0000-0000-000000550601','00000000-0000-0000-0000-000000550401',1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'fixture','fixture-055','00000000-0000-0000-0000-000000550012');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_bw_print_order('00000000-0000-0000-0000-000000550401','123456','pin_entry')$$,'mixed B&W order releases transactionally');
RESET ROLE;

SELECT is((SELECT quantity_on_hand FROM public.branch_inventory AS stock JOIN public.inventory_items AS item ON item.id=stock.inventory_item_id WHERE stock.branch_id='00000000-0000-0000-0000-000000550001' AND item.code='a4_bond_paper'),94.0000::numeric,'paper consumes 3 printable pages x 2 copies = 6 sheets, not 10');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory AS stock JOIN public.inventory_items AS item ON item.id=stock.inventory_item_id WHERE stock.branch_id='00000000-0000-0000-0000-000000550001' AND item.code='black_toner_yield'),88.0000::numeric,'toner uses only nonblank black coverage: (5+10+15)/5 x 2 = 12');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory AS stock JOIN public.inventory_items AS item ON item.id=stock.inventory_item_id WHERE stock.branch_id='00000000-0000-0000-0000-000000550001' AND item.code='lamination_unit'),98.0000::numeric,'Lamination consumes only two selected printable pieces');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions AS tx JOIN public.inventory_items AS item ON item.id=tx.inventory_item_id WHERE tx.order_id='00000000-0000-0000-0000-000000550401' AND item.code='a4_bond_paper'),6.0000::numeric,'paper ledger reconciles to six-sheet deduction');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions AS tx JOIN public.inventory_items AS item ON item.id=tx.inventory_item_id WHERE tx.order_id='00000000-0000-0000-0000-000000550401' AND item.code='black_toner_yield'),12.0000::numeric,'toner ledger reconciles to authoritative deduction');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions AS tx JOIN public.inventory_items AS item ON item.id=tx.inventory_item_id WHERE tx.order_id='00000000-0000-0000-0000-000000550401' AND item.code='lamination_unit'),2.0000::numeric,'Lamination ledger reconciles to printable-piece deduction');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id='00000000-0000-0000-0000-000000550401'),3::bigint,'release writes one transaction per consumed inventory item');

SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_bw_print_order('00000000-0000-0000-0000-000000550401','123456','pin_entry')$$,'55000','SwiftPress B&W order is not ready for release','repeated release cannot deduct inventory twice');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id='00000000-0000-0000-0000-000000550401'),3::bigint,'repeated release leaves ledger unchanged');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id='00000000-0000-0000-0000-000000550401'),1::bigint,'release audit remains idempotent');

-- Set-level Staple remains per copy even when one source page is skipped.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-0000-0000-000000550102','00000000-0000-0000-0000-000000550001','00000000-0000-0000-0000-000000550011','bw_print','registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000550202','00000000-0000-0000-0000-000000550102',1,'registered','staple-055.pdf','application/pdf','pdf',2048,repeat('6',64),repeat('6',64),'order-files','test/055/staple.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000550302','00000000-0000-0000-0000-000000550202','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-0000-0000-000000550302',configured.page_number,tier.id,tier.tier_code,tier.display_name,false,configured.black_coverage,0,configured.payload
FROM (VALUES
  (1,'bw_blank',0.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
  (2,'bw_minimum',5.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) AS configured(page_number,tier_code,black_coverage,payload)
JOIN public.coverage_tiers AS tier ON tier.service_code='bw_print' AND tier.tier_code=configured.tier_code;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-0000-0000-000000550102','a4',2,'staple',NULL,'[]'::jsonb);
SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000550102');
SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000550102');
RESET ROLE;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at)
SELECT '00000000-0000-0000-0000-000000550402','ORD-055-STAPLE',id,branch_id,customer_id,service_code,order_type,'confirmed','standard',quantity,paper_size,total_pages,total_amount,'B&W Customer 055','Black-and-White Printing',calculation_snapshot,now(),now()
FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550102';
UPDATE public.order_files SET order_id='00000000-0000-0000-0000-000000550402' WHERE submission_id='00000000-0000-0000-0000-000000550102';
INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,provider,idempotency_key,paid_at)
SELECT '00000000-0000-0000-0000-000000550502',id,'00000000-0000-0000-0000-000000550402',branch_id,'gcash_online','successful',total_amount,'paymongo','payment-055-staple',now()
FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550102';
INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position)
VALUES('00000000-0000-0000-0000-000000550402','00000000-0000-0000-0000-000000550001','standard',1);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_bw_print_order('00000000-0000-0000-0000-000000550402')$$,'Stapled mixed order starts through protected FCFS');
RESET ROLE;
SELECT is((SELECT job_duration_seconds FROM public.order_estimates WHERE order_id='00000000-0000-0000-0000-000000550402'),96,'Staple ETC remains per printed set: setup 60 + one printable page x two copies x 3 + Staple 30');
UPDATE public.orders SET status='ready_for_claiming',ready_at=pg_catalog.clock_timestamp() WHERE id='00000000-0000-0000-0000-000000550402';
INSERT INTO public.claim_tokens(id,order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
VALUES('00000000-0000-0000-0000-000000550602','00000000-0000-0000-0000-000000550402',1,'active',extensions.crypt('654321',extensions.gen_salt('bf',4)),'fixture','fixture-055-staple','00000000-0000-0000-0000-000000550012');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_bw_print_order('00000000-0000-0000-0000-000000550402','654321','pin_entry')$$,'Stapled mixed order releases');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory AS stock JOIN public.inventory_items AS item ON item.id=stock.inventory_item_id WHERE stock.branch_id='00000000-0000-0000-0000-000000550001' AND item.code='staple_piece'),98.0000::numeric,'skipping a blank page preserves one Staple per printed copy');

-- An all-blank analysis remains complete but cannot cross any payable/output boundary.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-0000-0000-000000550103','00000000-0000-0000-0000-000000550001','00000000-0000-0000-0000-000000550011','bw_print','registered','draft','a4',1,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000550203','00000000-0000-0000-0000-000000550103',1,'registered','all-blank-055.pdf','application/pdf','pdf',1024,repeat('7',64),repeat('7',64),'order-files','test/055/all-blank.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000550303','00000000-0000-0000-0000-000000550203','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-0000-0000-000000550303',page_number,tier.id,tier.tier_code,tier.display_name,false,0,0,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb
FROM (VALUES(1),(2)) AS pages(page_number)
CROSS JOIN LATERAL(SELECT * FROM public.coverage_tiers WHERE service_code='bw_print' AND tier_code='bw_blank') AS tier;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000550011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-0000-0000-000000550103','a4',1,'folder',1,'[]'::jsonb)$$,'all-blank analysis may remain in the safe draft configuration lifecycle');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000550103')$$,'all-blank analysis remains truthfully costed before the output guard');
SELECT throws_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000550103')$$,'55000','SwiftPress B&W production snapshot is invalid or has no printable content','all-blank submission cannot Proceed');
RESET ROLE;
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000550103'),'draft','all-blank submission remains an editable draft');
SELECT throws_ok(
  $$INSERT INTO public.payments(submission_id,branch_id,method,status,amount,provider,idempotency_key) VALUES('00000000-0000-0000-0000-000000550103','00000000-0000-0000-0000-000000550001','gcash_online','pending',7,'paymongo','payment-055-all-blank')$$,
  '55000','SwiftPress B&W production snapshot is invalid or has no printable content','all-blank submission cannot create a payment');
SELECT throws_ok(
  $$INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,confirmed_at) VALUES('00000000-0000-0000-0000-000000550403','ORD-055-BLANK','00000000-0000-0000-0000-000000550103','00000000-0000-0000-0000-000000550001','00000000-0000-0000-0000-000000550011','bw_print','registered','confirmed','standard',1,'a4',2,7,'B&W Customer 055','Black-and-White Printing','{"version":4}',now())$$,
  '55000','SwiftPress B&W production snapshot is invalid or has no printable content','all-blank submission cannot create a confirmed zero-output order');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id='00000000-0000-0000-0000-000000550403'),0::bigint,'all-blank submission creates no inventory deduction');

SELECT * FROM finish();
ROLLBACK;
