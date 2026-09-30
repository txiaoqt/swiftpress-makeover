BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(35);
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'application table count remains 40');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20260930080000'),1::bigint,'detail correction migration applied once');
SELECT has_function('public','get_branch_admin_order_detail',ARRAY['uuid'],'detail function exists');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),'s','detail remains STABLE');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),true,'detail remains SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),'search_path=pg_catalog','detail fixes search path');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),'swiftpress_registered_order_owner','detail retains protected owner');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'authenticated can execute detail');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'anon cannot execute detail');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'service role cannot execute detail');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc p, pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) acl WHERE p.oid='public.get_branch_admin_order_detail(uuid)'::regprocedure AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),'PUBLIC cannot execute detail');

CREATE TEMP TABLE queue_189_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_189_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_189_branches, queue_189_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_189_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id, name, address, is_active)
    VALUES(v_branch, 'Queue 189 ' || p_label, 'Test Address', true);
  INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES(v_admin, 'authenticated', 'authenticated', p_label || '@queue-189.invalid', '', now(), '{}', '{}', now(), now());
  INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
    VALUES(v_admin, 'Queue 189 Admin ' || p_label, 'branch_admin', v_branch, true);
  INSERT INTO queue_189_branches VALUES(p_label, v_branch, v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_189_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_189_branches WHERE label = p_branch;
  IF p_type = 'walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id, branch_id, access_token_hash, status, submission_expires_at)
      VALUES(v_guest, v_branch, 'queue-189-' || p_label, 'open', now() + interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000189099';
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
    VALUES(v_order, 'BA-189-' || p_label, v_submission, v_branch, v_customer,
      v_guest, p_service, p_type, p_status, p_lane, 1,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 'Queue 189 Customer', p_service,
      CASE WHEN p_service = 'photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,
      now() - interval '1 hour', now() - interval '59 minutes', p_started,
      CASE WHEN p_status = 'ready_for_claiming' THEN p_started + interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
      VALUES(v_order, v_branch, p_lane, p_position, now() - interval '59 minutes');
  END IF;
  INSERT INTO queue_189_orders VALUES(p_label, v_order, v_branch);
  RETURN v_order;
END;$f$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000189099','authenticated','authenticated','customer@queue-189.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-0000-0000-000000189099','Queue 189 Customer','customer',NULL,true);
SELECT pg_temp.queue_189_branch('A');
SELECT pg_temp.queue_189_branch('B');
SELECT pg_temp.queue_189_order('A','a-registered','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_189_order('A','a-walk-in','colored_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_189_order('A','a-tarpaulin','tarpaulin_printing','registered','tarpaulin','confirmed',7);
SELECT pg_temp.queue_189_order('A','a-processing','photo_print','registered','standard','processing',NULL,now()-interval '2 minutes');
SELECT pg_temp.queue_189_order('B','b-walk-in','photo_print','walk_in','standard','confirmed',1);

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_189_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-walk-in'))->>'branch_name','Queue 189 A','A admin receives A branch detail');
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-walk-in'))->>'queue_lane','standard','A walk-in detail has canonical Standard lane');
SELECT is((public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-walk-in'))->>'queue_position')::integer,2,'A walk-in detail has persisted position two');
SELECT is((public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-registered'))->>'queue_position')::integer,1,'A registered detail has persisted position one');
SELECT is((SELECT item->>'order_id' FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') item WHERE (item->>'effective_position')::integer=1),(SELECT order_id::text FROM queue_189_orders WHERE label='a-walk-in'),'A walk-in is effective Queue one despite persisted position two');
SELECT is((SELECT item->>'can_start_now' FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') item WHERE item->>'order_id'=(SELECT order_id::text FROM queue_189_orders WHERE label='a-walk-in')),'true','effective Queue one may start with capacity');
SELECT is((SELECT item->>'start_block_reason' FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') item WHERE item->>'order_id'=(SELECT order_id::text FROM queue_189_orders WHERE label='a-registered')),'waiting_turn','later registered order waits its turn');
SELECT is(jsonb_array_length(public.get_branch_standard_queue_schedule()->'items'),2,'A schedule contains only A Standard orders');
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-tarpaulin'))->>'queue_lane','tarpaulin','Tarpaulin canonical lane is retained');
SELECT is((public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-tarpaulin'))->>'queue_position')::integer,7,'Tarpaulin independent active position is returned');
SELECT ok(NOT (public.get_branch_standard_queue_schedule()->'items') @> jsonb_build_array(jsonb_build_object('order_id',(SELECT order_id FROM queue_189_orders WHERE label='a-tarpaulin'))),'Tarpaulin excluded from Standard schedule');
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-processing'))->>'queue_lane','standard','inactive Standard order retains canonical lane');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-processing'))->'queue_position'='null'::jsonb,'inactive Standard order has null queue position');
SELECT throws_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM queue_189_orders WHERE label='b-walk-in')),'P0002',NULL,'A cannot read B detail');
SELECT ok(NOT (public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='a-walk-in')) ?| ARRAY['claim_token','claim_pin','access_token_hash','storage_object_path','secret_key']),'detail omits protected secret fields');
RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_189_branches WHERE label='B'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='b-walk-in'))->>'branch_name','Queue 189 B','B admin receives B branch detail');
SELECT is(public.get_branch_admin_order_detail((SELECT order_id FROM queue_189_orders WHERE label='b-walk-in'))->>'queue_lane','standard','B admin reads B Standard detail');
SELECT is(jsonb_array_length(public.get_branch_standard_queue_schedule()->'items'),1,'B schedule contains only B Standard order');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id'),(SELECT order_id::text FROM queue_189_orders WHERE label='b-walk-in'),'B effective Queue one belongs to B');
SELECT throws_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM queue_189_orders WHERE label='a-walk-in')),'P0002',NULL,'B cannot read A detail');
RESET ROLE;

SELECT set_config('request.jwt.claims',jsonb_build_object('sub','00000000-0000-0000-0000-000000189099','role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM queue_189_orders WHERE label='a-walk-in')),'42501',NULL,'customer cannot read Branch Admin detail');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id IN (SELECT order_id FROM queue_189_orders)),4::bigint,'detail reads have not changed queue row count');
SELECT is((SELECT string_agg(label || ':' || status::text, ',' ORDER BY label) FROM queue_189_orders fixture JOIN public.orders o ON o.id=fixture.order_id),'a-processing:processing,a-registered:confirmed,a-tarpaulin:confirmed,a-walk-in:confirmed,b-walk-in:confirmed','detail reads preserve order statuses');
SELECT is((SELECT string_agg(fixture.label || ':' || q.position::text, ',' ORDER BY fixture.label) FROM queue_189_orders fixture JOIN public.queue_entries q ON q.order_id=fixture.order_id WHERE q.removed_at IS NULL),'a-registered:1,a-tarpaulin:7,a-walk-in:2,b-walk-in:1','detail reads preserve active lane positions');
SELECT * FROM finish();
ROLLBACK;
