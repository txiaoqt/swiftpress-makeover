BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(87);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'), 40::bigint, 'projection adds no application table');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version = '20260929230000'), 1::bigint, 'projection migration is applied once');
SELECT has_function('public', 'get_branch_standard_queue_schedule', ARRAY[]::text[], 'protected schedule function exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), true, 'schedule is SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), 'search_path=pg_catalog', 'schedule fixes pg_catalog search path');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), 'swiftpress_registered_order_owner', 'schedule uses established protected owner');
SELECT ok(has_function_privilege('authenticated', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'authenticated may call bounded schedule');
SELECT ok(NOT has_function_privilege('anon', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'anon cannot execute schedule');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc AS p,
  pg_catalog.aclexplode(COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))) AS acl
  WHERE p.oid = 'public.get_branch_standard_queue_schedule()'::regprocedure
    AND acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'), 'PUBLIC cannot execute schedule');
SELECT ok(NOT has_function_privilege('service_role', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'service_role receives no new execution grant');
SELECT ok(pg_get_functiondef('public.get_branch_standard_queue_schedule()'::regprocedure) NOT LIKE '%p_branch_id%' AND pg_get_functiondef('public.get_branch_standard_queue_schedule()'::regprocedure) NOT LIKE '%priority_override%', 'schedule has no branch parameter or manual priority control');

CREATE TEMP TABLE queue_188_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_188_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_188_branches, queue_188_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_188_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id, name, address, is_active)
    VALUES(v_branch, 'Queue 188 ' || p_label, 'Test Address', true);
  INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES(v_admin, 'authenticated', 'authenticated', p_label || '@queue-188.invalid', '', now(), '{}', '{}', now(), now());
  INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
    VALUES(v_admin, 'Queue 188 Admin ' || p_label, 'branch_admin', v_branch, true);
  INSERT INTO queue_188_branches VALUES(p_label, v_branch, v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_188_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_188_branches WHERE label = p_branch;
  IF p_type = 'walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id, branch_id, access_token_hash, status, submission_expires_at)
      VALUES(v_guest, v_branch, 'queue-188-' || p_label, 'open', now() + interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000188099';
  END IF;
  INSERT INTO public.order_submissions(id, branch_id, customer_id, guest_session_id,
      service_code, order_type, status, paper_size, quantity, total_pages,
      subtotal_amount, total_amount, calculation_snapshot, configuration_locked_at)
    VALUES(v_submission, v_branch, v_customer, v_guest, p_service, p_type,
      CASE WHEN p_type = 'registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      1, CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 10, '{}', now() - interval '1 hour');
  INSERT INTO public.orders(id, order_reference, submission_id, branch_id, customer_id,
      guest_session_id, service_code, order_type, status, queue_lane, quantity,
      paper_size, total_pages, total_amount, customer_display_name_snapshot,
      service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at, processing_started_at, ready_at)
    VALUES(v_order, 'BA-188-' || p_label, v_submission, v_branch, v_customer,
      v_guest, p_service, p_type, p_status, p_lane, 1,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 'Queue 188 Customer', p_service,
      CASE WHEN p_service = 'photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,
      now() - interval '1 hour', now() - interval '59 minutes', p_started,
      CASE WHEN p_status = 'ready_for_claiming' THEN p_started + interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
      VALUES(v_order, v_branch, p_lane, p_position, now() - interval '59 minutes');
  END IF;
  INSERT INTO queue_188_orders VALUES(p_label, v_order, v_branch);
  RETURN v_order;
END;$f$;

SELECT pg_temp.queue_188_branch('A');
SELECT pg_temp.queue_188_branch('B');
SELECT pg_temp.queue_188_branch('C');
SELECT pg_temp.queue_188_branch('D');
SELECT pg_temp.queue_188_branch('E');
SELECT pg_temp.queue_188_branch('F');
SELECT pg_temp.queue_188_branch('G');
SELECT pg_temp.queue_188_branch('H');
SELECT pg_temp.queue_188_branch('P');
INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES('00000000-0000-0000-0000-000000188099', 'authenticated', 'authenticated',
    'customer@queue-188.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
  VALUES('00000000-0000-0000-0000-000000188099', 'Queue 188 Customer', 'customer', NULL, true);

-- Admission positions deliberately interleave Registered and Walk-in orders.
SELECT pg_temp.queue_188_order('A','a-r1','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_188_order('A','a-w1','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_188_order('A','a-w2','colored_print','walk_in','standard','confirmed',3);
SELECT pg_temp.queue_188_order('A','a-r2','book_binding','registered','standard','confirmed',4);
SELECT pg_temp.queue_188_order('A','a-w3','book_binding','walk_in','standard','confirmed',5);
SELECT pg_temp.queue_188_order('A','a-w4','bw_print','walk_in','standard','confirmed',6);
SELECT pg_temp.queue_188_order('A','a-w5','photo_print','walk_in','standard','confirmed',7);
SELECT pg_temp.queue_188_order('A','a-w6','photo_print','walk_in','standard','confirmed',8);
SELECT pg_temp.queue_188_order('A','a-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',1);

SELECT pg_temp.queue_188_order('B','b-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_188_order('B','b-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_188_order('B','b-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_188_order('B','b-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_188_order('B','b-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_188_order('B','b-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_188_order('C','c-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_188_order('C','c-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_188_order('C','c-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_188_order('C','c-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_188_order('C','c-h5','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '10 minutes');
SELECT pg_temp.queue_188_order('C','c-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_188_order('C','c-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_188_order('D','d-w1','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_188_order('D','d-w2','bw_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_188_order('E','e-r1','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_188_order('E','e-r2','colored_print','registered','standard','confirmed',2);
SELECT pg_temp.queue_188_order('F','f-w','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_188_order('F','f-processing','photo_print','walk_in','standard','processing',NULL,now()-interval '2 minutes');
UPDATE public.branches SET standard_processing_capacity = 1 WHERE id = (SELECT branch_id FROM queue_188_branches WHERE label = 'F');

-- The old million-offset UPDATE collides at 1000002 while shifting position 2.
SELECT pg_temp.queue_188_order('G','g-w','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_188_order('G','g-r1','bw_print','registered','standard','confirmed',2);
SELECT pg_temp.queue_188_order('G','g-r2','colored_print','registered','standard','confirmed',1000002);
SELECT pg_temp.queue_188_order('G','g-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',7);

-- Reverse timestamps so created_at pagination demonstrably disagrees with priority.
SELECT pg_temp.queue_188_order('P','p-r1','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_188_order('P','p-w1','colored_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_188_order('P','p-t1','tarpaulin_printing','registered','tarpaulin','confirmed',1);
SELECT pg_temp.queue_188_order('P','p-t2','tarpaulin_printing','registered','tarpaulin','confirmed',2);
SELECT pg_temp.queue_188_order('P', 'p-w' || n::text, 'photo_print', 'walk_in', 'standard', 'confirmed', n + 2)
FROM generate_series(2, 29) AS n;
UPDATE public.orders AS order_record
SET created_at = now() - interval '2 hours' - (queue_record.position * interval '1 minute')
FROM public.queue_entries AS queue_record
WHERE queue_record.order_id = order_record.id
  AND queue_record.branch_id = (SELECT branch_id FROM queue_188_branches WHERE label = 'P')
  AND queue_record.queue_lane = 'standard';

SELECT pg_temp.queue_188_order('H','h-p1','photo_print','registered','standard','processing',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_188_order('H','h-p2','photo_print','registered','standard','processing',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_188_order('H','h-c1','photo_print','registered','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_188_order('H','h-c2','photo_print','registered','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
UPDATE public.orders SET created_at=now()-interval '3 hours' WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='h-p1');
UPDATE public.orders SET created_at=now()-interval '2 hours' WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='h-p2');
UPDATE public.orders SET status='completed', completed_at=now()-interval '10 minutes' WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='h-c1');
UPDATE public.orders SET status='completed', completed_at=now()-interval '5 minutes' WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='h-c2');

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='A'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->>'capacity')::integer, 3, 'admin A sees assigned branch capacity');
SELECT is((public.get_branch_standard_queue_schedule()->>'in_use')::integer, 0, 'admin A sees no processing Standard jobs');
SELECT is((public.get_branch_standard_queue_schedule()->>'available_slots')::integer, 3, 'schedule includes available slots');
SELECT is(jsonb_array_length(public.get_branch_standard_queue_schedule()->'items'), 8, 'admin A sees eight Standard jobs from own branch only');
SELECT ok(NOT (public.get_branch_standard_queue_schedule()->'items') @> jsonb_build_array(jsonb_build_object('order_id',(SELECT order_id FROM queue_188_orders WHERE label='a-tarp'))), 'Tarpaulin is excluded');
SELECT is((SELECT count(DISTINCT item->>'service_code') FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item), 4::bigint, 'all four Standard services share one schedule');
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_188_orders AS x ON x.order_id = (item->>'order_id')::uuid),
  'a-w1,a-w2,a-w3,a-w4,a-w5,a-r1,a-w6,a-r2', 'five Walk-ins then earliest Registered then Walk-in priority resumes');
SELECT is((SELECT string_agg(item->>'order_type', ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  'walk_in,walk_in,walk_in,walk_in,walk_in,registered,walk_in,registered', 'Walk-in priority and within-type FIFO are preserved');
SELECT is((SELECT array_agg((item->>'effective_position')::integer ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  ARRAY[1,2,3,4,5,6,7,8], 'effective positions are contiguous');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE item->>'can_start_now'='true'), 1::bigint, 'only effective number one is startable with three free slots');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'start_block_reason'), NULL::text, 'eligible first item has no block reason');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->1->>'start_block_reason'), 'waiting_turn', 'later items wait their turn');
SELECT throws_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='a-w6')), '55000', NULL, 'out-of-order candidate is rejected by protected Start Processing');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='a-w1')), 'effective number one starts through existing wrapper');
SELECT is((SELECT array_agg((item->>'effective_position')::integer ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  ARRAY[1,2,3,4,5,6,7], 'remaining positions normalize after first start');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='B'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_188_orders WHERE label='b-w'), 'historical four-Walk-in streak selects one Walk-in');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->1->>'order_id')::uuid, (SELECT order_id FROM queue_188_orders WHERE label='b-r'), 'four-streak then gives Registered turn');
SELECT ok(NOT (public.get_branch_standard_queue_schedule()->'items') @> jsonb_build_array(jsonb_build_object('order_id',(SELECT order_id FROM queue_188_orders WHERE label='a-w2'))), 'another Branch Admin cannot see branch A');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='C'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_188_orders WHERE label='c-r'), 'historical five-Walk-in streak selects Registered first');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='D'), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_188_orders AS x ON x.order_id = (item->>'order_id')::uuid), 'd-w1,d-w2', 'Walk-ins continue FIFO without Registered work');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='E'), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_188_orders AS x ON x.order_id = (item->>'order_id')::uuid), 'e-r1,e-r2', 'Registered work proceeds FIFO without Walk-ins');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='F'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->>'capacity')::integer, 1, 'full branch has capacity one');
SELECT is((public.get_branch_standard_queue_schedule()->>'in_use')::integer, 1, 'full branch has one processing Standard job');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE item->>'can_start_now'='true'), 0::bigint, 'full capacity advertises no startable job');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'start_block_reason'), 'capacity_full', 'first item reports capacity full');
RESET ROLE;

SELECT set_config('request.jwt.claims', jsonb_build_object('sub','00000000-0000-0000-0000-000000188099','role','authenticated')::text, true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_queue_schedule()', '42501', NULL, 'customer cannot call Branch Admin schedule successfully');
RESET ROLE;

-- Correction schema and security contract.
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'), 40::bigint, 'correction adds no application table');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version = '20260930073000'), 1::bigint, 'correction migration is applied once');
SELECT ok(EXISTS (SELECT 1 FROM pg_indexes WHERE schemaname = 'public' AND indexname = 'queue_active_branch_lane_position_uidx'), 'active lane-position unique index survives');
SELECT has_function('public', 'swiftpress_start_next_standard_order', ARRAY['uuid','text'], 'corrected start engine exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid = 'public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure), true, 'start engine remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid = 'public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure), 'search_path=pg_catalog', 'start engine fixes pg_catalog search path');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid = 'public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure), 'swiftpress_registered_order_owner', 'start engine retains protected owner');
SELECT ok(NOT has_function_privilege('anon', 'public.swiftpress_start_next_standard_order(uuid,text)', 'EXECUTE'), 'anon cannot execute internal start engine');
SELECT ok(NOT has_function_privilege('authenticated', 'public.swiftpress_start_next_standard_order(uuid,text)', 'EXECUTE'), 'authenticated cannot execute internal start engine');
SELECT ok(NOT has_function_privilege('service_role', 'public.swiftpress_start_next_standard_order(uuid,text)', 'EXECUTE'), 'service role cannot execute internal start engine');
SELECT ok(has_function_privilege('authenticated', 'public.start_next_photo_print_order(uuid)', 'EXECUTE'), 'existing staff wrapper remains callable');
SELECT ok(NOT has_function_privilege('anon', 'public.start_next_photo_print_order(uuid)', 'EXECUTE'), 'existing staff wrapper remains closed to anon');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid = 'public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure), true, 'order list remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid = 'public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure), 'search_path=pg_catalog', 'order list fixes pg_catalog search path');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid = 'public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure), 'swiftpress_registered_order_owner', 'order list retains protected owner');
SELECT ok(has_function_privilege('authenticated', 'public.get_branch_admin_orders(text,text,text,text,integer)', 'EXECUTE'), 'authenticated can invoke guarded order list');
SELECT ok(NOT has_function_privilege('anon', 'public.get_branch_admin_orders(text,text,text,text,integer)', 'EXECUTE'), 'anon cannot invoke order list');
SELECT ok(NOT has_function_privilege('service_role', 'public.get_branch_admin_orders(text,text,text,text,integer)', 'EXECUTE'), 'service role cannot invoke order list');
SELECT ok(pg_get_functiondef('public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure) LIKE '%get_branch_standard_queue_schedule%', 'order list reuses protected schedule');

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='G'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_188_orders WHERE label='g-w'), 'sparse lane schedule number one matches protected selection');
SELECT throws_ok(format('SELECT public.start_next_bw_print_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='g-r1')), '55000', NULL, 'sparse lane out-of-order Start fails');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='g-w')), 'sparse lane Start succeeds despite million-offset collision shape');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='g-w')), 'processing', 'selected sparse-lane order becomes Processing');
SELECT ok((SELECT removed_at IS NOT NULL FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_188_orders WHERE label='g-w')), 'selected active entry is removed');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_188_orders WHERE label='g-w')), 1, 'removed historical queue position is not rewritten');
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE branch_id=(SELECT branch_id FROM queue_188_branches WHERE label='G') AND queue_lane='standard' AND removed_at IS NULL), ARRAY[1,2], 'remaining sparse Standard positions normalize to one through N');
SELECT is((SELECT string_agg(x.label, ',' ORDER BY q.position) FROM public.queue_entries q JOIN queue_188_orders x ON x.order_id=q.order_id WHERE q.branch_id=(SELECT branch_id FROM queue_188_branches WHERE label='G') AND q.queue_lane='standard' AND q.removed_at IS NULL), 'g-r1,g-r2', 'normalization preserves registered FIFO');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_188_orders WHERE label='g-tarp')), 7, 'Tarpaulin position is untouched');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_188_orders WHERE label='d-w2')), 2, 'another branch position is untouched');
SELECT ok(EXISTS (SELECT 1 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM queue_188_orders WHERE label='g-r1')), 'estimate recalculation remains functional');
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_188_orders WHERE label='g-r1'), 'schedule renumbers after successful Start');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'->0->>'queue_position')::integer, 1, 'confirmed list agrees with resulting schedule');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='P'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->>'total_count')::integer, 32, 'mixed-lane confirmed count includes thirty Standard and two Tarpaulin');
SELECT is(jsonb_array_length(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'), 25, 'confirmed page one has exactly twenty-five rows');
SELECT is(jsonb_array_length(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,2)->'items'), 7, 'confirmed page two has remaining seven rows');
SELECT is((SELECT array_agg((item->>'id')::uuid ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') WITH ORDINALITY AS rows(item,ord)),
  (SELECT array_agg((item->>'order_id')::uuid ORDER BY (item->>'effective_position')::integer) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE (item->>'effective_position')::integer <= 25), 'page one follows effective Standard positions');
SELECT is((SELECT array_agg((item->>'id')::uuid ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,2)->'items') WITH ORDINALITY AS rows(item,ord) WHERE ord <= 5),
  (SELECT array_agg((item->>'order_id')::uuid ORDER BY (item->>'effective_position')::integer) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE (item->>'effective_position')::integer BETWEEN 26 AND 30), 'page boundary follows effective order');
SELECT is((SELECT count(DISTINCT item->>'id') FROM (SELECT item FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') AS item UNION ALL SELECT item FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,2)->'items') AS item) AS pages), 32::bigint, 'two pages have no duplicate or omitted orders');
SELECT ok((SELECT bool_and((row_item.item->>'queue_position')::integer=(schedule_item.item->>'effective_position')::integer) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') AS row_item(item) JOIN jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS schedule_item(item) ON row_item.item->>'id'=schedule_item.item->>'order_id'), 'returned Standard queue numbers equal schedule positions');
SELECT is((SELECT array_agg((item->>'queue_position')::integer ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') WITH ORDINALITY AS rows(item,ord)), ARRAY(SELECT generate_series(1,25)), 'Standard queue numbers ascend on page one');
SELECT is((SELECT string_agg(item->>'queue_lane', ',' ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,2)->'items') WITH ORDINALITY AS rows(item,ord)), 'standard,standard,standard,standard,standard,tarpaulin,tarpaulin', 'mixed list keeps Tarpaulin as separate lane group');
SELECT is((SELECT array_agg((item->>'queue_position')::integer ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed','tarpaulin_printing',NULL,NULL,1)->'items') WITH ORDINALITY AS rows(item,ord)), ARRAY[1,2], 'Tarpaulin service filter retains persisted lane positions');
SELECT is((SELECT array_agg((item->>'queue_position')::integer ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed','photo_print','walk_in',NULL,1)->'items') WITH ORDINALITY AS rows(item,ord)), ARRAY(SELECT (item->>'effective_position')::integer FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE item->>'service_code'='photo_print' AND item->>'order_type'='walk_in' ORDER BY (item->>'effective_position')::integer LIMIT 25), 'service and type filters retain effective order');
SELECT is((public.get_branch_admin_orders('confirmed','bw_print','registered',NULL,1)->'items'->0->>'queue_position')::integer, 6, 'filtered Registered order retains global effective queue number');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='F'), true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='f-w')), '55000', NULL, 'capacity-full actual Start remains blocked');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='C'), true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_book_binding_order(%L)', (SELECT order_id FROM queue_188_orders WHERE label='c-r')), 'five-Walk-in fairness grants Registered actual Start');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM queue_188_orders WHERE label='c-r')), 'processing', 'fairness-selected Registered order transitions');

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_188_branches WHERE label='H'), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(x.label, ',' ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('processing',NULL,NULL,NULL,1)->'items') WITH ORDINALITY AS rows(item,ord) JOIN queue_188_orders x ON x.order_id=(rows.item->>'id')::uuid), 'h-p1,h-p2', 'non-Confirmed active work retains created-at order');
SELECT is((SELECT string_agg(x.label, ',' ORDER BY ord) FROM jsonb_array_elements(public.get_branch_admin_orders('completed',NULL,NULL,NULL,1)->'items') WITH ORDINALITY AS rows(item,ord) JOIN queue_188_orders x ON x.order_id=(rows.item->>'id')::uuid), 'h-c2,h-c1', 'Completed history remains recent-first');
RESET ROLE;

SELECT set_config('request.jwt.claims', jsonb_build_object('sub','00000000-0000-0000-0000-000000188099','role','authenticated')::text, true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_admin_orders(''confirmed'',NULL,NULL,NULL,1)', '42501', NULL, 'customer cannot read Branch Admin orders');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
