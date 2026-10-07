BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT ok(to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)') IS NOT NULL, 'BA-2 confirmation function exists');
SELECT is((SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)')),true,'function is SECURITY DEFINER');
SELECT is((SELECT provolatile FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)')),'v'::"char",'function is VOLATILE');
SELECT is((SELECT proconfig FROM pg_catalog.pg_proc WHERE oid=to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)')),ARRAY['search_path=pg_catalog']::text[],'function fixes search_path');
SELECT is((SELECT r.rolname FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner WHERE p.oid=to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)')),'swiftpress_registered_order_owner','function uses the protected Registered-order owner');
SELECT ok(has_function_privilege('authenticated','public.confirm_branch_admin_walk_in_payment(uuid)','EXECUTE'),'authenticated may execute BA-2 RPC');
SELECT ok(NOT has_function_privilege('anon','public.confirm_branch_admin_walk_in_payment(uuid)','EXECUTE'),'anon cannot execute BA-2 RPC');
SELECT ok(NOT has_function_privilege('service_role','public.confirm_branch_admin_walk_in_payment(uuid)','EXECUTE'),'service_role cannot execute BA-2 RPC');
SELECT is((SELECT count(*) FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) a WHERE p.oid=to_regprocedure('public.confirm_branch_admin_walk_in_payment(uuid)') AND a.grantee=0 AND a.privilege_type='EXECUTE'),0::bigint,'PUBLIC has no BA-2 execute grant');
SELECT ok(NOT has_table_privilege('authenticated','public.payments','UPDATE'),'authenticated has no direct payment UPDATE');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'BA-2 introduces no Table 41');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected owner retains no schema CREATE');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles member_role ON member_role.oid=m.member JOIN pg_catalog.pg_roles granted_role ON granted_role.oid=m.roleid WHERE member_role.rolname='postgres' AND granted_role.rolname='swiftpress_registered_order_owner'),'migration owner membership was revoked');

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-0000-0000-000000151001','BA-2 Branch A','151 Main Street',true),
 ('00000000-0000-0000-0000-000000151002','BA-2 Branch B','151 Other Street',true)
ON CONFLICT (id) DO NOTHING;
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000151001' OR id='00000000-0000-0000-0000-000000151002';

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-0000-0000-000000151011','authenticated','authenticated','ba2-admin@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000151012','authenticated','authenticated','ba2-other@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000151013','authenticated','authenticated','ba2-customer@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000151014','authenticated','authenticated','ba2-super@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000151015','authenticated','authenticated','ba2-inactive@example.invalid','',now(),'{}','{}',now(),now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000151011','BA-2 Admin','branch_admin','00000000-0000-0000-0000-000000151001',true),
 ('00000000-0000-0000-0000-000000151012','BA-2 Other Admin','branch_admin','00000000-0000-0000-0000-000000151002',true),
 ('00000000-0000-0000-0000-000000151013','BA-2 Customer','customer',NULL,true),
 ('00000000-0000-0000-0000-000000151014','BA-2 Super','super_admin',NULL,true),
 ('00000000-0000-0000-0000-000000151015','BA-2 Inactive','branch_admin','00000000-0000-0000-0000-000000151001',false)
ON CONFLICT (id) DO UPDATE SET role=excluded.role,branch_id=excluded.branch_id,is_active=excluded.is_active;

INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
SELECT ('00000000-0000-0000-0000-' || pg_catalog.lpad(n::text,12,'0'))::uuid,
 CASE WHEN n=151022 THEN '00000000-0000-0000-0000-000000151002'::uuid ELSE '00000000-0000-0000-0000-000000151001'::uuid END,
 'BA2-GUEST-'||n,'open',now()+interval '1 hour'
FROM pg_catalog.generate_series(151021,151032) n
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
SELECT ('00000000-0000-0000-0000-' || pg_catalog.lpad((151100+n)::text,12,'0'))::uuid,
 CASE WHEN n=2 THEN '00000000-0000-0000-0000-000000151002'::uuid ELSE '00000000-0000-0000-0000-000000151001'::uuid END,
 NULL,('00000000-0000-0000-0000-' || pg_catalog.lpad((151020+n)::text,12,'0'))::uuid,
 CASE WHEN n=2 THEN 'photo_print' ELSE 'book_binding' END,'walk_in','payment_pending','a4',1,1,10+n,10+n,'{}',now()
FROM pg_catalog.generate_series(1,12) n;

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
VALUES ('00000000-0000-0000-0000-000000151113','00000000-0000-0000-0000-000000151001','00000000-0000-0000-0000-000000151013','book_binding','registered','converted','a4',1,1,23,23,'{}',now());

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,confirmed_at)
SELECT ('00000000-0000-0000-0000-' || pg_catalog.lpad((151200+n)::text,12,'0'))::uuid,'BA2-'||n,
 ('00000000-0000-0000-0000-' || pg_catalog.lpad((151100+n)::text,12,'0'))::uuid,
 CASE WHEN n=2 THEN '00000000-0000-0000-0000-000000151002'::uuid ELSE '00000000-0000-0000-0000-000000151001'::uuid END,
 ('00000000-0000-0000-0000-' || pg_catalog.lpad((151020+n)::text,12,'0'))::uuid,
 CASE WHEN n=2 THEN 'photo_print' ELSE 'book_binding' END,'walk_in',CASE WHEN n=12 THEN 'confirmed'::public.order_status ELSE 'pending'::public.order_status END,'standard',1,'a4',1,10+n,'Walk-in Customer',CASE WHEN n=2 THEN 'Photo Print' ELSE 'Book Binding' END,'{}',CASE WHEN n=12 THEN now() ELSE NULL END
FROM pg_catalog.generate_series(1,12) n;

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,confirmed_at)
VALUES ('00000000-0000-0000-0000-000000151213','BA2-REGISTERED','00000000-0000-0000-0000-000000151113','00000000-0000-0000-0000-000000151001','00000000-0000-0000-0000-000000151013','book_binding','registered','confirmed','standard',1,'a4',1,23,'BA-2 Customer','Book Binding','{}',now());

INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,failed_at,expires_at,paid_at) VALUES
 ('00000000-0000-0000-0000-000000151301','00000000-0000-0000-0000-000000151101','00000000-0000-0000-0000-000000151201','00000000-0000-0000-0000-000000151001','cash','pending',11,'ba2-cash',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151302','00000000-0000-0000-0000-000000151102','00000000-0000-0000-0000-000000151202','00000000-0000-0000-0000-000000151002','gcash_counter','pending',12,'ba2-counter',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151303','00000000-0000-0000-0000-000000151103','00000000-0000-0000-0000-000000151203','00000000-0000-0000-0000-000000151001','gcash_online','pending',13,'ba2-online',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151304','00000000-0000-0000-0000-000000151104','00000000-0000-0000-0000-000000151204','00000000-0000-0000-0000-000000151001','cash','pending',99,'ba2-amount',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151305','00000000-0000-0000-0000-000000151105','00000000-0000-0000-0000-000000151205','00000000-0000-0000-0000-000000151002','cash','pending',15,'ba2-branch',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151306','00000000-0000-0000-0000-000000151107','00000000-0000-0000-0000-000000151206','00000000-0000-0000-0000-000000151001','cash','pending',16,'ba2-submission',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151307','00000000-0000-0000-0000-000000151107','00000000-0000-0000-0000-000000151207','00000000-0000-0000-0000-000000151001','cash','failed',17,'ba2-failed',now(),NULL,NULL),
 ('00000000-0000-0000-0000-000000151308','00000000-0000-0000-0000-000000151108','00000000-0000-0000-0000-000000151208','00000000-0000-0000-0000-000000151001','cash','expired',18,'ba2-expired',NULL,now(),NULL),
 ('00000000-0000-0000-0000-000000151310','00000000-0000-0000-0000-000000151110','00000000-0000-0000-0000-000000151210','00000000-0000-0000-0000-000000151001','cash','pending',20,'ba2-multi-a',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151311','00000000-0000-0000-0000-000000151110','00000000-0000-0000-0000-000000151210','00000000-0000-0000-0000-000000151001','gcash_counter','pending',20,'ba2-multi-b',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000151312','00000000-0000-0000-0000-000000151112','00000000-0000-0000-0000-000000151212','00000000-0000-0000-0000-000000151001','cash','successful',22,'ba2-inconsistent',NULL,NULL,now());

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151201')->>'already_confirmed','false','Cash confirmation succeeds');
RESET ROLE;

SELECT is((SELECT status::text FROM public.payments WHERE id='00000000-0000-0000-0000-000000151301'),'successful','Cash payment becomes successful');
SELECT ok((SELECT paid_at IS NOT NULL FROM public.payments WHERE id='00000000-0000-0000-0000-000000151301'),'Cash paid_at is set');
SELECT is((SELECT amount FROM public.payments WHERE id='00000000-0000-0000-0000-000000151301'),11.00::numeric,'Cash amount is unchanged');
SELECT is((SELECT method::text FROM public.payments WHERE id='00000000-0000-0000-0000-000000151301'),'cash','Cash method is unchanged');
SELECT is((SELECT status::text FROM public.orders WHERE id='00000000-0000-0000-0000-000000151201'),'confirmed','Cash order becomes Confirmed');
SELECT ok((SELECT confirmed_at=paid_at FROM public.orders o JOIN public.payments p ON p.order_id=o.id WHERE o.id='00000000-0000-0000-0000-000000151201'),'order and payment use one timestamp');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id='00000000-0000-0000-0000-000000151201' AND from_status='pending' AND to_status='confirmed' AND actor_type='admin' AND changed_by='00000000-0000-0000-0000-000000151011'),1::bigint,'one identified admin history row exists');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id='00000000-0000-0000-0000-000000151201' AND queue_lane='standard' AND removed_at IS NULL),1::bigint,'one active Standard queue entry exists');
SELECT ok((SELECT position>0 FROM public.queue_entries WHERE order_id='00000000-0000-0000-0000-000000151201'),'queue position convention is positive');
SELECT is((SELECT count(*) FROM public.order_estimates WHERE order_id='00000000-0000-0000-0000-000000151201'),1::bigint,'estimate recalculation creates current state');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id='00000000-0000-0000-0000-000000151201'),0::bigint,'Guest confirmation creates no persistent notification');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151201')->>'already_confirmed','true','repeat confirmation is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id='00000000-0000-0000-0000-000000151201'),1::bigint,'repeat creates no history duplicate');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id='00000000-0000-0000-0000-000000151201'),1::bigint,'repeat creates no queue duplicate');
SELECT is((SELECT count(*) FROM public.order_estimates WHERE order_id='00000000-0000-0000-0000-000000151201'),1::bigint,'repeat does not corrupt estimates');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151202')->>'payment_status','successful','Counter GCash confirmation succeeds');
RESET ROLE;
SELECT is((SELECT row(p.status::text,o.status::text,q.queue_lane::text)::text FROM public.payments p JOIN public.orders o ON o.id=p.order_id JOIN public.queue_entries q ON q.order_id=o.id WHERE o.id='00000000-0000-0000-0000-000000151202'),'('||'successful,confirmed,standard'||')','Counter GCash has the complete atomic outcome');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151202')$$,'42501',NULL,'cross-branch order is unavailable');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151203')$$,'55000',NULL,'online GCash is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151204')$$,'55000',NULL,'amount mismatch is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151205')$$,'55000',NULL,'payment branch mismatch is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151206')$$,'55000',NULL,'payment submission mismatch is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151207')$$,'55000',NULL,'failed payment is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151208')$$,'55000',NULL,'expired payment is rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151209')$$,'55000',NULL,'zero payment attempts are rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151210')$$,'55000',NULL,'multiple pending attempts are rejected');
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151212')$$,'55000',NULL,'inconsistent Confirmed state is rejected');
RESET ROLE;

SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id IN ('00000000-0000-0000-0000-000000151203','00000000-0000-0000-0000-000000151204','00000000-0000-0000-0000-000000151205','00000000-0000-0000-0000-000000151206','00000000-0000-0000-0000-000000151207','00000000-0000-0000-0000-000000151208','00000000-0000-0000-0000-000000151209','00000000-0000-0000-0000-000000151210')),0::bigint,'failed confirmations leave no queue rows');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id IN ('00000000-0000-0000-0000-000000151203','00000000-0000-0000-0000-000000151204','00000000-0000-0000-0000-000000151205','00000000-0000-0000-0000-000000151206','00000000-0000-0000-0000-000000151207','00000000-0000-0000-0000-000000151208','00000000-0000-0000-0000-000000151209','00000000-0000-0000-0000-000000151210')),0::bigint,'failed confirmations leave no history rows');
SELECT is((SELECT count(*) FROM public.orders WHERE id IN ('00000000-0000-0000-0000-000000151203','00000000-0000-0000-0000-000000151204','00000000-0000-0000-0000-000000151205','00000000-0000-0000-0000-000000151206','00000000-0000-0000-0000-000000151207','00000000-0000-0000-0000-000000151208','00000000-0000-0000-0000-000000151209','00000000-0000-0000-0000-000000151210') AND status='pending'),8::bigint,'failed confirmations leave orders Pending');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151209')$$,'42501',NULL,'Customer is rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151209')$$,'42501',NULL,'Super Admin is rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151015","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151209')$$,'42501',NULL,'inactive Branch Admin is rejected');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000151011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.confirm_branch_admin_walk_in_payment('00000000-0000-0000-0000-000000151213')$$,'55000',NULL,'Registered order is rejected');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
