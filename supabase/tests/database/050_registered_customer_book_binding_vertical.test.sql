BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,
    'public.proceed_registered_customer_book_binding_submission(uuid)'::regprocedure,
    'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,
    'public.start_next_book_binding_order(uuid)'::regprocedure,
    'public.mark_book_binding_order_ready(uuid)'::regprocedure,
    'public.release_book_binding_order(uuid,text,public.verification_method)'::regprocedure
  ) AND prosecdef),
  6::bigint,
  'the six consequential commercial and operational functions are SECURITY DEFINER'
);

SELECT is(
  (SELECT count(*) FROM public.book_binding_rates WHERE is_active),
  3::bigint,
  'one active canonical Book Binding rate exists for every paper size'
);

SELECT is(
  (SELECT count(*) FROM public.etc_baselines
   WHERE service_code='book_binding' AND is_active
     AND baseline_type IN ('service_setup','service_per_page')),
  2::bigint,
  'Book Binding has the two authoritative ETC baselines'
);

SELECT is(
  (SELECT count(*) FROM public.inventory_usage_rules
   WHERE service_code='book_binding' AND is_active),
  3::bigint,
  'Book Binding retains its three paper-size rules after Binding Material retirement'
);

SELECT ok(
  NOT has_function_privilege('anon', 'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)', 'EXECUTE'),
  'only service_role can invoke authoritative PayMongo finalization'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000500001','Vertical Branch 050','Vertical Address 050',true);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
  ('00000000-0000-0000-0000-000000500011','authenticated','authenticated','vertical-customer-050@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000500012','authenticated','authenticated','vertical-admin-050@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-0000-0000-000000500013','authenticated','authenticated','vertical-other-050@example.invalid','',now(),'{}','{}',now(),now());

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active) VALUES
  ('00000000-0000-0000-0000-000000500011','Vertical Customer 050','customer',NULL,true),
  ('00000000-0000-0000-0000-000000500012','Vertical Admin 050','branch_admin','00000000-0000-0000-0000-000000500001',true),
  ('00000000-0000-0000-0000-000000500013','Other Customer 050','customer',NULL,true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status,
  paper_size, quantity, book_title_line_count, book_name_count,
  subtotal_amount, finishing_amount, addon_amount, total_amount,
  branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000500101',
  '00000000-0000-0000-0000-000000500001',
  '00000000-0000-0000-0000-000000500011',
  'book_binding','registered','draft','short',2,2,1,
  0,0,0,0,now()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope,
  original_file_name, mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
) VALUES (
  '00000000-0000-0000-0000-000000500201',
  '00000000-0000-0000-0000-000000500101',1,'registered',
  'vertical-050.pdf','application/pdf','pdf',2048,repeat('a',64),repeat('a',64),
  'order-files','test/050/vertical',225,'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version,
  total_pages, started_at, completed_at
) VALUES (
  '00000000-0000-0000-0000-000000500301',
  '00000000-0000-0000-0000-000000500201',
  'book_binding','completed','vertical-engine-050',225,now(),now()
);

SELECT set_config('app.settings.jwt_secret', repeat('x',64), true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000500011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost('00000000-0000-0000-0000-000000500101')$$,
  'an eligible customer can calculate authoritative Book Binding cost'
);

SELECT is(
  (public.get_registered_customer_book_binding_cost_preview('00000000-0000-0000-0000-000000500101')->>'total_amount')::numeric,
  840.00::numeric,
  'started-block, cover-surcharge, and copies produce the canonical exact-decimal total'
);

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_registered_customer_book_binding_cost_preview(
      '00000000-0000-0000-0000-000000500101'
    ) -> 'cost_items'
  ),
  3,
  'cost calculation writes exactly one base, additional-block, and cover row'
);

SELECT lives_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost('00000000-0000-0000-0000-000000500101')$$,
  'recalculation safely replaces the unlocked cost snapshot'
);

SELECT is(
  pg_catalog.jsonb_array_length(
    public.get_registered_customer_book_binding_cost_preview(
      '00000000-0000-0000-0000-000000500101'
    ) -> 'cost_items'
  ),
  3,
  'recalculation does not accumulate duplicate stale cost items'
);

SELECT lives_ok(
  $$SELECT public.proceed_registered_customer_book_binding_submission('00000000-0000-0000-0000-000000500101')$$,
  'Proceed atomically locks the reviewed transaction'
);

SELECT throws_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost('00000000-0000-0000-0000-000000500101')$$,
  'P0002',
  'SwiftPress Book Binding submission is not eligible for costing',
  'locked submissions cannot be recalculated'
);

CREATE TEMP TABLE payment_050 (id uuid, checkout_id text);
GRANT SELECT, INSERT ON payment_050 TO authenticated;
GRANT SELECT ON payment_050 TO service_role;
INSERT INTO payment_050 (id)
SELECT (public.get_or_create_registered_customer_paymongo_payment(
  '00000000-0000-0000-0000-000000500101'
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
WHERE submission_id='00000000-0000-0000-0000-000000500101';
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
WHERE branch_id='00000000-0000-0000-0000-000000500001';

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000500012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_book_binding_order((SELECT id FROM order_050))$$, 'assigned staff can start the next Standard order');
SELECT lives_ok($$SELECT public.mark_book_binding_order_ready((SELECT id FROM order_050))$$, 'assigned staff can mark Processing Book Binding ready');

RESET ROLE;
CREATE TEMP TABLE token_050 (token text);
GRANT SELECT, INSERT ON token_050 TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000500011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO token_050 SELECT public.get_registered_customer_claim_token((SELECT id FROM order_050))->>'token';
SELECT matches(
  (SELECT token FROM token_050),
  '^[0-9]{6}$',
  'the owning customer receives a six-digit active claim credential'
);

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000500013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.get_registered_customer_claim_token((SELECT id FROM order_050))$$,
  'P0002', 'SwiftPress claim token is unavailable',
  'another customer cannot retrieve the claim credential'
);

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000500012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.release_book_binding_order((SELECT id FROM order_050),(SELECT token FROM token_050),'pin_entry')$$,
  'assigned staff can securely release with the valid credential and available inventory'
);

RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT id FROM order_050)), 'completed', 'release completes the order');
SELECT is((SELECT status::text FROM public.claim_tokens WHERE order_id=(SELECT id FROM order_050)), 'invalidated', 'release invalidates the token');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'release records exactly the applicable paper deduction after Binding Material retirement');
SELECT ok((SELECT bool_and(retention_delete_at IS NOT NULL) FROM public.order_files WHERE order_id=(SELECT id FROM order_050)), 'release schedules Registered files for 30-day retention');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT id FROM order_050)), 1::bigint, 'release creates exactly one permanent release record');

SELECT * FROM finish();
ROLLBACK;
