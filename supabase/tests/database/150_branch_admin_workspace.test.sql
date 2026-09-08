BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

-- Function identity and least-privilege posture.
SELECT ok(to_regprocedure('public.get_branch_admin_context()') IS NOT NULL, 'BA-1 context function exists');
SELECT ok(to_regprocedure('public.get_branch_admin_dashboard()') IS NOT NULL, 'BA-1 dashboard function exists');
SELECT ok(to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)') IS NOT NULL, 'BA-1 orders function exists');
SELECT ok(to_regprocedure('public.get_branch_admin_order_detail(uuid)') IS NOT NULL, 'BA-1 detail function exists');

SELECT is((SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
  to_regprocedure('public.get_branch_admin_context()'),
  to_regprocedure('public.get_branch_admin_dashboard()'),
  to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)'),
  to_regprocedure('public.get_branch_admin_order_detail(uuid)')
) AND prosecdef AND provolatile = 's' AND proconfig = ARRAY['search_path=pg_catalog']::text[]), 4::bigint,
  'all BA-1 functions are STABLE SECURITY DEFINER with a fixed safe search_path');
SELECT is((SELECT count(*) FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_roles r ON r.oid=p.proowner WHERE p.oid IN (
  to_regprocedure('public.get_branch_admin_context()'),
  to_regprocedure('public.get_branch_admin_dashboard()'),
  to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)'),
  to_regprocedure('public.get_branch_admin_order_detail(uuid)')
) AND r.rolname='swiftpress_registered_order_owner'), 4::bigint, 'BA-1 functions use the protected order owner');
SELECT is((SELECT count(*) FROM unnest(ARRAY[
  to_regprocedure('public.get_branch_admin_context()'),
  to_regprocedure('public.get_branch_admin_dashboard()'),
  to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)'),
  to_regprocedure('public.get_branch_admin_order_detail(uuid)')
]) f WHERE has_function_privilege('authenticated',f::oid,'EXECUTE')), 4::bigint, 'authenticated may invoke BA-1 projections');
SELECT is((SELECT count(*) FROM unnest(ARRAY[
  to_regprocedure('public.get_branch_admin_context()'),
  to_regprocedure('public.get_branch_admin_dashboard()'),
  to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)'),
  to_regprocedure('public.get_branch_admin_order_detail(uuid)')
]) f WHERE has_function_privilege('anon',f::oid,'EXECUTE')), 0::bigint, 'anon cannot invoke BA-1 projections');
SELECT is((SELECT count(*) FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) a
  WHERE p.oid IN (to_regprocedure('public.get_branch_admin_context()'),to_regprocedure('public.get_branch_admin_dashboard()'),
    to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)'),to_regprocedure('public.get_branch_admin_order_detail(uuid)'))
    AND a.grantee=0 AND a.privilege_type='EXECUTE'), 0::bigint, 'PUBLIC has no BA-1 execute grant');

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
ALTER TABLE public.order_files DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-0000-0000-000000150001','BA-1 Branch A','150 Main Street',true),
 ('00000000-0000-0000-0000-000000150002','BA-1 Branch B','150 Other Street',true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-0000-0000-000000150011','authenticated','authenticated','ba1-admin@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000150012','authenticated','authenticated','ba1-other-admin@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000150013','authenticated','authenticated','ba1-customer@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000150014','authenticated','authenticated','ba1-super@example.invalid','',now(),'{}','{}',now(),now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000150011','Branch Admin Alpha','branch_admin','00000000-0000-0000-0000-000000150001',true),
 ('00000000-0000-0000-0000-000000150012','Branch Admin Beta','branch_admin','00000000-0000-0000-0000-000000150002',true),
 ('00000000-0000-0000-0000-000000150013','Registered Customer 150','customer',NULL,true),
 ('00000000-0000-0000-0000-000000150014','Super Admin 150','super_admin',NULL,true)
ON CONFLICT (id) DO UPDATE SET full_name=excluded.full_name,role=excluded.role,branch_id=excluded.branch_id,is_active=excluded.is_active;

INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES
 ('00000000-0000-0000-0000-000000150021','00000000-0000-0000-0000-000000150001','BA1-GUEST-SECRET-HASH-A','open',now()+interval '1 hour'),
 ('00000000-0000-0000-0000-000000150022','00000000-0000-0000-0000-000000150002','BA1-GUEST-SECRET-HASH-B','open',now()+interval '1 hour')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at) VALUES
 ('00000000-0000-0000-0000-000000150101','00000000-0000-0000-0000-000000150001',NULL,'00000000-0000-0000-0000-000000150021','bw_print','walk_in','payment_pending','a4',1,1,5,5,'{}',now()),
 ('00000000-0000-0000-0000-000000150102','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'colored_print','registered','converted','a4',1,2,20,20,'{}',now()),
 ('00000000-0000-0000-0000-000000150103','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'book_binding','registered','converted','a4',1,3,30,30,'{}',now()),
 ('00000000-0000-0000-0000-000000150104','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'photo_print','registered','converted',NULL,2,NULL,40,40,'{}',now()),
 ('00000000-0000-0000-0000-000000150105','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'tarpaulin_printing','registered','converted',NULL,1,1,50,50,'{}',now()),
 ('00000000-0000-0000-0000-000000150106','00000000-0000-0000-0000-000000150002',NULL,'00000000-0000-0000-0000-000000150022','bw_print','walk_in','payment_pending','a4',1,1,60,60,'{}',now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at) VALUES
 ('00000000-0000-0000-0000-000000150201','BA1-PENDING-A','00000000-0000-0000-0000-000000150101','00000000-0000-0000-0000-000000150001',NULL,'00000000-0000-0000-0000-000000150021','bw_print','walk_in','pending','standard',1,'a4',1,5,'Walk-in Customer','B&W Print','{"cost_items":[{"description":"Print","quantity":1,"unit_amount":5,"line_amount":5}]}',now()-interval '1 minute',NULL,NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000150202','BA1-CONFIRMED-A','00000000-0000-0000-0000-000000150102','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'colored_print','registered','confirmed','standard',1,'a4',2,20,'Registered Customer 150','Colored Print','{"printable_pages_per_copy":2,"blank_pages_skipped_per_copy":0}',now()-interval '2 minutes',now()-interval '2 minutes',NULL,NULL,NULL),
 ('00000000-0000-0000-0000-000000150203','BA1-PROCESSING-A','00000000-0000-0000-0000-000000150103','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'book_binding','registered','processing','standard',1,'a4',3,30,'Registered Customer 150','Book Binding','{}',now()-interval '3 minutes',now()-interval '3 minutes',now()-interval '2 minutes',NULL,NULL),
 ('00000000-0000-0000-0000-000000150204','BA1-READY-A','00000000-0000-0000-0000-000000150104','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'photo_print','registered','ready_for_claiming','standard',2,NULL,NULL,40,'Registered Customer 150','Photo Print','{"photo_configuration":{"mode":"loose_print"}}',now()-interval '4 minutes',now()-interval '4 minutes',now()-interval '3 minutes',now()-interval '1 minute',NULL),
 ('00000000-0000-0000-0000-000000150205','BA1-COMPLETED-A','00000000-0000-0000-0000-000000150105','00000000-0000-0000-0000-000000150001','00000000-0000-0000-0000-000000150013',NULL,'tarpaulin_printing','registered','completed','tarpaulin',1,NULL,1,50,'Registered Customer 150','Tarpaulin Printing','{"tarpaulin_configuration":{"layout_design":false}}',now()-interval '5 minutes',now()-interval '5 minutes',now()-interval '4 minutes',now()-interval '3 minutes',now()-interval '2 minutes'),
 ('00000000-0000-0000-0000-000000150206','BA1-PENDING-B','00000000-0000-0000-0000-000000150106','00000000-0000-0000-0000-000000150002',NULL,'00000000-0000-0000-0000-000000150022','bw_print','walk_in','pending','standard',1,'a4',1,60,'Other Branch Walk-in','B&W Print','{}',now(),NULL,NULL,NULL,NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES
 ('00000000-0000-0000-0000-000000150301','00000000-0000-0000-0000-000000150102','00000000-0000-0000-0000-000000150202','00000000-0000-0000-0000-000000150001','gcash_online','successful',20,'ba1-payment-150',now()-interval '2 minutes')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at) VALUES
 ('00000000-0000-0000-0000-000000150202',NULL,'confirmed','payment_gateway','Safe confirmed reason',now()-interval '2 minutes');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000150011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_admin_context()->>'display_name','Branch Admin Alpha','context returns only the current Branch Admin identity');
SELECT is(public.get_branch_admin_context()->'branch'->>'name','BA-1 Branch A','context derives the assigned branch server-side');
SELECT is((public.get_branch_admin_dashboard()->'counts'->>'active')::integer,4,'active count includes Pending, Confirmed, Processing, and Ready only');
SELECT is((public.get_branch_admin_dashboard()->'counts'->>'pending')::integer,1,'dashboard excludes another branch Pending order');
SELECT is(jsonb_array_length(public.get_branch_admin_dashboard()->'recent_active_orders'),4,'dashboard excludes Completed and other-branch orders from active overview');
SELECT is((public.get_branch_admin_orders('pending',NULL,'walk_in','%',1)->>'total_count')::integer,0,'literal wildcard search does not become an unbounded pattern');
SELECT is((public.get_branch_admin_orders('pending','bw_print','walk_in','Walk-in',1)->>'total_count')::integer,1,'orders supports safe service, type, and name search together');
SELECT is(public.get_branch_admin_orders('pending',NULL,NULL,NULL,1)->>'page_size','25','orders enforces the BA-1 page size');
SELECT is(public.get_branch_admin_orders('completed','tarpaulin_printing','registered','BA1-COMPLETED',1)->'items'->0->>'order_reference','BA1-COMPLETED-A','orders filters status, service, type, and reference');
SELECT ok((public.get_branch_admin_order_detail('00000000-0000-0000-0000-000000150202')->'payment') ?& ARRAY['method','status','amount','paid_at'], 'detail returns safe read-only payment fields');
SELECT ok(NOT (public.get_branch_admin_order_detail('00000000-0000-0000-0000-000000150202') ?| ARRAY['claim_token','claim_pin','claim_hash','guest_token','access_token_hash','original_object_path','original_bucket']), 'detail omits claim, Guest, and Storage secrets');
SELECT throws_ok($$SELECT public.get_branch_admin_order_detail('00000000-0000-0000-0000-000000150206')$$,'P0002',NULL,'other-branch detail is not-found-equivalent');
SELECT throws_ok($$SELECT public.get_branch_admin_order_detail('00000000-0000-0000-0000-000000150999')$$,'P0002',NULL,'nonexistent detail uses the same not-found-equivalent');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000150013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_context()$$,'42501',NULL,'customer cannot use BA-1 context');
SELECT throws_ok($$SELECT public.get_branch_admin_dashboard()$$,'42501',NULL,'customer cannot use BA-1 dashboard');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000150014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_branch_admin_orders('pending',NULL,NULL,NULL,1)$$,'42501',NULL,'Super Admin is not silently admitted as Branch Admin');
RESET ROLE;

-- The projections are read-only and preserve all operational tables.
CREATE TEMP TABLE ba1_before AS SELECT
 (SELECT count(*) FROM public.orders) orders_count,
 (SELECT count(*) FROM public.payments) payments_count,
 (SELECT count(*) FROM public.queue_entries) queue_count,
 (SELECT count(*) FROM public.branch_inventory) inventory_count,
 (SELECT count(*) FROM public.release_records) release_count,
 (SELECT count(*) FROM public.claim_tokens) claim_count;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000150011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.get_branch_admin_context(),public.get_branch_admin_dashboard(),public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1),public.get_branch_admin_order_detail('00000000-0000-0000-0000-000000150202')$$,'all BA-1 reads execute without mutation authority');
RESET ROLE;
SELECT is((SELECT row(orders_count,payments_count,queue_count,inventory_count,release_count,claim_count)::text FROM ba1_before),
 (SELECT row((SELECT count(*) FROM public.orders),(SELECT count(*) FROM public.payments),(SELECT count(*) FROM public.queue_entries),(SELECT count(*) FROM public.branch_inventory),(SELECT count(*) FROM public.release_records),(SELECT count(*) FROM public.claim_tokens))::text),
 'BA-1 reads do not mutate orders, payments, queue, inventory, release records, or claim tokens');

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'BA-1 introduces no Table 41');
SELECT ok(NOT has_table_privilege('authenticated','public.orders','SELECT'),'authenticated still has no direct orders SELECT');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected owner does not retain schema CREATE');

SELECT * FROM finish();
ROLLBACK;
