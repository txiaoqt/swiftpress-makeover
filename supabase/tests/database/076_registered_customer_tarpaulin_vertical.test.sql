BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'No table 41');
SELECT is((SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='order_files' AND column_name LIKE 'tarpaulin_layout_revision_%'),14::bigint,'Revision metadata extends order_files with exactly 14 columns');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_constraint WHERE conrelid='public.order_files'::regclass AND conname='tarpaulin_revision_metadata_check' AND contype='c'),'Revision metadata consistency check exists');
SELECT ok(EXISTS(SELECT 1 FROM pg_catalog.pg_indexes WHERE schemaname='public' AND tablename='order_files' AND indexname='tarpaulin_revision_object_uidx'),'Revision object identity index exists');
SELECT is((SELECT count(*) FROM pg_catalog.pg_constraint c WHERE c.conrelid='public.order_files'::regclass AND c.confrelid='public.profiles'::regclass AND c.contype='f' AND EXISTS(SELECT 1 FROM unnest(c.conkey) k JOIN pg_catalog.pg_attribute a ON a.attrelid=c.conrelid AND a.attnum=k WHERE a.attname IN ('tarpaulin_layout_revision_uploaded_by','tarpaulin_layout_revision_approved_by'))),2::bigint,'Revision actors retain profile foreign keys');
SELECT ok((SELECT is_active AND allows_registered_orders AND NOT allows_walk_in_orders AND NOT requires_afa AND maximum_files=1 AND maximum_file_size_bytes=104857600 AND queue_lane='tarpaulin' AND estimate_mode='production_window' FROM public.services WHERE code='tarpaulin_printing'),'Registered-only non-AFA Tarpaulin service contract');
SELECT is((SELECT allowed_extensions FROM public.services WHERE code='tarpaulin_printing'),ARRAY['pdf','docx','png','jpg','jpeg'],'Exact source formats');
SELECT is((SELECT count(*) FROM public.tarpaulin_sizes WHERE is_active),21::bigint,'21 active sizes');
SELECT is((SELECT count(*) FROM public.tarpaulin_materials WHERE is_active),3::bigint,'3 active materials');
SELECT is((SELECT weight_oz FROM public.tarpaulin_materials WHERE is_active AND is_default),13::numeric,'13 oz default');
SELECT is((SELECT count(*) FROM public.tarpaulin_rates WHERE is_active AND is_provisional),63::bigint,'63 independent provisional rates');
SELECT is((SELECT count(*) FROM public.tarpaulin_addon_rates WHERE is_active AND is_provisional),4::bigint,'4 active provisional add-on rates');
SELECT ok((SELECT maximum_short_side_ft=10 AND maximum_long_side_ft=25 AND dimension_increment_ft=1 AND maximum_quantity=10 AND recommended_resolution_dpi=150 AND production_day_basis='calendar_days' FROM public.tarpaulin_settings WHERE id=1),'Approved configurable settings');
SELECT ok(NOT has_table_privilege('authenticated','public.order_files','UPDATE'),'No broad authenticated artifact update');
SELECT ok(NOT has_function_privilege('authenticated','public.record_tarpaulin_layout_revision(uuid,uuid,integer,text,text,text,bigint,text)','EXECUTE'),'Customer cannot submit trusted revision metadata');
SELECT ok(NOT has_function_privilege('anon','public.get_registered_customer_tarpaulin_configuration(uuid)','EXECUTE'),'Anonymous configuration denied');
SELECT throws_ok($$SELECT public.get_registered_customer_tarpaulin_configuration(NULL)$$,'42501',NULL,'Unauthenticated configuration rejected');
INSERT INTO public.branches(id,name,address,is_active) VALUES
  ('00000000-0000-0000-0000-000000760001','Tarpaulin Branch 076','Tarpaulin Address 076',true),
  ('00000000-0000-0000-0000-000000760002','Other Tarpaulin Branch 076','Other Tarpaulin Address 076',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
  ('00000000-0000-0000-0000-000000760011','authenticated','authenticated','tarpaulin-076@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000760012','authenticated','authenticated','other-tarpaulin-076@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000760013','authenticated','authenticated','tarpaulin-admin-076@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000760014','authenticated','authenticated','wrong-tarpaulin-admin-076@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-0000-0000-000000760011','Tarpaulin Customer 076','customer',NULL,true),
  ('00000000-0000-0000-0000-000000760012','Other Customer 076','customer',NULL,true),
  ('00000000-0000-0000-0000-000000760013','Tarpaulin Admin 076','branch_admin','00000000-0000-0000-0000-000000760001',true),
  ('00000000-0000-0000-0000-000000760014','Wrong Tarpaulin Admin 076','branch_admin','00000000-0000-0000-0000-000000760002',true);

UPDATE public.branch_inventory SET quantity_on_hand=10000 WHERE branch_id='00000000-0000-0000-0000-000000760001';
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at)
SELECT ('00000000-0000-0000-0000-00000076010'||n)::uuid,'00000000-0000-0000-0000-000000760001','00000000-0000-0000-0000-000000760011','tarpaulin_printing','registered','draft',1,now() FROM generate_series(1,4) n;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,validation_status,page_count,preview_bucket,preview_object_path,preview_generated_at)
SELECT ('00000000-0000-0000-0000-00000076020'||n)::uuid,('00000000-0000-0000-0000-00000076010'||n)::uuid,1,'registered','Artwork.'||ext,mime,ext,4096,repeat('a',64),CASE WHEN ext='docx' THEN repeat('b',64) ELSE repeat('a',64) END,
 'order-files','registered/tarpaulin-test-076/'||n,'valid',1,CASE WHEN ext='docx' THEN 'order-files' END,CASE WHEN ext='docx' THEN 'registered/tarpaulin-test-076/preview.pdf' END,CASE WHEN ext='docx' THEN now() END
FROM (VALUES(1,'pdf','application/pdf'),(2,'png','image/png'),(3,'jpg','image/jpeg'),(4,'docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document')) x(n,ext,mime);
INSERT INTO storage.objects(bucket_id,name) SELECT original_bucket,original_object_path FROM public.order_files WHERE id::text LIKE '%76020_';
INSERT INTO storage.objects(bucket_id,name) VALUES('order-files','registered/tarpaulin-test-076/preview.pdf');
CREATE TEMP TABLE lifecycle_076(n integer PRIMARY KEY,submission_id uuid,payment_id uuid,order_id uuid,claim_pin text);
GRANT SELECT,INSERT,UPDATE ON lifecycle_076 TO authenticated,service_role;
INSERT INTO lifecycle_076(n,submission_id) SELECT n,('00000000-0000-0000-0000-00000076010'||n)::uuid FROM generate_series(1,4) n;
CREATE TEMP TABLE config_076(size_id uuid,material_id uuid);
INSERT INTO config_076 SELECT s.id,m.id FROM public.tarpaulin_sizes s CROSS JOIN public.tarpaulin_materials m WHERE s.short_side_ft=3 AND s.long_side_ft=6 AND m.is_default AND m.is_active;
GRANT SELECT ON config_076 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_registered_customer_tarpaulin_configuration((SELECT submission_id FROM lifecycle_076 WHERE n=1))->'sizes'),21,'Authenticated customer loads catalog');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_076),(SELECT material_id FROM config_076),false,2,'perimeter_eyelets',true,true) FROM lifecycle_076 WHERE n=1$$,'Save portrait layout configuration');
SELECT is((public.calculate_registered_customer_tarpaulin_cost((SELECT submission_id FROM lifecycle_076 WHERE n=1))->>'total_amount')::numeric,1490::numeric,'3x6 13oz x2: 780 base + 50 eyelets + 360 hem + 300 layout');
SELECT is((public.get_registered_customer_tarpaulin_cost_preview((SELECT submission_id FROM lifecycle_076 WHERE n=1))->'configuration'->>'eyelet_installed_units')::numeric,18::numeric,'18 physical eyelets');
SELECT is((public.get_registered_customer_tarpaulin_cost_preview((SELECT submission_id FROM lifecycle_076 WHERE n=1))->'configuration'->>'eyelet_chargeable_units')::numeric,10::numeric,'10 chargeable extra eyelets');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_076),(SELECT material_id FROM config_076),true,2,'four_corner_eyelets',false,false) FROM lifecycle_076 WHERE n=2$$,'Save landscape print-ready configuration');
SELECT is((public.calculate_registered_customer_tarpaulin_cost((SELECT submission_id FROM lifecycle_076 WHERE n=2))->>'total_amount')::numeric,780::numeric,'Orientation preserves fixed rate; corners included');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_076),(SELECT material_id FROM config_076),false,1,'four_corner_eyelets',false,false) FROM lifecycle_076 WHERE n IN(3,4)$$,'JPEG and converted DOCX are accepted without AFA');
SELECT throws_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_076),(SELECT material_id FROM config_076),false,11,'four_corner_eyelets',false,false) FROM lifecycle_076 WHERE n=2$$,'22023',NULL,'Quantity over maximum denied');
SELECT lives_ok($$SELECT public.proceed_registered_customer_tarpaulin_submission(submission_id) FROM lifecycle_076 WHERE n IN(1,2)$$,'Proceed locks both non-AFA canonical identities');
SELECT throws_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_076),(SELECT material_id FROM config_076),false,1,'four_corner_eyelets',false,false) FROM lifecycle_076 WHERE n=1$$,'P0002',NULL,'Locked configuration rejected');
UPDATE lifecycle_076 SET payment_id=(public.get_or_create_registered_customer_paymongo_payment(submission_id)->>'payment_id')::uuid WHERE n IN(1,2);
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout(payment_id,'cs_tarp076'||n,'https://checkout.paymongo.com/cs_tarp076'||n) FROM lifecycle_076 WHERE n IN(1,2)$$,'Existing PayMongo checkout attachment works');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp076'||n,'pay_tarp076'||n,CASE n WHEN 1 THEN 149000 ELSE 78000 END,now(),'evt_tarp076'||n,false) FROM lifecycle_076 WHERE n IN(1,2) ORDER BY n$$,'Trusted payment creates Tarpaulin orders');
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp076'||n,'pay_tarp076'||n,CASE n WHEN 1 THEN 149000 ELSE 78000 END,now(),'evt_tarp076'||n,false) FROM lifecycle_076 WHERE n IN(1,2) ORDER BY n$$,'Repeated trusted payment confirmation is idempotent');
RESET ROLE;
UPDATE lifecycle_076 l SET order_id=o.id FROM public.orders o WHERE o.submission_id=l.submission_id;
SELECT is((SELECT count(*) FROM public.orders WHERE branch_id='00000000-0000-0000-0000-000000760001' AND queue_lane='tarpaulin'),2::bigint,'Two Tarpaulin orders finalized');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE branch_id='00000000-0000-0000-0000-000000760001' AND queue_lane='standard'),0::bigint,'No Standard lane contamination');
SELECT is((SELECT unavailable_reason FROM public.order_estimates WHERE order_id=(SELECT order_id FROM lifecycle_076 WHERE n=1)),'Awaiting customer approval of revised artwork','Layout estimate waits for customer approval');
SELECT ok((SELECT earliest_ready_at=o.confirmed_at+interval '1 day' AND latest_ready_at=earliest_ready_at FROM public.order_estimates e JOIN public.orders o ON o.id=e.order_id WHERE o.id=(SELECT order_id FROM lifecycle_076 WHERE n=2)),'Print-ready window is exactly one calendar day');
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.id::text LIKE '%76020_'),0::bigint,'No fake AFA rows');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_branch_tarpaulin_queue()),0,'Wrong-branch staff cannot read Tarpaulin queue entries');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_next_tarpaulin_order(order_id) FROM lifecycle_076 WHERE n=1$$,'55000',NULL,'Layout order is explicitly blocked before approval');
SELECT lives_ok($$SELECT public.start_next_tarpaulin_order(order_id) FROM lifecycle_076 WHERE n=2$$,'Waiting layout does not block next eligible print-ready order');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_076 WHERE n=2)),0::bigint,'Start preflights without deduction');
INSERT INTO storage.objects(bucket_id,name)
SELECT 'order-files','tarpaulin-revisions/'||order_id::text||'/revision-v1.pdf' FROM lifecycle_076 WHERE n=1
UNION ALL
SELECT 'order-files','tarpaulin-revisions/'||order_id::text||'/revision-v2.png' FROM lifecycle_076 WHERE n=1;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.record_tarpaulin_layout_revision(
 (SELECT order_id FROM lifecycle_076 WHERE n=1),'00000000-0000-0000-0000-000000760013',0,
 'revision-v1.pdf','tarpaulin-revisions/'||(SELECT order_id FROM lifecycle_076 WHERE n=1)::text||'/revision-v1.pdf',
 'application/pdf',4096,repeat('c',64))->>'version')::integer,1,'Trusted validator records revision version 1');
SELECT throws_ok($$SELECT public.record_tarpaulin_layout_revision(
 (SELECT order_id FROM lifecycle_076 WHERE n=1),'00000000-0000-0000-0000-000000760014',1,
 'wrong-branch.png','tarpaulin-revisions/'||(SELECT order_id FROM lifecycle_076 WHERE n=1)::text||'/revision-v2.png',
 'image/png',4096,repeat('d',64))$$,'42501',NULL,'Wrong-branch staff revision is rejected');
SELECT is((public.record_tarpaulin_layout_revision(
 (SELECT order_id FROM lifecycle_076 WHERE n=1),'00000000-0000-0000-0000-000000760013',1,
 'revision-v2.png','tarpaulin-revisions/'||(SELECT order_id FROM lifecycle_076 WHERE n=1)::text||'/revision-v2.png',
 'image/png',4096,repeat('d',64))->>'version')::integer,2,'Unapproved revision replacement advances the version');
SELECT throws_ok($$SELECT public.record_tarpaulin_layout_revision(
 (SELECT order_id FROM lifecycle_076 WHERE n=1),'00000000-0000-0000-0000-000000760013',1,
 'stale.pdf','tarpaulin-revisions/'||(SELECT order_id FROM lifecycle_076 WHERE n=1)::text||'/revision-v1.pdf',
 'application/pdf',4096,repeat('c',64))$$,'PT409',NULL,'Stale revision replacement is rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM lifecycle_076 WHERE n=1),2,repeat('d',64))$$,'42501',NULL,'Branch Admin cannot approve customer artwork');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM lifecycle_076 WHERE n=1),2,repeat('d',64))$$,'42501',NULL,'Another customer cannot approve the revision');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM lifecycle_076 WHERE n=1),1,repeat('c',64))$$,'PT409',NULL,'Customer cannot approve a superseded revision');
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM lifecycle_076 WHERE n=1),2,repeat('c',64))$$,'PT409',NULL,'Customer approval requires the exact latest hash');
SELECT lives_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM lifecycle_076 WHERE n=1),2,repeat('d',64))$$,'Owning customer approves the exact revision identity');
SELECT ok((SELECT (public.get_tarpaulin_order_artwork(order_id)->>'production_ready')::boolean FROM lifecycle_076 WHERE n=1),'Approved revision makes layout order production-ready');
RESET ROLE;
SELECT ok((SELECT e.status='available' AND e.unavailable_reason IS NULL
 AND e.earliest_ready_at=f.tarpaulin_layout_revision_approved_at+make_interval(secs=>(o.pricing_snapshot->'production_window'->>'minimum_seconds')::integer)
 AND e.latest_ready_at=f.tarpaulin_layout_revision_approved_at+make_interval(secs=>(o.pricing_snapshot->'production_window'->>'maximum_seconds')::integer)
 FROM lifecycle_076 l JOIN public.orders o ON o.id=l.order_id JOIN public.order_files f ON f.order_id=o.id
 JOIN public.order_estimates e ON e.order_id=o.id WHERE l.n=1),'Layout production window anchors to customer approval');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.record_tarpaulin_layout_revision(
 (SELECT order_id FROM lifecycle_076 WHERE n=1),'00000000-0000-0000-0000-000000760013',2,
 'post-approval.pdf','tarpaulin-revisions/'||(SELECT order_id FROM lifecycle_076 WHERE n=1)::text||'/revision-v1.pdf',
 'application/pdf',4096,repeat('e',64))$$,'PT409',NULL,'Approved production artwork is immutable');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.mark_tarpaulin_order_ready(order_id) FROM lifecycle_076 WHERE n=2$$,'Print-ready order becomes Ready');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
UPDATE lifecycle_076 SET claim_pin=public.get_registered_customer_claim_token(order_id)->>'token' WHERE n=2;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_tarpaulin_order(order_id,claim_pin,'pin_entry') FROM lifecycle_076 WHERE n=2$$,'Secure release completes print-ready Tarpaulin');
SELECT throws_ok($$SELECT public.release_tarpaulin_order(order_id,claim_pin,'pin_entry') FROM lifecycle_076 WHERE n=2$$,'55000',NULL,'Repeat release cannot deduct twice');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_076 WHERE n=2)),3::bigint,'Vinyl, eyelets, and ink ledger entries');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions x JOIN public.inventory_items i ON i.id=x.inventory_item_id WHERE x.order_id=(SELECT order_id FROM lifecycle_076 WHERE n=2) AND i.code='tarpaulin_vinyl_13oz'),36::numeric,'Vinyl consumes 36 square feet');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions x JOIN public.inventory_items i ON i.id=x.inventory_item_id WHERE x.order_id=(SELECT order_id FROM lifecycle_076 WHERE n=2) AND i.code='tarpaulin_eyelets'),8::numeric,'Included corners still consume 8 physical pieces');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions x JOIN public.inventory_items i ON i.id=x.inventory_item_id WHERE x.order_id=(SELECT order_id FROM lifecycle_076 WHERE n=2) AND i.code='tarpaulin_ink_allowance'),36::numeric,'Provisional ink uses 1 mL per square foot');
UPDATE public.branch_inventory b SET quantity_on_hand=0 FROM public.inventory_items i WHERE b.inventory_item_id=i.id AND b.branch_id='00000000-0000-0000-0000-000000760001' AND i.code='tarpaulin_vinyl_13oz';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.start_next_tarpaulin_order(order_id) FROM lifecycle_076 WHERE n=1$$,'23514',NULL,'Start rejects insufficient locked Tarpaulin inventory');
RESET ROLE;
UPDATE public.branch_inventory b SET quantity_on_hand=10000 FROM public.inventory_items i WHERE b.inventory_item_id=i.id AND b.branch_id='00000000-0000-0000-0000-000000760001' AND i.code='tarpaulin_vinyl_13oz';
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_tarpaulin_order(order_id) FROM lifecycle_076 WHERE n=1$$,'Approved layout order starts after the lane clears');
SELECT lives_ok($$SELECT public.mark_tarpaulin_order_ready(order_id) FROM lifecycle_076 WHERE n=1$$,'Approved layout order becomes Ready');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
UPDATE lifecycle_076 SET claim_pin=public.get_registered_customer_claim_token(order_id)->>'token' WHERE n=1;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000760013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_tarpaulin_order(order_id,claim_pin,'pin_entry') FROM lifecycle_076 WHERE n=1$$,'Approved layout order releases securely');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_076 WHERE n=1)),4::bigint,'Layout order deducts vinyl, eyelets, hemming, and ink exactly once');
SELECT * FROM finish();
ROLLBACK;
