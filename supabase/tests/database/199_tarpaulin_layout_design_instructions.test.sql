BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'existing tables plus two MR04 transfer tables');
SELECT is((SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND column_name='layout_design_instructions'),0::bigint,'instructions add no physical column');
SELECT ok(to_regprocedure('public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)') IS NOT NULL,'atomic configuration RPC exists');
SELECT is((SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('set_registered_customer_tarpaulin_configuration_with_instructio','set_registered_customer_tarpaulin_config_with_instructions')),1::bigint,'exactly one intended instructions RPC exists');
SELECT ok(to_regprocedure('public.set_registered_customer_tarpaulin_configuration_with_instructio(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)') IS NULL,'old truncated RPC no longer exists');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)'::regprocedure),'isolated owner, SECURITY DEFINER and safe search path');
SELECT ok(has_function_privilege('authenticated','public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)','EXECUTE') AND NOT has_function_privilege('anon','public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)','EXECUTE'),'only authenticated browser callers can execute');
SELECT is((SELECT count(*) FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) a WHERE p.oid='public.set_registered_customer_tarpaulin_config_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text)'::regprocedure AND (a.grantee=0 OR a.is_grantable)),0::bigint,'PUBLIC has no grant and EXECUTE is non-grantable');
SELECT ok(NOT has_column_privilege('authenticated','public.order_submissions','calculation_snapshot','UPDATE') AND NOT has_column_privilege('anon','public.order_submissions','calculation_snapshot','UPDATE'),'draft JSON has no browser write grant');
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000199001','Tarpaulin Branch 199','Branch 199',true),
('00000000-0000-4000-8000-000000199002','Other Branch 199','Other 199',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000199011','authenticated','authenticated','customer-199@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000199012','authenticated','authenticated','admin-199@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000199013','authenticated','authenticated','other-admin-199@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000199011','Customer 199','customer',NULL,true),
('00000000-0000-4000-8000-000000199012','Admin 199','branch_admin','00000000-0000-4000-8000-000000199001',true),
('00000000-0000-4000-8000-000000199013','Other Customer 199','customer',NULL,true);
UPDATE public.branch_inventory SET quantity_on_hand=10000 WHERE branch_id='00000000-0000-4000-8000-000000199001';
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at)
SELECT ('00000000-0000-4000-8000-00000019910'||n)::uuid,'00000000-0000-4000-8000-000000199001','00000000-0000-4000-8000-000000199011','tarpaulin_printing','registered','draft',1,now() FROM generate_series(1,2) n;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,validation_status,page_count)
SELECT ('00000000-0000-4000-8000-00000019920'||n)::uuid,('00000000-0000-4000-8000-00000019910'||n)::uuid,1,'registered','artwork-'||n||'.pdf','application/pdf','pdf',4096,repeat('a',64),repeat('a',64),'order-files','registered/tarpaulin-test-199/'||n,'valid',1
FROM generate_series(1,2) n;
INSERT INTO storage.objects(bucket_id,name) SELECT original_bucket,original_object_path FROM public.order_files WHERE id IN
('00000000-0000-4000-8000-000000199201','00000000-0000-4000-8000-000000199202','00000000-0000-4000-8000-000000199203');

CREATE TEMP TABLE tarpaulin_199(n integer PRIMARY KEY,submission_id uuid,payment_id uuid,order_id uuid,amount_centavos bigint);
GRANT SELECT,UPDATE ON tarpaulin_199 TO authenticated,service_role;
INSERT INTO tarpaulin_199(n,submission_id) SELECT n,('00000000-0000-4000-8000-00000019910'||n)::uuid FROM generate_series(1,2) n;
CREATE TEMP TABLE config_199(size_id uuid,material_id uuid);
INSERT INTO config_199 SELECT s.id,m.id FROM public.tarpaulin_sizes s CROSS JOIN public.tarpaulin_materials m WHERE s.short_side_ft=3 AND s.long_side_ft=6 AND m.is_default AND m.is_active;
GRANT SELECT ON config_199 TO authenticated;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,'Other brief')$$,'P0002',NULL,'non-owning customer cannot mutate draft');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,'Invalid actor')$$,'42501',NULL,'Branch Admin cannot save a customer draft');
RESET ROLE;
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM tarpaulin_199 WHERE n=1)),'{}'::jsonb,'rejected actors leave draft unchanged');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,'  ' || U&'\FF21' || ' green theme  ')->'draft'->>'layout_design_instructions'),'A green theme','NFKC and trim normalize the saved brief');
SELECT throws_ok($$SELECT public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,repeat('x',1001))$$,'22023',NULL,'over 1000 normalized characters fails');
SELECT is((public.get_registered_customer_tarpaulin_configuration((SELECT submission_id FROM tarpaulin_199 WHERE n=1))->'draft'->>'layout_design_instructions'),'A green theme','failed save leaves the previous brief intact');
SELECT is((public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,E' \t\n ')->'draft'->'layout_design_instructions'),'null'::jsonb,'whitespace-only brief becomes JSON null');
SELECT is((public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,false,'Inactive brief')->'draft'->'layout_design_instructions'),'null'::jsonb,'Layout OFF forces JSON null');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_config_with_instructions((SELECT submission_id FROM tarpaulin_199 WHERE n=1),(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true,'Use a green theme and make the title larger.')$$,'Layout ON saves the original brief');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true) FROM tarpaulin_199 WHERE n=1$$,'legacy setter preserves the saved brief');
SELECT lives_ok($$SELECT public.calculate_registered_customer_tarpaulin_cost(submission_id) FROM tarpaulin_199 WHERE n=1$$,'recalculation succeeds without changing pricing logic');
SELECT is((public.get_registered_customer_tarpaulin_configuration((SELECT submission_id FROM tarpaulin_199 WHERE n=1))->'draft'->>'layout_design_instructions'),'Use a green theme and make the title larger.','brief survives recalculation and reloading configuration');
SELECT lives_ok($$SELECT public.set_registered_customer_tarpaulin_configuration(submission_id,(SELECT size_id FROM config_199),(SELECT material_id FROM config_199),false,1,'four_corner_eyelets',false,true) FROM tarpaulin_199 WHERE n=2$$,'legacy order can have no supplied brief');
SELECT lives_ok($$SELECT public.calculate_registered_customer_tarpaulin_cost(submission_id) FROM tarpaulin_199 WHERE n=2$$,'legacy order still calculates');
RESET ROLE;
UPDATE public.order_submissions SET calculation_snapshot=jsonb_set(calculation_snapshot,'{draft_tarpaulin_configuration}',(calculation_snapshot->'draft_tarpaulin_configuration')-'layout_design_instructions') WHERE id=(SELECT submission_id FROM tarpaulin_199 WHERE n=2);
SELECT ok(NOT (SELECT calculation_snapshot->'draft_tarpaulin_configuration' ? 'layout_design_instructions' FROM public.order_submissions WHERE id=(SELECT submission_id FROM tarpaulin_199 WHERE n=2)),'historical fixture has an absent brief');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.proceed_registered_customer_tarpaulin_submission(submission_id) FROM tarpaulin_199 ORDER BY n$$,'canonical Tarpaulin Proceed locks source artifacts');
UPDATE tarpaulin_199 SET payment_id=(public.get_or_create_registered_customer_paymongo_payment(submission_id)->>'payment_id')::uuid;
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout(payment_id,'cs_tarp199'||n,'https://checkout.paymongo.com/cs_tarp199'||n) FROM tarpaulin_199 ORDER BY n$$,'existing checkout attachment succeeds');
RESET ROLE;
UPDATE tarpaulin_199 t SET amount_centavos=round(s.total_amount*100)::bigint FROM public.order_submissions s WHERE s.id=t.submission_id;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp199'||n,'pay_tarp199'||n,amount_centavos,now(),'evt_tarp199'||n,false) FROM tarpaulin_199 ORDER BY n$$,'trusted finalization creates three paid Tarpaulin orders');
RESET ROLE;
UPDATE tarpaulin_199 t SET order_id=o.id FROM public.orders o WHERE o.submission_id=t.submission_id;
SELECT is((SELECT calculation_snapshot->'draft_tarpaulin_configuration'->>'layout_design_instructions' FROM public.order_submissions WHERE id=(SELECT submission_id FROM tarpaulin_199 WHERE n=1)),'Use a green theme and make the title larger.','paid locked submission retains original brief');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=(SELECT submission_id FROM tarpaulin_199 WHERE n=1) AND item_type='tarpaulin_layout_design'),1::bigint,'exactly one Layout / Design cost item');
SELECT is((SELECT line_amount FROM public.submission_cost_items WHERE submission_id=(SELECT submission_id FROM tarpaulin_199 WHERE n=1) AND item_type='tarpaulin_layout_design'),300::numeric,'Layout / Design fee stays exactly PHP 300');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=1))->'configuration'->>'layout_design_instructions'),'Use a green theme and make the title larger.','assigned Branch Admin receives the initial brief before first revision');
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=2))->'configuration'->'layout_design_instructions'),'null'::jsonb,'older missing brief projects JSON null');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id::text||'/test-199-1.pdf' FROM tarpaulin_199 WHERE n=1;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_199 WHERE n=1),'00000000-0000-4000-8000-000000199012',0,'test-199-1.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_199 WHERE n=1)::text||'/test-199-1.pdf','application/pdf',4096,repeat('c',64))$$,'existing revision 1 upload remains available');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.request_tarpaulin_layout_revision_changes((SELECT order_id FROM tarpaulin_199 WHERE n=1),1,repeat('c',64),'Please move the logo to the left 1.')$$,'revision 1 Request Changes remains independent');
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=1))->>'change_request'),'Please move the logo to the left 1.','later feedback is separate');
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=1))->'configuration'->>'layout_design_instructions'),'Use a green theme and make the title larger.','Request Changes never overwrites the original brief');
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id::text||'/test-199-2.pdf' FROM tarpaulin_199 WHERE n=1;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_199 WHERE n=1),'00000000-0000-4000-8000-000000199012',1,'test-199-2.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_199 WHERE n=1)::text||'/test-199-2.pdf','application/pdf',4096,repeat('d',64))$$,'existing revision 2 upload remains available');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000199011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.request_tarpaulin_layout_revision_changes((SELECT order_id FROM tarpaulin_199 WHERE n=1),2,repeat('d',64),'Please move the logo to the left 2.')$$,'revision 2 Request Changes remains independent');
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=1))->>'change_request'),'Please move the logo to the left 2.','later feedback is separate');
SELECT is((public.get_tarpaulin_order_artwork((SELECT order_id FROM tarpaulin_199 WHERE n=1))->'configuration'->>'layout_design_instructions'),'Use a green theme and make the title larger.','Request Changes never overwrites the original brief');
RESET ROLE;
SELECT is((SELECT sum(line_amount) FROM public.submission_cost_items WHERE submission_id=(SELECT submission_id FROM tarpaulin_199 WHERE n=1) AND item_type='tarpaulin_layout_design'),300::numeric,'multiple revisions create no additional design fee');
SELECT * FROM finish();
ROLLBACK;
