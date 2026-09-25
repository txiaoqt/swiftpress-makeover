BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT ok(pg_catalog.pg_get_functiondef('public.enforce_bw_printable_output()'::regprocedure) !~ 'swiftpress_bw_submission_production_counts|file_analyses|file_page_analyses', 'B&W guard has no post-cost raw AFA traversal');
SELECT ok(pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) !~ 'swiftpress_bw_submission_production_counts|file_analyses|file_page_analyses', 'PayMongo finalizer has no B&W raw AFA traversal');
SELECT ok(pg_catalog.pg_get_functiondef('public.swiftpress_order_duration_seconds(uuid)'::regprocedure) !~ 'swiftpress_bw_submission_production_counts|file_analyses|file_page_analyses', 'ETC duration has no B&W raw AFA traversal');
SELECT ok(pg_catalog.pg_get_functiondef('public.get_branch_bw_print_queue()'::regprocedure) !~ 'swiftpress_bw_submission_production_counts|file_analyses|file_page_analyses', 'staff queue has no B&W raw AFA traversal');
SELECT ok(pg_catalog.pg_get_functiondef('public.release_bw_print_order(uuid,text,public.verification_method)'::regprocedure) !~ 'swiftpress_bw_submission_production_counts|file_analyses|file_page_analyses', 'release and inventory have no B&W raw AFA traversal');
SELECT ok(pg_catalog.pg_get_functiondef('public.swiftpress_bw_snapshot_production_counts(jsonb)'::regprocedure) !~ 'order_files|file_analyses|file_page_analyses|submission_finishing_items', 'internal B&W helper reads only immutable JSON evidence');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_bw_snapshot_production_counts(jsonb)','EXECUTE') AND NOT has_function_privilege('anon','public.swiftpress_bw_snapshot_production_counts(jsonb)','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_bw_snapshot_production_counts(jsonb)','EXECUTE'), 'snapshot helper is internal only');
SELECT ok(pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) LIKE '%service_code = ''bw_print''%swiftpress_bw_snapshot_production_counts%' AND pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) LIKE '%service_code = ''colored_print''%' AND pg_catalog.pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure) LIKE '%book_binding%', 'shared finalizer adds B&W validation without changing Colored or Book Binding dispatch');
SELECT is((SELECT count(*) FROM pg_catalog.pg_trigger WHERE tgfoid='public.enforce_bw_printable_output()'::regprocedure AND NOT tgisinternal),3::bigint,'all three B&W output guards remain installed');

INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-0000-0000-000000740001','B&W Closure Branch 074','Closure Address 074',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
('00000000-0000-0000-0000-000000740011','authenticated','authenticated','bw-closure-074@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-0000-0000-000000740012','authenticated','authenticated','bw-admin-074@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES
('00000000-0000-0000-0000-000000740011','B&W Closure Customer','customer',NULL,true),
('00000000-0000-0000-0000-000000740012','B&W Closure Admin','branch_admin','00000000-0000-0000-0000-000000740001',true);
UPDATE public.branch_inventory SET quantity_on_hand=100
WHERE branch_id='00000000-0000-0000-0000-000000740001'
  AND inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN('a4_bond_paper','black_toner_yield','lamination_unit','staple_piece'));

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-0000-0000-000000740101','00000000-0000-0000-0000-000000740001','00000000-0000-0000-0000-000000740011','bw_print','registered','draft','a4',2,0,0,0,0,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000740201','00000000-0000-0000-0000-000000740101',1,'registered','mixed-074.pdf','application/pdf','pdf',2048,repeat('4',64),repeat('4',64),'order-files','test/074/mixed.pdf',2,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000740301','00000000-0000-0000-0000-000000740201','bw_print','completed','bw-printable-visual-v8',2,'{"algorithm_version":"bw-printable-visual-v8"}',now(),now());
INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,black_coverage_pct,colored_coverage_pct,analysis_payload)
SELECT '00000000-0000-0000-0000-000000740301',configured.page_number,tier.id,tier.tier_code,tier.display_name,false,configured.black_coverage,0,configured.payload
FROM(VALUES
 (1,'bw_minimum',10.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":10,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb),
 (2,'bw_blank',0.00::numeric,'{"algorithm_version":"bw-printable-visual-v8","is_blank":true,"commercial_coverage_pct":0,"visual_content_state":"NOT_DETECTED","visual_content_union_pct":0,"visual_surcharge_tier":null,"visual_only":false,"logo_coverage_pct":0,"logo_state":"NOT_DETECTED"}'::jsonb)
) configured(page_number,tier_code,black_coverage,payload)
JOIN public.coverage_tiers tier ON tier.service_code='bw_print' AND tier.tier_code=configured.tier_code;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000740011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_bw_print_configuration('00000000-0000-0000-0000-000000740101','a4',2,'lamination',NULL,'[{"file_id":"00000000-0000-0000-0000-000000740201","page_number":1,"quantity":2}]'::jsonb)$$,'customer saves B&W configuration with printable lamination target');
SELECT lives_ok($$SELECT public.calculate_registered_customer_bw_print_cost('00000000-0000-0000-0000-000000740101')$$,'authoritative B&W V8 cost succeeds');
SELECT lives_ok($$SELECT public.proceed_registered_customer_bw_print_submission('00000000-0000-0000-0000-000000740101')$$,'B&W Proceed locks the immutable snapshot');
RESET ROLE;
SELECT ok((SELECT status='payment_pending' AND configuration_locked_at IS NOT NULL AND calculation_snapshot->>'version'='4' AND calculation_snapshot->>'algorithm_version'='bw-printable-visual-v8' AND calculation_snapshot->>'printable_pages_per_copy'='1' AND calculation_snapshot->>'blank_pages_skipped_per_copy'='1' FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000740101'),'lock path preserves B&W V8 and derived production counts');
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000740101'),63.00::numeric,'frozen B&W pricing remains PHP 63.00 for two copies and two laminations');

CREATE TEMP TABLE lifecycle_074(payment_id uuid,checkout_id text,amount_cents bigint,order_id uuid,claim_pin text);
GRANT SELECT,INSERT,UPDATE ON lifecycle_074 TO authenticated,service_role;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$INSERT INTO lifecycle_074(payment_id,checkout_id) SELECT (result->>'payment_id')::uuid,'cs_bwclosure074' FROM(SELECT public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000740101') result) x$$,'payment creation succeeds from the locked B&W snapshot');
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout((SELECT payment_id FROM lifecycle_074),'cs_bwclosure074','https://checkout.paymongo.com/cs_bwclosure074')$$,'checkout reference attaches without changing provider semantics');
RESET ROLE;
UPDATE lifecycle_074 l SET amount_cents=round(p.amount*100)::bigint FROM public.payments p WHERE p.id=l.payment_id;
SELECT ok((SELECT status='pending' AND provider='paymongo' AND provider_reference='cs_bwclosure074' FROM public.payments WHERE id=(SELECT payment_id FROM lifecycle_074)),'payment insert guard accepts the locked B&W snapshot');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT payment_id FROM lifecycle_074),'cs_bwclosure074','pay_bwclosure074',(SELECT amount_cents FROM lifecycle_074),now(),'evt_bwclosure074',false)$$,'trusted PayMongo finalization succeeds');
RESET ROLE;
UPDATE lifecycle_074 SET order_id=(SELECT id FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000740101');
SELECT is((SELECT count(*) FROM public.payments WHERE id=(SELECT payment_id FROM lifecycle_074) AND status='successful'),1::bigint,'exactly one payment is successful');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000740101' AND status='confirmed'),1::bigint,'exactly one confirmed order is created');
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id='00000000-0000-0000-0000-000000740101' AND order_id=(SELECT order_id FROM lifecycle_074)),1::bigint,'canonical source file attaches to the order');
SELECT is((SELECT status FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000740101'),'converted'::public.submission_status,'submission becomes converted');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM lifecycle_074) AND removed_at IS NULL),1::bigint,'exactly one active Standard queue entry is created');
SELECT ok((SELECT pricing_snapshot->>'version'='4' AND pricing_snapshot->>'algorithm_version'='bw-printable-visual-v8' AND pricing_snapshot->>'locked_total_amount'='63.00' FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_074)),'order pricing snapshot retains locked B&W V8 evidence');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT payment_id FROM lifecycle_074),'cs_bwclosure074','pay_bwclosure074',(SELECT amount_cents FROM lifecycle_074),now(),'evt_bwclosure074',false)$$,'repeated provider delivery is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000740101'),1::bigint,'repeated finalization creates no duplicate order');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM lifecycle_074) AND removed_at IS NULL),1::bigint,'repeated finalization creates no duplicate queue entry');

SELECT ok((SELECT status='available' AND job_duration_seconds=426 AND unavailable_reason IS NULL FROM public.order_estimates WHERE order_id=(SELECT order_id FROM lifecycle_074)),'ETC remains available immediately after conversion and uses printable pages plus lamination');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000740012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok((SELECT row.value->>'total_pages'='2' AND row.value->>'printable_pages'='1' AND row.value->>'blank_pages'='1' AND row.value ? 'earliest_ready_at' FROM jsonb_array_elements(public.get_branch_bw_print_queue()) row(value) WHERE row.value->>'id'=(SELECT order_id::text FROM lifecycle_074)),'staff queue preserves response contract with source printable and blank counts');
SELECT lives_ok($$SELECT public.start_next_bw_print_order((SELECT order_id FROM lifecycle_074))$$,'Start Processing succeeds without raw B&W reconstruction');
RESET ROLE;
SELECT ok((SELECT status='processing' FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_074)) AND (SELECT status='available' AND job_duration_seconds=426 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM lifecycle_074)),'processing state and Standard estimate remain coherent');

SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.mark_bw_print_order_ready((SELECT order_id FROM lifecycle_074))$$,'Ready for Claiming remains functional');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000740011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
UPDATE lifecycle_074 SET claim_pin=public.get_registered_customer_claim_token(order_id)->>'token';
RESET ROLE;
SELECT ok((SELECT status='ready_for_claiming' FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_074)) AND (SELECT count(*)=1 FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM lifecycle_074) AND status='active'),'Ready creates exactly one active claim credential');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000740012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_bw_print_order((SELECT order_id FROM lifecycle_074),(SELECT claim_pin FROM lifecycle_074),'pin_entry')$$,'valid claim PIN releases the B&W order');
RESET ROLE;
SELECT is((SELECT status FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_074)),'completed'::public.order_status,'release completes the order');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM lifecycle_074)),1::bigint,'release audit record exists exactly once');
SELECT ok((SELECT status='invalidated' AND encrypted_token IS NULL FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM lifecycle_074)),'claim credential is invalidated and encrypted value removed');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory s JOIN public.inventory_items i ON i.id=s.inventory_item_id WHERE s.branch_id='00000000-0000-0000-0000-000000740001' AND i.code='a4_bond_paper'),98.0000::numeric,'paper consumes one printable page x two copies; blank consumes zero');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory s JOIN public.inventory_items i ON i.id=s.inventory_item_id WHERE s.branch_id='00000000-0000-0000-0000-000000740001' AND i.code='black_toner_yield'),96.0000::numeric,'toner consumes physical 10 percent divided by 5 x two copies');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory s JOIN public.inventory_items i ON i.id=s.inventory_item_id WHERE s.branch_id='00000000-0000-0000-0000-000000740001' AND i.code='lamination_unit'),98.0000::numeric,'lamination consumes only two selected printable pieces');
SELECT results_eq($$SELECT i.code,-t.quantity_delta FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM lifecycle_074) ORDER BY i.code$$,$$SELECT * FROM (VALUES('a4_bond_paper',2.0000::numeric),('black_toner_yield',4.0000::numeric),('lamination_unit',2.0000::numeric)) AS expected(code,quantity_delta)$$,'inventory ledger exactly reconciles paper toner and lamination deductions');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_bw_print_order((SELECT order_id FROM lifecycle_074),(SELECT claim_pin FROM lifecycle_074),'pin_entry')$$,'55000','SwiftPress B&W order is not ready for release','repeated release cannot duplicate deductions');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_074)),3::bigint,'repeated release leaves the inventory ledger unchanged');

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'exactly 40 public application tables remain');
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_class WHERE oid IN('public.order_submissions'::regclass,'public.order_files'::regclass,'public.file_analyses'::regclass,'public.file_page_analyses'::regclass,'public.payments'::regclass,'public.orders'::regclass,'public.branch_inventory'::regclass,'public.inventory_transactions'::regclass)),'RLS remains enabled on protected lifecycle tables');
SELECT ok(NOT has_table_privilege('authenticated','public.file_analyses','SELECT') AND NOT has_table_privilege('authenticated','public.file_page_analyses','SELECT') AND NOT has_table_privilege('anon','public.file_analyses','SELECT') AND NOT has_table_privilege('service_role','public.file_page_analyses','SELECT'),'API roles gain no direct raw-analysis SELECT');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls FROM pg_roles WHERE rolname='swiftpress_registered_order_owner'),'registered-order owner remains NOLOGIN NOINHERIT NOBYPASSRLS');
SELECT ok((SELECT count(*)=1 AND bool_and(admin_option) AND NOT bool_or(inherit_option) AND NOT bool_or(set_option) FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole),'postgres administrative membership is preserved exactly');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected owner retains no schema CREATE');
SELECT ok((SELECT COALESCE(proconfig,'{}'::text[]) @> ARRAY['search_path=pg_catalog','statement_timeout=60s'] FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'finalizer retains safe search path and bounded timeout');

SELECT * FROM finish();
ROLLBACK;
