BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(72);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'Photo vertical creates no table 41');
SELECT is((SELECT maximum_files FROM public.services WHERE code='photo_print'),1::smallint,'Photo Print accepts one customer image');
SELECT is((SELECT queue_lane::text FROM public.services WHERE code='photo_print'),'standard','Photo Print uses Standard queue');
SELECT is((SELECT requires_afa FROM public.services WHERE code='photo_print'),false,'Photo Print remains validation-only');
SELECT is((SELECT allowed_extensions FROM public.services WHERE code='photo_print'),ARRAY['jpg','jpeg','png'],'Photo extensions are exact');
SELECT is((SELECT allowed_mime_types FROM public.services WHERE code='photo_print'),ARRAY['image/jpeg','image/png'],'Photo MIME types are exact');
SELECT is((SELECT count(*) FROM public.photo_print_options WHERE category='package' AND is_active AND is_orderable),4::bigint,'exactly four Packages are orderable');
SELECT is((SELECT count(*) FROM public.photo_print_options WHERE category='loose_print' AND is_active AND is_orderable),6::bigint,'exactly six Loose sizes are orderable');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.photo_print_options WHERE category='studio_display_only' AND is_orderable),'Photo Studio is never orderable');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.photo_print_options WHERE category='package' AND (default_material<>'matte' OR included_quantity IS NULL)),'all Packages use Matte and define set output');
SELECT results_eq(
  $$SELECT o.code,r.amount FROM public.photo_print_options o JOIN public.photo_print_rates r ON r.photo_option_id=o.id WHERE o.category='package' AND r.is_active ORDER BY o.code$$,
  $$VALUES ('package_1x1',30.00::numeric),('package_2x2',50.00::numeric),('package_combination',60.00::numeric),('package_passport',50.00::numeric)$$,
  'Package base rates are exact');
SELECT results_eq(
  $$SELECT o.code,r.material::text,r.amount FROM public.photo_print_options o JOIN public.photo_print_rates r ON r.photo_option_id=o.id WHERE o.category='loose_print' AND r.is_active ORDER BY o.sort_order,r.material$$,
  $$VALUES ('loose_cute','glossy',4.00::numeric),('loose_cute','matte',5.00::numeric),('loose_wallet','glossy',5.00::numeric),('loose_wallet','matte',7.00::numeric),('loose_3r','glossy',8.00::numeric),('loose_3r','matte',10.00::numeric),('loose_4r','glossy',10.00::numeric),('loose_4r','matte',12.00::numeric),('loose_5r','glossy',15.00::numeric),('loose_5r','matte',18.00::numeric),('loose_8r','glossy',50.00::numeric),('loose_8r','matte',70.00::numeric)$$,
  'Loose material matrix is exact');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.photo_print_options WHERE category='package' AND configuration->>'white_background_required'<>'true'),'white background is required and included');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.photo_print_options WHERE category='package' AND (configuration->'add_ons'->'with_name'->>'amount'<>'10.00' OR configuration->'add_ons'->'formal_attire'->>'amount'<>'20.00' OR configuration->'add_ons'->'toga'->>'amount'<>'70.00')),'Package add-on rates are protected configuration');
SELECT throws_ok($$UPDATE public.photo_print_options SET configuration='{}'::jsonb WHERE code='package_2x2'$$,'23514',NULL::text,'malformed protected Package JSON is rejected');
SELECT is((SELECT count(*) FROM public.inventory_usage_rules WHERE service_code='photo_print' AND is_active),16::bigint,'Photo has exact provisional inventory selector matrix');
SELECT results_eq($$SELECT o.code,r.quantity_per_unit FROM public.inventory_usage_rules r JOIN public.photo_print_options o ON o.id=r.photo_option_id WHERE o.category='package' ORDER BY o.code$$,$$VALUES ('package_1x1',0.0796::numeric),('package_2x2',0.2000::numeric),('package_combination',0.1682::numeric),('package_passport',0.1389::numeric)$$,'Package A4-equivalent coefficients are exact');
SELECT results_eq($$SELECT o.code,r.quantity_per_unit FROM public.inventory_usage_rules r JOIN public.photo_print_options o ON o.id=r.photo_option_id WHERE o.category='loose_print' AND r.photo_material='matte' ORDER BY o.sort_order$$,$$VALUES ('loose_cute',0.0834::numeric),('loose_wallet',0.1112::numeric),('loose_3r',0.2500::numeric),('loose_4r',0.5000::numeric),('loose_5r',0.5000::numeric),('loose_8r',1.0000::numeric)$$,'Loose A4-equivalent coefficients are exact');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_usage_rules WHERE service_code='photo_print' AND (NOT is_provisional OR formula_parameters->>'confirmed_shop_stock_usage'<>'false')),'Photo inventory rules are explicitly provisional');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
  'public.get_registered_customer_photo_print_configuration(uuid)'::regprocedure,
  'public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text)'::regprocedure,
  'public.get_registered_customer_photo_print_cost_preview(uuid)'::regprocedure,
  'public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,
  'public.proceed_registered_customer_photo_print_submission(uuid)'::regprocedure,
  'public.get_branch_photo_print_queue()'::regprocedure,
  'public.start_next_photo_print_order(uuid)'::regprocedure,
  'public.mark_photo_print_order_ready(uuid)'::regprocedure,
  'public.release_photo_print_order(uuid,text,public.verification_method)'::regprocedure,
  'public.can_access_photo_original(uuid,uuid)'::regprocedure,
  'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure
)),11::bigint,'all protected Photo functions exist');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_customer_configuration_owner' FROM pg_proc WHERE oid='public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text)'::regprocedure) AND (SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.release_photo_print_order(uuid,text,public.verification_method)'::regprocedure),'Photo functions use isolated owners');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,'public.release_photo_print_order(uuid,text,public.verification_method)'::regprocedure,'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure) AND a.grantee=0 AND a.privilege_type='EXECUTE'),'PUBLIC cannot execute protected Photo functions');
SELECT ok(has_function_privilege('authenticated','public.get_registered_customer_photo_print_configuration(uuid)','EXECUTE') AND has_function_privilege('authenticated','public.proceed_registered_customer_photo_print_submission(uuid)','EXECUTE'),'authenticated callers may enter protected customer Photo RPCs');
SELECT ok(has_function_privilege('service_role','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE') AND NOT has_function_privilege('authenticated','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)','EXECUTE'),'signed webhook finalization boundary remains service-role only');
SELECT throws_ok($$SELECT public.get_registered_customer_photo_print_configuration(NULL)$$,'42501',NULL,'unauthenticated Photo configuration fails closed');

INSERT INTO public.branches(id,name,address,is_active) VALUES
  ('00000000-0000-0000-0000-000000750001','Photo Branch 075','Photo Address 075',true),
  ('00000000-0000-0000-0000-000000750002','Other Photo Branch 075','Other Photo Address 075',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
  ('00000000-0000-0000-0000-000000750011','authenticated','authenticated','photo-075@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000750012','authenticated','authenticated','other-photo-075@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000750013','authenticated','authenticated','photo-admin-075@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000750014','authenticated','authenticated','wrong-photo-admin-075@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-0000-0000-000000750011','Photo Customer 075','customer',NULL,true),
  ('00000000-0000-0000-0000-000000750012','Other Customer 075','customer',NULL,true),
  ('00000000-0000-0000-0000-000000750013','Photo Admin 075','branch_admin','00000000-0000-0000-0000-000000750001',true),
  ('00000000-0000-0000-0000-000000750014','Wrong Photo Admin 075','branch_admin','00000000-0000-0000-0000-000000750002',true);
UPDATE public.branch_inventory SET quantity_on_hand=100
WHERE branch_id='00000000-0000-0000-0000-000000750001'
  AND inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN('a4_matte_photo_paper','a4_glossy_photo_paper'));
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at) VALUES
  ('00000000-0000-0000-0000-000000750101','00000000-0000-0000-0000-000000750001','00000000-0000-0000-0000-000000750011','photo_print','registered','draft',1,now()),
  ('00000000-0000-0000-0000-000000750102','00000000-0000-0000-0000-000000750001','00000000-0000-0000-0000-000000750011','photo_print','registered','draft',1,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,original_bucket,original_object_path,validation_status) VALUES
  ('00000000-0000-0000-0000-000000750201','00000000-0000-0000-0000-000000750101',1,'registered','Portrait One.jpg','image/jpeg','jpg',4096,repeat('a',64),'order-files','registered/00000000-0000-0000-0000-000000750011/00000000-0000-0000-0000-000000750101/1','valid'),
  ('00000000-0000-0000-0000-000000750202','00000000-0000-0000-0000-000000750102',1,'registered','Portrait Two.png','image/png','png',4096,repeat('b',64),'order-files','registered/00000000-0000-0000-0000-000000750011/00000000-0000-0000-0000-000000750102/1','valid');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750011","role":"authenticated"}',true);
SELECT is(pg_catalog.jsonb_array_length(public.get_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101')->'options'),10,'customer reads only ten orderable Photo options');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750012","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101')$$,'P0002',NULL,'another customer cannot read the Photo draft');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750011","role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','studio_display',NULL,1,'[]','')$$,'22023',NULL,'Photo Studio cannot be selected');
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','loose_print','loose_5r',NULL,1,'[]',NULL)$$,'22023',NULL,'Loose material is required');
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["with_name"]','   ')$$,'22023',NULL,'With Name requires a nonblank exact display value');
SELECT is(public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["with_name"]','Juan Dela Cruz')->>'name_to_display','Juan Dela Cruz','Name to Display preserves exact customer text');
SELECT lives_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["with_name","toga"]','Juan Dela Cruz')$$,'With Name and Toga remain a valid independent combination');
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["formal_attire","toga"]',NULL)$$,'22023','Formal Attire and Toga cannot be selected together','protected Photo configuration rejects mutually exclusive attire add-ons');
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["with_name","formal_attire","toga"]','Juan Dela Cruz')$$,'22023','Formal Attire and Toga cannot be selected together','With Name cannot make the mutually exclusive attire pair valid');
DO $do$ BEGIN PERFORM public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["formal_attire"]',NULL); END $do$;
SELECT is((public.calculate_registered_customer_photo_print_cost('00000000-0000-0000-0000-000000750101')->>'total_amount')::numeric,170.00::numeric,'2x2 x3 plus Formal Attire totals 170');
SELECT is((SELECT line_amount FROM public.submission_cost_items WHERE submission_id='00000000-0000-0000-0000-000000750101' AND metadata->>'add_on_code'='formal_attire'),20.00::numeric,'Package add-on is charged once per order');
SELECT is((SELECT (calculation_snapshot->'photo_configuration'->>'total_physical_pieces')::integer FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000750101'),12,'three 2x2 sets produce twelve pieces');
SELECT is((SELECT (calculation_snapshot->'photo_configuration'->>'etc_seconds')::integer FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000750101'),1200,'Package ETC uses preparation, one add-on, and physical pieces with no generic setup');
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id='00000000-0000-0000-0000-000000750101'),0::bigint,'Photo creates no fabricated AFA row');
DO $do$ BEGIN PERFORM public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_2x2',NULL,3,'["with_name","formal_attire"]','Juan Dela Cruz'); PERFORM public.calculate_registered_customer_photo_print_cost('00000000-0000-0000-0000-000000750101'); END $do$;
SELECT ok((SELECT total_amount=180.00 AND calculation_snapshot->'photo_configuration'->>'name_to_display'='Juan Dela Cruz' FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000750101'),'combined add-ons remain once-per-order and preserve exact Name to Display');
SELECT is((public.proceed_registered_customer_photo_print_submission('00000000-0000-0000-0000-000000750101')->>'is_locked')::boolean,true,'Proceed locks accepted Photo configuration');
SELECT throws_ok($$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750101','package','package_1x1',NULL,1,'[]',NULL)$$,'P0002',NULL,'locked Photo configuration cannot be mutated');
SELECT is((public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000750101')->>'amount')::numeric,180.00::numeric,'existing PayMongo path uses locked Photo total');
DO $do$ BEGIN PERFORM public.set_registered_customer_photo_print_configuration('00000000-0000-0000-0000-000000750102','loose_print','loose_5r','matte',3,'[]',NULL); END $do$;
DO $do$ BEGIN PERFORM public.calculate_registered_customer_photo_print_cost('00000000-0000-0000-0000-000000750102'); END $do$;
SELECT ok((SELECT total_amount=54.00 AND (calculation_snapshot->'photo_configuration'->>'etc_seconds')::integer=135 FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000750102'),'5R Matte x3 totals 54 and ETC is 135 seconds');

CREATE TEMP TABLE lifecycle_075(payment_id uuid,order_id uuid,claim_pin text);
GRANT SELECT,INSERT,UPDATE ON lifecycle_075 TO authenticated,service_role;
INSERT INTO lifecycle_075(payment_id)
SELECT id FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000750101' AND status='pending' ORDER BY created_at DESC LIMIT 1;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.attach_registered_customer_paymongo_checkout((SELECT payment_id FROM lifecycle_075),'cs_photo075','https://checkout.paymongo.com/cs_photo075')$$,'existing checkout attachment accepts locked Photo payment');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT payment_id FROM lifecycle_075),'cs_photo075','pay_photo075',18000,now(),'evt_photo075',false)$$,'trusted PayMongo webhook finalizes Photo payment');
RESET ROLE;
UPDATE lifecycle_075 SET order_id=(SELECT id FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000750101');
SELECT is((SELECT count(*) FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_075) AND service_code='photo_print' AND status='confirmed' AND queue_lane='standard'),1::bigint,'finalization creates one confirmed Standard Photo order');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM lifecycle_075) AND removed_at IS NULL),1::bigint,'finalization creates one active Standard queue entry');
SELECT ok((SELECT status='available' AND job_duration_seconds=1440 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM lifecycle_075)),'finalization creates the exact Photo ETC estimate');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.confirm_registered_customer_paymongo_payment((SELECT payment_id FROM lifecycle_075),'cs_photo075','pay_photo075',18000,now(),'evt_photo075',false)$$,'repeated Photo webhook delivery is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000750101'),1::bigint,'idempotent finalization creates no duplicate order');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM pg_catalog.jsonb_array_elements(public.get_branch_photo_print_queue()) AS row(value) WHERE row.value->>'id'=(SELECT order_id::text FROM lifecycle_075)),0::bigint,'wrong-branch Branch Admin cannot read the Photo order');
SELECT is(public.can_access_photo_original((SELECT order_id FROM lifecycle_075),'00000000-0000-0000-0000-000000750201'),false,'wrong-branch Branch Admin cannot download the original');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok((SELECT row.value->'photo_configuration'->>'option_name'='2×2 Photo Package' AND row.value->'photo_configuration'->>'name_to_display'='Juan Dela Cruz' FROM pg_catalog.jsonb_array_elements(public.get_branch_photo_print_queue()) AS row(value) WHERE row.value->>'id'=(SELECT order_id::text FROM lifecycle_075)),'assigned staff queue exposes locked human-readable Photo instructions and exact Name to Display');
SELECT is(public.can_access_photo_original((SELECT order_id FROM lifecycle_075),'00000000-0000-0000-0000-000000750201'),true,'assigned Branch Admin may download only the order original');
SELECT lives_ok($$SELECT public.start_next_photo_print_order((SELECT order_id FROM lifecycle_075))$$,'assigned Branch Admin starts the next Standard Photo order');
RESET ROLE;
SELECT is((SELECT status FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_075)),'processing'::public.order_status,'Photo order enters Processing');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.mark_photo_print_order_ready((SELECT order_id FROM lifecycle_075))$$,'assigned Branch Admin marks the Photo order Ready');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
UPDATE lifecycle_075 SET claim_pin=public.get_registered_customer_claim_token(order_id)->>'token';
RESET ROLE;
SELECT is((SELECT count(*) FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM lifecycle_075) AND status='active'),1::bigint,'Ready creates one active protected claim credential');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_photo_print_order((SELECT order_id FROM lifecycle_075),(SELECT claim_pin FROM lifecycle_075),'pin_entry')$$,'valid claim PIN releases the Photo order');
RESET ROLE;
SELECT is((SELECT status FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_075)),'completed'::public.order_status,'release completes the Photo order');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_075)),1::bigint,'Photo release creates one inventory transaction');
SELECT is((SELECT -quantity_delta FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_075)),0.6000::numeric,'three 2x2 sets consume the approved fractional A4 Matte equivalent');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory stock JOIN public.inventory_items item ON item.id=stock.inventory_item_id WHERE stock.branch_id='00000000-0000-0000-0000-000000750001' AND item.code='a4_matte_photo_paper'),99.4000::numeric,'Photo stock balance reconciles the automatic fractional deduction');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM lifecycle_075)),1::bigint,'Photo release preserves an audit record');
SELECT ok((SELECT status='invalidated' AND encrypted_token IS NULL FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM lifecycle_075)),'Photo claim credential is invalidated after release');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_photo_print_order((SELECT order_id FROM lifecycle_075),(SELECT claim_pin FROM lifecycle_075),'pin_entry')$$,'55000','SwiftPress Photo order is not ready for release','repeated release cannot duplicate Photo inventory consumption');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM lifecycle_075)),1::bigint,'repeated release leaves the Photo inventory ledger unchanged');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000750011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.can_access_photo_original((SELECT order_id FROM lifecycle_075),'00000000-0000-0000-0000-000000750201'),true,'owning customer retains authorized private access to the original after completion');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE order_id=(SELECT order_id FROM lifecycle_075) AND deleted_at IS NULL AND retention_delete_at IS NULL),1::bigint,'completion neither deletes nor schedules deletion of the private original Photo image');
SELECT ok((SELECT uses_provisional_configuration AND pricing_snapshot->'photo_configuration'->>'option_code'='package_2x2' AND pricing_snapshot->'photo_configuration'->>'name_to_display'='Juan Dela Cruz' AND pricing_snapshot->>'locked_total_amount'='180.00' AND (pricing_snapshot->'inventory_usage'->>'quantity_per_unit')::numeric=0.2000 FROM public.orders WHERE id=(SELECT order_id FROM lifecycle_075)),'final order preserves the immutable accepted Photo configuration, exact name, total, and provisional inventory coefficient');
SELECT is((SELECT count(*) FROM public.photo_print_rates r JOIN public.photo_print_options o ON o.id=r.photo_option_id WHERE o.category='package' AND r.is_active AND r.material IS NOT NULL),0::bigint,'active Package rates preserve the NULL material contract');

SELECT * FROM finish();
ROLLBACK;
