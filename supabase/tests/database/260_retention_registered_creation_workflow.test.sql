-- Complete Registered workflow using current onboarding and actual public creation,
-- file-registration, configuration, costing, quotation, payment, order and release RPCs.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025801'||n)::uuid,'authenticated','authenticated','backend-258-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000258112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
CREATE TEMP TABLE backend258_branch(branch uuid);
GRANT SELECT,INSERT ON backend258_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend258_branch SELECT public.create_branch_with_invited_admin('Backend 258 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000258013','Synthetic branch admin','00000000-0000-4000-8000-000000258112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258211',action)
 FROM backend258_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258212','login') FROM backend258_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000258010','authenticated','authenticated','backend258@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend258_branch);

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000260011','authenticated','authenticated','other260@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000260011','Other customer','customer',true);
CREATE TEMP TABLE compat260_ids(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON compat260_ids TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO compat260_ids SELECT 'registered',public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'book_binding');
INSERT INTO compat260_ids SELECT code,public.create_registered_customer_submission((SELECT branch FROM backend258_branch),code) FROM public.public_service_catalog WHERE code<>'book_binding' AND allows_registered_orders;
RESET ROLE;
SELECT is((SELECT count(*) FROM compat260_ids),5::bigint,'owning active Customer creates all five Registered service drafts');
SELECT ok((SELECT bool_and(s.expires_at=s.created_at+interval '24 hours' AND s.status='draft' AND s.total_amount=0 AND s.configuration_locked_at IS NULL) FROM public.order_submissions s JOIN compat260_ids i ON i.id=s.id),'all actual creations retain canonical deadline and safe defaults');
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata)
SELECT 'order-files','registered/00000000-0000-4000-8000-000000258010/'||id||'/1','00000000-0000-4000-8000-000000258010','{"size":2048,"mimetype":"application/pdf"}' FROM compat260_ids WHERE label='registered';
SET LOCAL ROLE authenticated;
INSERT INTO compat260_ids SELECT 'file',public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000258010/'||(SELECT id FROM compat260_ids WHERE label='registered')||'/1','synthetic260.pdf');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT id FROM compat260_ids WHERE label='file')),1::bigint,'actual Storage registration creates one file');
-- Synthetic completed analyzer output; no external document or provider is accessed.
UPDATE public.order_files SET page_count=225,validation_status='valid',sha256_hex=repeat('a',64),canonical_sha256_hex=repeat('a',64) WHERE id=(SELECT id FROM compat260_ids WHERE label='file');
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version,total_pages,started_at,completed_at)
SELECT id,'book_binding','completed','synthetic260',225,now(),now() FROM compat260_ids WHERE label='file';
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_registered_customer_book_binding_configuration((SELECT id FROM compat260_ids WHERE label='registered'),'short',2,2::smallint,1::smallint)$$,'actual Registered configuration remains authorized');
RESET ROLE;
SELECT ok((SELECT branch_locked_at IS NOT NULL AND expires_at=created_at+interval '24 hours' FROM public.order_submissions WHERE id=(SELECT id FROM compat260_ids WHERE label='registered')),'upload/configuration preserve parent lock and absolute deadline');
SELECT set_config('app.settings.jwt_secret', repeat('x',64), true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000258010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost((SELECT id FROM compat260_ids WHERE label='registered'))$$,
  'an eligible customer can calculate authoritative Book Binding cost'
);

SELECT is(
  (public.get_registered_customer_book_binding_cost_preview((SELECT id FROM compat260_ids WHERE label='registered'))->>'total_amount')::numeric,
  840.00::numeric,
  'started-block, cover-surcharge, and copies produce the canonical exact-decimal total'
);

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_registered_customer_book_binding_cost_preview(
      (SELECT id FROM compat260_ids WHERE label='registered')
    ) -> 'cost_items'
  ),
  3,
  'cost calculation writes exactly one base, additional-block, and cover row'
);

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost((SELECT id FROM compat260_ids WHERE label='registered'))$$,
  'recalculation safely replaces the unlocked cost snapshot'
);

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_registered_customer_book_binding_cost_preview(
      (SELECT id FROM compat260_ids WHERE label='registered')
    ) -> 'cost_items'
  ),
  3,
  'recalculation does not accumulate duplicate stale cost items'
);

SELECT lives_ok(
  $$SELECT public.proceed_registered_customer_book_binding_submission((SELECT id FROM compat260_ids WHERE label='registered'))$$,
  'Proceed atomically locks the reviewed transaction'
);

SELECT throws_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost((SELECT id FROM compat260_ids WHERE label='registered'))$$,
  'P0002',
  'SwiftPress Book Binding submission is not eligible for costing',
  'locked submissions cannot be recalculated'
);

CREATE TEMP TABLE payment_050 (id uuid, checkout_id text);
GRANT SELECT, INSERT ON payment_050 TO authenticated;
GRANT SELECT ON payment_050 TO service_role;
INSERT INTO payment_050 (id)
SELECT (public.get_or_create_registered_customer_paymongo_payment(
  (SELECT id FROM compat260_ids WHERE label='registered')
)->>'payment_id')::uuid;
UPDATE payment_050 SET checkout_id='cs_vertical050';

SELECT lives_ok(
  $$SELECT public.attach_registered_customer_paymongo_checkout(
    (SELECT id FROM payment_050), 'cs_vertical050',
    'https://checkout.paymongo.com/cs_vertical050'
  )$$,
  'the customer can attach only a valid PayMongo checkout response to the pending attempt'
);

RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;

SELECT lives_ok(
  $$SELECT public.confirm_registered_customer_paymongo_payment(
    (SELECT id FROM payment_050), 'cs_vertical050', 'pay_vertical050',
    84000, now(), 'evt_vertical050', false
  )$$,
  'a trusted service-role callback atomically finalizes the paid Registered order'
);

SELECT lives_ok(
  $$SELECT public.confirm_registered_customer_paymongo_payment(
    (SELECT id FROM payment_050), 'cs_vertical050', 'pay_vertical050',
    84000, now(), 'evt_vertical050', false
  )$$,
  'duplicate provider delivery is idempotent'
);

RESET ROLE;
CREATE TEMP TABLE order_050 AS
SELECT id FROM public.orders
WHERE submission_id=(SELECT id FROM compat260_ids WHERE label='registered');
GRANT SELECT ON order_050 TO authenticated;

SELECT is((SELECT count(*) FROM order_050), 1::bigint, 'payment creates exactly one order');
SELECT is(
  (SELECT count(*) FROM public.order_files WHERE order_id=(SELECT id FROM order_050)),
  1::bigint,
  'payment links the immutable source file to the finalized order'
);
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'payment creates exactly one Standard queue entry');
SELECT is((SELECT count(*) FROM public.order_estimates WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'payment creates one authoritative estimate');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM order_050) AND type='confirmed'), 1::bigint, 'payment creates one confirmation notification');

UPDATE public.branch_inventory SET quantity_on_hand=10000
WHERE branch_id=(SELECT branch FROM backend258_branch);

SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258013','session_id','00000000-0000-4000-8000-000000258212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_book_binding_order((SELECT id FROM order_050))$$, 'assigned staff can start the next Standard order');
SELECT lives_ok($$SELECT public.mark_book_binding_order_ready((SELECT id FROM order_050))$$, 'assigned staff can mark Processing Book Binding ready');

RESET ROLE;
CREATE TEMP TABLE token_050 (token text);
GRANT SELECT, INSERT ON token_050 TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000258010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO token_050 SELECT public.get_registered_customer_claim_token((SELECT id FROM order_050))->>'token';
SELECT matches(
  (SELECT token FROM token_050),
  '^[0-9]{6}$',
  'the owning customer receives a six-digit active claim credential'
);

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000260011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_claim_token((SELECT id FROM order_050))$$,
  'P0002', 'SwiftPress claim token is unavailable',
  'another customer cannot retrieve the claim credential'
);

RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258013','session_id','00000000-0000-4000-8000-000000258212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.release_book_binding_order((SELECT id FROM order_050),(SELECT token FROM token_050),'pin_entry')$$,
  'assigned staff can securely release with the valid credential and available inventory'
);

RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT id FROM order_050)), 'completed', 'release completes the order');
SELECT is((SELECT status::text FROM public.claim_tokens WHERE order_id=(SELECT id FROM order_050)), 'invalidated', 'release invalidates the token');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'release records exactly the applicable paper deduction after Binding Material retirement');
SELECT ok((SELECT bool_and(f.retention_delete_at=o.completed_at+interval '1 hour') FROM public.order_files f JOIN public.orders o ON o.id=f.order_id WHERE o.id=(SELECT id FROM order_050)), 'complete workflow retains exact one-hour deadline');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'release creates exactly one permanent release record');

SELECT * FROM finish();
ROLLBACK;
