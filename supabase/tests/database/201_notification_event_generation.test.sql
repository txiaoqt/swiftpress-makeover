BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Isolated paid Tarpaulin fixtures follow the current canonical submission/payment path.
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000201001','Tarpaulin Branch 201','Branch 201',true),
('00000000-0000-4000-8000-000000201002','Other Branch 201','Other 201',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000201011','authenticated','authenticated','customer-201@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000201012','authenticated','authenticated','admin-201@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000201013','authenticated','authenticated','other-admin-201@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000201011','Customer 201','customer',NULL,true),
('00000000-0000-4000-8000-000000201012','Admin 201','branch_admin','00000000-0000-4000-8000-000000201001',true),
('00000000-0000-4000-8000-000000201013','Other Customer 201','customer',NULL,true);
UPDATE public.branch_inventory SET quantity_on_hand=10000 WHERE branch_id='00000000-0000-4000-8000-000000201001';
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at)
SELECT ('00000000-0000-4000-8000-00000020110'||n)::uuid,'00000000-0000-4000-8000-000000201001','00000000-0000-4000-8000-000000201011','tarpaulin_printing','registered','draft',1,now() FROM generate_series(1,2) n;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,validation_status,page_count)
SELECT ('00000000-0000-4000-8000-00000020120'||n)::uuid,('00000000-0000-4000-8000-00000020110'||n)::uuid,1,'registered','artwork-'||n||'.pdf','application/pdf','pdf',4096,repeat('a',64),repeat('a',64),'order-files','registered/tarpaulin-test-201/'||n,'valid',1
FROM generate_series(1,2) n;
INSERT INTO storage.objects(bucket_id,name) SELECT original_bucket,original_object_path FROM public.order_files WHERE id IN
('00000000-0000-4000-8000-000000201201','00000000-0000-4000-8000-000000201202','00000000-0000-4000-8000-000000201203');

CREATE TEMP TABLE tarpaulin_201(n integer PRIMARY KEY,submission_id uuid,payment_id uuid,order_id uuid,amount_centavos bigint);
GRANT SELECT,UPDATE ON tarpaulin_201 TO authenticated,service_role;
INSERT INTO tarpaulin_201(n,submission_id) SELECT n,('00000000-0000-4000-8000-00000020110'||n)::uuid FROM generate_series(1,2) n;
CREATE TEMP TABLE config_201(size_id uuid,material_id uuid);
INSERT INTO config_201 SELECT s.id,m.id FROM public.tarpaulin_sizes s CROSS JOIN public.tarpaulin_materials m WHERE s.short_side_ft=3 AND s.long_side_ft=6 AND m.is_default AND m.is_active;
GRANT SELECT ON config_201 TO authenticated;


INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000201003','Notifications Third Branch 201','Test',true);
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET role='branch_admin',branch_id='00000000-0000-4000-8000-000000201002' WHERE id='00000000-0000-4000-8000-000000201013';
UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND is_active;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-4000-8000-000000201014','authenticated','authenticated','second-ba201@example.invalid','',now(),'{}','{}',now(),now()),('00000000-0000-4000-8000-000000201015','authenticated','authenticated','super201@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-4000-8000-000000201014','Second BA 201','branch_admin','00000000-0000-4000-8000-000000201003',true),('00000000-0000-4000-8000-000000201015','Super 201','super_admin',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,idempotency_key,reason,metadata) SELECT branch_id,inventory_item_id,'system_adjustment',0,quantity_on_hand,quantity_on_hand,'201-baseline-'||inventory_item_id,'Isolated notification test stock','{"source":"test201"}' FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000201001' AND quantity_on_hand>0;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.set_registered_customer_tarpaulin_config_with_instructions(submission_id,(SELECT size_id FROM config_201),(SELECT material_id FROM config_201),false,1,'four_corner_eyelets',false,true,'Notification artwork test') FROM tarpaulin_201;
SELECT public.calculate_registered_customer_tarpaulin_cost(submission_id) FROM tarpaulin_201;
SELECT public.proceed_registered_customer_tarpaulin_submission(submission_id) FROM tarpaulin_201;
UPDATE tarpaulin_201 SET payment_id=(public.get_or_create_registered_customer_paymongo_payment(submission_id)->>'payment_id')::uuid;
SELECT public.attach_registered_customer_paymongo_checkout(payment_id,'cs_tarp201'||n,'https://checkout.paymongo.com/cs_tarp201'||n) FROM tarpaulin_201;
RESET ROLE;
UPDATE tarpaulin_201 t SET amount_centavos=round(s.total_amount*100)::bigint FROM public.order_submissions s WHERE s.id=t.submission_id;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp201'||n,'pay_tarp201'||n,amount_centavos,now(),'evt_tarp201'||n,false) FROM tarpaulin_201;
SELECT public.confirm_registered_customer_paymongo_payment(payment_id,'cs_tarp201'||n,'pay_tarp201'||n,amount_centavos,now(),'evt_tarp201'||n,false) FROM tarpaulin_201;
RESET ROLE;
UPDATE tarpaulin_201 t SET order_id=o.id FROM public.orders o WHERE o.submission_id=t.submission_id;
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id IN(SELECT order_id FROM tarpaulin_201) AND type='confirmed'),2::bigint,'Confirmed exactly once per paid order including replay');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id IN(SELECT order_id FROM tarpaulin_201)),0::bigint,'paid order creates no staff new-order event');
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id||'/test-201-1.pdf' FROM tarpaulin_201 WHERE n=1;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_201 WHERE n=1),'00000000-0000-4000-8000-000000201012',0,'test-201-1.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_201 WHERE n=1)||'/test-201-1.pdf','application/pdf',4096,repeat('c',64));
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1)),0::bigint,'revision upload sends no event');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.request_tarpaulin_layout_revision_changes((SELECT order_id FROM tarpaulin_201 WHERE n=1),1,repeat('c',64),'Move the logo left.');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1) AND event_type='tarpaulin_changes_requested'),1::bigint,'request changes reaches affected-branch admin only');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201013' AND order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1)),0::bigint,'unrelated branch gets no Tarpaulin event');
SELECT ok((SELECT bool_and(data->>'change_request'='Move the logo left.' AND data->>'revision_version'='1' AND NOT (data ?| ARRAY['object_path','token','signed_url'])) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1)),'revision data contains authorized feedback and no private paths');
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id||'/test-201-2.pdf' FROM tarpaulin_201 WHERE n=1;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_201 WHERE n=1),'00000000-0000-4000-8000-000000201012',1,'test-201-2.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_201 WHERE n=1)||'/test-201-2.pdf','application/pdf',4096,repeat('d',64));
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1)),1::bigint,'revision replacement/reset creates no event');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_201 WHERE n=1),2,repeat('d',64));
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_201 WHERE n=1),2,repeat('d',64))$$,'PT409',NULL,'approval replay rejected without another event');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1) AND event_type='tarpaulin_approved'),1::bigint,'approval reaches affected-branch admin once');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.start_next_tarpaulin_order((SELECT order_id FROM tarpaulin_201 WHERE n=1));
SELECT public.mark_tarpaulin_order_ready((SELECT order_id FROM tarpaulin_201 WHERE n=1));
SELECT throws_ok($$SELECT public.mark_tarpaulin_order_ready((SELECT order_id FROM tarpaulin_201 WHERE n=1))$$,'42501',NULL,'Ready replay produces no duplicate');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1) AND type='processing'),1::bigint,'Processing exactly once');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1) AND type='ready_for_claiming'),1::bigint,'Ready exactly once preserving explicit producer');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201011","role":"authenticated"}',true);
CREATE TEMP TABLE token_201 AS SELECT public.get_registered_customer_claim_token((SELECT order_id FROM tarpaulin_201 WHERE n=1))->>'token' token;
GRANT SELECT ON token_201 TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.release_tarpaulin_order((SELECT order_id FROM tarpaulin_201 WHERE n=1),(SELECT token FROM token_201),'pin_entry');
SELECT throws_ok($$SELECT public.release_tarpaulin_order((SELECT order_id FROM tarpaulin_201 WHERE n=1),(SELECT token FROM token_201),'pin_entry')$$,'55000',NULL,'Completed replay produces no duplicate');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1) AND type='completed'),1::bigint,'Completed exactly once preserving explicit producer');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=1)),4::bigint,'one row for each lifecycle state');
INSERT INTO storage.objects(bucket_id,name) SELECT 'order-files','tarpaulin-revisions/'||order_id||'/test-201-1.pdf' FROM tarpaulin_201 WHERE n=2;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.record_tarpaulin_layout_revision((SELECT order_id FROM tarpaulin_201 WHERE n=2),'00000000-0000-4000-8000-000000201012',0,'test-201-1.pdf','tarpaulin-revisions/'||(SELECT order_id FROM tarpaulin_201 WHERE n=2)||'/test-201-1.pdf','application/pdf',4096,repeat('e',64));
RESET ROLE;
UPDATE public.profiles SET is_active=false WHERE branch_id='00000000-0000-4000-8000-000000201001' AND role='branch_admin';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.request_tarpaulin_layout_revision_changes((SELECT order_id FROM tarpaulin_201 WHERE n=2),1,repeat('e',64),'No active recipients')$$,'customer action succeeds without active Branch Admin');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE order_id=(SELECT order_id FROM tarpaulin_201 WHERE n=2)),0::bigint,'zero-recipient action emits no staff rows');
UPDATE public.profiles SET is_active=true WHERE id IN('00000000-0000-4000-8000-000000201012','00000000-0000-4000-8000-000000201014');
CREATE TEMP TABLE stock_201 AS SELECT inventory_item_id FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE b.branch_id='00000000-0000-4000-8000-000000201001' AND i.code='short_bond_paper';
UPDATE public.branch_inventory SET quantity_on_hand=100,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
CREATE TEMP TABLE counts_201 AS SELECT count(*) count FROM public.staff_notifications;
UPDATE public.branch_inventory SET quantity_on_hand=10,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),2::bigint,'in stock to low event fanout');
SELECT ok(EXISTS(SELECT 1 FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201015' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND event_type='inventory_low_stock' AND data->>'branch_name'='Tarpaulin Branch 201' AND data->>'branch_id'='00000000-0000-4000-8000-000000201001'),'in stock to low identifies branch for Super Admin');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=9,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),0::bigint,'low to low event fanout');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=0,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),2::bigint,'low to zero event fanout');
SELECT ok(EXISTS(SELECT 1 FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201015' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND event_type='inventory_out_of_stock' AND data->>'branch_name'='Tarpaulin Branch 201' AND data->>'branch_id'='00000000-0000-4000-8000-000000201001'),'low to zero identifies branch for Super Admin');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=0,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),0::bigint,'zero to zero event fanout');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=5,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),2::bigint,'zero to low event fanout');
SELECT ok(EXISTS(SELECT 1 FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201015' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND event_type='inventory_low_stock' AND data->>'branch_name'='Tarpaulin Branch 201' AND data->>'branch_id'='00000000-0000-4000-8000-000000201001'),'zero to low identifies branch for Super Admin');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=100,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),0::bigint,'low to in stock event fanout');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=0,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),2::bigint,'in stock to zero only event fanout');
SELECT ok(EXISTS(SELECT 1 FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201015' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND event_type='inventory_out_of_stock' AND data->>'branch_name'='Tarpaulin Branch 201' AND data->>'branch_id'='00000000-0000-4000-8000-000000201001'),'in stock to zero only identifies branch for Super Admin');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=100,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),0::bigint,'zero to in stock event fanout');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
UPDATE public.branch_inventory SET quantity_on_hand=100,minimum_threshold=100 WHERE branch_id='00000000-0000-4000-8000-000000201001' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201);
SELECT is((SELECT count(*) FROM public.staff_notifications)-(SELECT count FROM counts_201),2::bigint,'threshold crosses into low event fanout');
SELECT ok(EXISTS(SELECT 1 FROM public.staff_notifications WHERE recipient_profile_id='00000000-0000-4000-8000-000000201015' AND inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND event_type='inventory_low_stock' AND data->>'branch_name'='Tarpaulin Branch 201' AND data->>'branch_id'='00000000-0000-4000-8000-000000201001'),'threshold crosses into low identifies branch for Super Admin');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE inventory_item_id=(SELECT inventory_item_id FROM stock_201) AND recipient_profile_id='00000000-0000-4000-8000-000000201013'),0::bigint,'other branch receives no inventory event');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_type='global_configuration_changed'),0::bigint,'inventory thresholds produce no global configuration event');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications GROUP BY event_id,recipient_profile_id HAVING count(*)>1),'event-recipient deduplication');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000201015","role":"authenticated"}',true);
CREATE FUNCTION pg_temp.configuration_event(p_sql text,p_area text) RETURNS SETOF text LANGUAGE plpgsql AS $f$
DECLARE ids uuid[];e uuid;v_count bigint;expected bigint;payload jsonb;
BEGIN
 SELECT coalesce(array_agg(DISTINCT event_id),'{}'::uuid[]) INTO ids FROM public.staff_notifications;
 EXECUTE p_sql;
 SELECT count(*) INTO v_count FROM public.staff_notifications WHERE NOT(event_id=ANY(ids));
 SELECT count(*) INTO expected FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id WHERE p.is_active AND p.role='branch_admin' AND b.is_active;
 RETURN NEXT is(v_count,expected,p_area||' reaches every active assigned Branch Admin');
 RETURN NEXT is((SELECT count(DISTINCT event_id) FROM public.staff_notifications WHERE NOT(event_id=ANY(ids))),1::bigint,p_area||' one logical event');
 SELECT event_id,data INTO e,payload FROM public.staff_notifications WHERE NOT(event_id=ANY(ids)) LIMIT 1;
 RETURN NEXT is(payload->>'configuration_area',p_area,p_area||' structured area');
 RETURN NEXT ok(jsonb_array_length(payload->'changes')>0 AND payload->>'actor_role'='super_admin',p_area||' typed structured changes');
 RETURN NEXT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications n JOIN public.profiles p ON p.id=n.recipient_profile_id WHERE n.event_id=e AND (p.role<>'branch_admin' OR n.branch_id<>p.branch_id)),p_area||' recipient branch identity');
END;$f$;
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_service_active('bw_print',(SELECT is_active FROM public.services WHERE code='bw_print'),NOT(SELECT is_active FROM public.services WHERE code='bw_print'))$sql$,'service_availability');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_document_print_rate(id,amount+1,is_provisional) FROM public.document_print_rates WHERE is_active AND coverage_tier_id IN(SELECT id FROM public.coverage_tiers WHERE tier_code NOT IN('bw_blank','bw_logo','colored_blank')) LIMIT 1$sql$,'document_pricing');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_book_binding_rate(id,base_page_limit,base_amount+1,additional_block_pages,additional_block_amount+2,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_provisional) FROM public.book_binding_rates WHERE is_active LIMIT 1$sql$,'book_binding');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_photo_print_rate(id,amount+1,is_provisional) FROM public.photo_print_rates WHERE is_active LIMIT 1$sql$,'photo_pricing');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_finishing_active('folder_long',(SELECT is_active FROM public.finishing_options WHERE code='folder_long'),NOT(SELECT is_active FROM public.finishing_options WHERE code='folder_long'))$sql$,'finishing_availability');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_finishing_rate(id,amount+1,is_provisional) FROM public.finishing_rates WHERE is_active LIMIT 1$sql$,'finishing_rates');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.update_super_admin_tarpaulin_settings(minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,minimum_billable_area_sq_ft,dimension_increment_ft,maximum_quantity+1,recommended_resolution_dpi+1,updated_at) FROM public.tarpaulin_settings WHERE id=1$sql$,'tarpaulin_settings');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.create_super_admin_tarpaulin_size('notification_201',1,24,'Notification 1 x 24',999,true,(SELECT jsonb_agg(jsonb_build_object('material_id',id,'amount',100,'is_provisional',true)) FROM public.tarpaulin_materials WHERE is_active))$sql$,'tarpaulin_sizes');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_tarpaulin_size_active((SELECT id FROM public.tarpaulin_sizes WHERE code='notification_201'),true,false,NULL)$sql$,'tarpaulin_sizes');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_tarpaulin_default_material((SELECT id FROM public.tarpaulin_materials WHERE is_active AND is_default),(SELECT id FROM public.tarpaulin_materials WHERE is_active AND NOT is_default ORDER BY code LIMIT 1))$sql$,'tarpaulin_materials');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_tarpaulin_material_active((SELECT id FROM public.tarpaulin_materials WHERE is_active AND NOT is_default ORDER BY code LIMIT 1),true,false,NULL)$sql$,'tarpaulin_materials');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_tarpaulin_rate(id,amount+1,is_provisional,provisional_note) FROM public.tarpaulin_rates WHERE is_active LIMIT 1$sql$,'tarpaulin_rates');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_tarpaulin_addon_active('layout_design',(SELECT is_active FROM public.tarpaulin_addon_options WHERE code='layout_design'),NOT(SELECT is_active FROM public.tarpaulin_addon_options WHERE code='layout_design'))$sql$,'tarpaulin_addon_availability');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_tarpaulin_addon_rate(id,amount+1,minimum_extra_seconds+1,maximum_extra_seconds+2,is_provisional) FROM public.tarpaulin_addon_rates WHERE is_active AND addon_code<>'four_corner_eyelets' LIMIT 1$sql$,'tarpaulin_addon_rates');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.set_super_admin_photo_etc(id,(configuration->>'per_piece_seconds')::integer+1,NULL,configuration) FROM public.photo_print_options WHERE is_active AND is_orderable AND category='loose_print' LIMIT 1$sql$,'photo_etc');
SELECT * FROM pg_temp.configuration_event($sql$SELECT public.replace_super_admin_global_etc_baseline(id,minimum_duration_seconds+1,maximum_duration_seconds+2,is_provisional) FROM public.etc_baselines WHERE is_active AND branch_id IS NULL LIMIT 1$sql$,'global_etc');
SELECT ok((SELECT bool_and(jsonb_typeof(c->'old_value')='boolean' AND jsonb_typeof(c->'new_value')='boolean' AND c->>'unit' IS NULL) FROM public.staff_notifications n CROSS JOIN LATERAL jsonb_array_elements(n.data->'changes') c WHERE n.event_type='global_configuration_changed' AND n.data->>'configuration_area'='service_availability'),'availability changes preserve actual booleans');
SELECT ok((SELECT bool_and(jsonb_typeof(c->'old_value')='number' AND (c->>'new_value')::numeric=(c->>'old_value')::numeric+1 AND c->>'unit'='PHP') FROM public.staff_notifications n CROSS JOIN LATERAL jsonb_array_elements(n.data->'changes') c WHERE n.data->>'configuration_area'='photo_pricing'),'pricing stores exact old/new numeric values with PHP');
SELECT ok((SELECT bool_and(c->>'unit'='seconds') FROM public.staff_notifications n CROSS JOIN LATERAL jsonb_array_elements(n.data->'changes') c WHERE n.data->>'configuration_area'='photo_etc'),'ETC stores seconds');
SELECT ok((SELECT bool_and(jsonb_array_length(data->'changes')=2) FROM public.staff_notifications WHERE data->>'configuration_area'='book_binding'),'multi-field mutation is one event with every exact change');
UPDATE counts_201 SET count=(SELECT count(*) FROM public.staff_notifications);
SELECT public.set_super_admin_service_active('bw_print',(SELECT is_active FROM public.services WHERE code='bw_print'),(SELECT is_active FROM public.services WHERE code='bw_print'));
SELECT throws_ok($$SELECT public.set_super_admin_service_active('bw_print',NOT(SELECT is_active FROM public.services WHERE code='bw_print'),true)$$,'PT409',NULL,'stale configuration rejected');
SELECT public.replace_super_admin_photo_print_rate(id,amount,NOT is_provisional) FROM public.photo_print_rates WHERE is_active LIMIT 1;
SELECT is((SELECT count(*) FROM public.staff_notifications),(SELECT count FROM counts_201),'no-op/stale/provisional-only mutations produce no event');
-- Excluded tables have no notification observer. Their RPCs are unchanged.
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE NOT t.tgisinternal AND p.proname LIKE 'swiftpress_notify_%' AND t.tgrelid IN('public.shop_settings'::regclass,'public.profiles'::regclass,'public.branches'::regclass,'public.inventory_usage_rules'::regclass,'public.inventory_items'::regclass)),'Shop Settings, staff, branch, physical ink and Inventory Units have no configuration observer');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN('update_super_admin_shop_settings','create_super_admin_branch','set_super_admin_staff_active','get_super_admin_reports','update_super_admin_printer_ink_calibration','set_super_admin_inventory_package') AND prosrc LIKE '%swiftpress_notify_configuration_changes%'),'excluded mutation/report RPCs have no configuration side effect');
SELECT * FROM finish();
ROLLBACK;
