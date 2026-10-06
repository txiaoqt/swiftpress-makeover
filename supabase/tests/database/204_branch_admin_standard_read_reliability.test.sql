BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(92);
SET LOCAL statement_timeout = '5s';
-- All fixtures and deliberate corruptions roll back. Historical tests remain unchanged.
SELECT ok(to_regprocedure('public.get_branch_standard_operations_workspace()') IS NOT NULL, 'get_branch_standard_operations_workspace() exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_standard_operations_workspace()'::regprocedure),'swiftpress_registered_order_owner','get_branch_standard_operations_workspace() protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_standard_operations_workspace()'::regprocedure),true,'get_branch_standard_operations_workspace() SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_standard_operations_workspace()'::regprocedure),'s','get_branch_standard_operations_workspace() STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_standard_operations_workspace()'::regprocedure),ARRAY['search_path=pg_catalog'],'get_branch_standard_operations_workspace() exact search path');
SELECT ok(has_function_privilege('authenticated','public.get_branch_standard_operations_workspace()','EXECUTE'),'get_branch_standard_operations_workspace() authenticated execution');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_standard_operations_workspace()','EXECUTE'),'get_branch_standard_operations_workspace() anon denied');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_standard_operations_workspace()','EXECUTE'),'get_branch_standard_operations_workspace() service_role denied');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p,aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_branch_standard_operations_workspace()'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'get_branch_standard_operations_workspace() PUBLIC denied');
SELECT ok(to_regprocedure('public.get_branch_admin_dashboard()') IS NOT NULL, 'get_branch_admin_dashboard() exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_dashboard()'::regprocedure),'swiftpress_registered_order_owner','get_branch_admin_dashboard() protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_admin_dashboard()'::regprocedure),true,'get_branch_admin_dashboard() SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_admin_dashboard()'::regprocedure),'s','get_branch_admin_dashboard() STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_admin_dashboard()'::regprocedure),ARRAY['search_path=pg_catalog'],'get_branch_admin_dashboard() exact search path');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_dashboard()','EXECUTE'),'get_branch_admin_dashboard() authenticated execution');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_dashboard()','EXECUTE'),'get_branch_admin_dashboard() anon denied');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_dashboard()','EXECUTE'),'get_branch_admin_dashboard() service_role denied');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p,aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_branch_admin_dashboard()'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'get_branch_admin_dashboard() PUBLIC denied');
SELECT ok(to_regprocedure('public.get_branch_admin_orders(text,text,text,text,integer)') IS NOT NULL, 'get_branch_admin_orders(text,text,text,text,integer) exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure),'swiftpress_registered_order_owner','get_branch_admin_orders(text,text,text,text,integer) protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure),true,'get_branch_admin_orders(text,text,text,text,integer) SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure),'s','get_branch_admin_orders(text,text,text,text,integer) STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure),ARRAY['search_path=pg_catalog'],'get_branch_admin_orders(text,text,text,text,integer) exact search path');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_orders(text,text,text,text,integer)','EXECUTE'),'get_branch_admin_orders(text,text,text,text,integer) authenticated execution');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_orders(text,text,text,text,integer)','EXECUTE'),'get_branch_admin_orders(text,text,text,text,integer) anon denied');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_orders(text,text,text,text,integer)','EXECUTE'),'get_branch_admin_orders(text,text,text,text,integer) service_role denied');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p,aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_branch_admin_orders(text,text,text,text,integer)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'get_branch_admin_orders(text,text,text,text,integer) PUBLIC denied');
SELECT ok(to_regprocedure('public.get_branch_admin_order_detail(uuid)') IS NOT NULL, 'get_branch_admin_order_detail(uuid) exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),'swiftpress_registered_order_owner','get_branch_admin_order_detail(uuid) protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),true,'get_branch_admin_order_detail(uuid) SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),'s','get_branch_admin_order_detail(uuid) STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_admin_order_detail(uuid)'::regprocedure),ARRAY['search_path=pg_catalog'],'get_branch_admin_order_detail(uuid) exact search path');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'get_branch_admin_order_detail(uuid) authenticated execution');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'get_branch_admin_order_detail(uuid) anon denied');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_order_detail(uuid)','EXECUTE'),'get_branch_admin_order_detail(uuid) service_role denied');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p,aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_branch_admin_order_detail(uuid)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'get_branch_admin_order_detail(uuid) PUBLIC denied');
CREATE TEMP TABLE queue_204_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_204_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_204_branches, queue_204_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_204_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id, name, address, is_active, standard_processing_capacity)
    VALUES(v_branch, 'Queue 204 ' || p_label, 'Test Address', true, 1);
  INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES(v_admin, 'authenticated', 'authenticated', p_label || '@queue-204.invalid', '', now(), '{}', '{}', now(), now());
  INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
    VALUES(v_admin, 'Queue 204 Admin ' || p_label, 'branch_admin', v_branch, true);
  INSERT INTO queue_204_branches VALUES(p_label, v_branch, v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_204_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_204_branches WHERE label = p_branch;
  IF p_type = 'walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id, branch_id, access_token_hash, status, submission_expires_at)
      VALUES(v_guest, v_branch, 'queue-204-' || p_label, 'open', now() + interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000204099';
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
      service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at, processing_started_at, ready_at, completed_at)
    VALUES(v_order, 'BA-204-' || p_label, v_submission, v_branch, v_customer,
      v_guest, p_service, p_type, p_status, p_lane, 1,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 'Queue 204 Customer', p_service,
      CASE WHEN p_service = 'bw_print' THEN '{"version":4,"service_code":"bw_print","algorithm_version":"bw-printable-visual-v8","copies":1,"total_pages_per_copy":1,"printable_pages_per_copy":99,"blank_pages_skipped_per_copy":99,"files":[{}],"page_analyses":[{"file_id":"synthetic","page_number":1,"black_coverage_pct":10,"tier_code":"bw_minimum","analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false}}],"finishing_items":[{"finishing_code":"staple","quantity":1}]}'::jsonb
      WHEN p_service = 'colored_print' THEN '{"source_pages_per_copy":1,"printable_pages_per_copy":1,"blank_pages_skipped_per_copy":0,"finishing_items":[{"finishing_code":"staple","quantity":1}]}'::jsonb
      WHEN p_service = 'photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30},"finishing_items":[]}'::jsonb
      ELSE '{"finishing_items":[]}'::jsonb END,
      now() - interval '1 hour', CASE WHEN p_status <> 'pending' THEN now() - interval '59 minutes' END, p_started,
      CASE WHEN p_status IN ('ready_for_claiming','completed') THEN p_started + interval '1 second' END,
      CASE WHEN p_status = 'completed' THEN p_started + interval '2 seconds' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
      VALUES(v_order, v_branch, p_lane, p_position, now() - interval '59 minutes');
  END IF;
  INSERT INTO queue_204_orders VALUES(p_label, v_order, v_branch);
  RETURN v_order;
END;$f$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000204099','authenticated','authenticated','customer@queue-204.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-0000-0000-000000204099','Queue 204 Customer','customer',NULL,true);
SELECT pg_temp.queue_204_branch(x) FROM unnest(ARRAY['A','B','five','full']) x;
SELECT pg_temp.queue_204_order('A','a-bw','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_204_order('A','a-color','colored_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_204_order('A','a-book','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.queue_204_order('A','a-photo','photo_print','walk_in','standard','confirmed',4);
SELECT pg_temp.queue_204_order('A','a-processing','photo_print','registered','standard','processing',NULL,now()-interval '2 minutes');
SELECT pg_temp.queue_204_order('A','a-ready','colored_print','registered','standard','ready_for_claiming',NULL,now()-interval '3 minutes');
SELECT pg_temp.queue_204_order('A','a-pending','book_binding','walk_in','standard','pending',NULL);
SELECT pg_temp.queue_204_order('A','a-completed','book_binding','registered','standard','completed',NULL,now()-interval '4 minutes');
SELECT pg_temp.queue_204_order('A','a-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',1);
SELECT pg_temp.queue_204_order('A','a-mixed-'||i,(ARRAY['bw_print','colored_print','book_binding','photo_print'])[1+(i%4)],
  CASE WHEN i%3=0 THEN 'walk_in'::public.order_type ELSE 'registered'::public.order_type END,'standard','confirmed',4+i) FROM generate_series(1,18) i;
SELECT pg_temp.queue_204_order('B','b-photo','photo_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_204_order('five','five-history-'||i,'photo_print','walk_in','standard','completed',NULL,now()-make_interval(mins=>i)) FROM generate_series(1,5) i;
SELECT pg_temp.queue_204_order('five','five-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_204_order('five','five-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_204_order('full','full-p','photo_print','registered','standard','processing',NULL,now()-interval '2 minutes');
SELECT pg_temp.queue_204_order('full','full-w','photo_print','walk_in','standard','confirmed',1);
UPDATE public.orders SET created_at=now()-interval '2 minutes',confirmed_at=now()-interval '1 minute' WHERE id=(SELECT order_id FROM queue_204_orders WHERE label='a-bw');
INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,earliest_ready_at,latest_ready_at)
SELECT order_id,branch_id,'standard','queue_based','available','2026-10-07 01:00:00+00','2026-10-07 01:00:00+00' FROM queue_204_orders WHERE label='a-bw';
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
CREATE FUNCTION pg_temp.state_204() RETURNS jsonb LANGUAGE sql STABLE AS $s$
SELECT jsonb_build_object(
'orders',(SELECT md5(string_agg(to_jsonb(x)::text,',' ORDER BY id)) FROM public.orders x),
'queue',(SELECT md5(string_agg(to_jsonb(x)::text,',' ORDER BY id)) FROM public.queue_entries x),
'history',(SELECT md5(string_agg(to_jsonb(x)::text,',' ORDER BY id)) FROM public.order_status_history x),
'estimates',(SELECT md5(string_agg(to_jsonb(x)::text,',' ORDER BY order_id)) FROM public.order_estimates x),
'payments',(SELECT md5(string_agg(to_jsonb(x)::text,',' ORDER BY id)) FROM public.payments x));$s$;
CREATE TEMP TABLE before_204 AS SELECT pg_temp.state_204() AS state;
CREATE TEMP TABLE result_204(workspace jsonb, dashboard jsonb, orders jsonb, detail jsonb);
GRANT SELECT,INSERT,UPDATE ON result_204 TO authenticated;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT lives_ok('SELECT public.get_branch_standard_operations_workspace()','24 mixed active orders complete under five-second timeout');
INSERT INTO result_204(workspace) SELECT public.get_branch_standard_operations_workspace();
UPDATE result_204 SET dashboard=public.get_branch_admin_dashboard();
UPDATE result_204 SET orders=public.get_branch_admin_orders('confirmed');
UPDATE result_204 SET detail=public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-bw'));
SELECT is((SELECT workspace->>'contract_version' FROM result_204),'1','workspace contract v1');
SELECT is((SELECT workspace->'schedule' FROM result_204),public.get_branch_standard_queue_schedule(),'workspace embeds exact authoritative schedule');
SELECT is((SELECT jsonb_array_length(workspace->'orders') FROM result_204),24,'all 24 active Standard orders returned without cap');
SELECT is((SELECT jsonb_array_length(workspace->'schedule'->'items') FROM result_204),22,'exactly 22 Confirmed schedule items');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o LEFT JOIN queue_204_orders f ON f.order_id=(o->>'id')::uuid WHERE f.branch_id<>(SELECT branch_id FROM queue_204_branches WHERE label='A')),'A cannot see B workspace');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'status' NOT IN ('confirmed','processing','ready_for_claiming') OR o->>'service_code'='tarpaulin_printing'),'pending completed Tarpaulin excluded');
SELECT is((SELECT count(DISTINCT o->>'id') FROM result_204,jsonb_array_elements(workspace->'orders') o),24::bigint,'all workspace IDs unique');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'status'='confirmed' AND o->'standard_queue' IS DISTINCT FROM (SELECT s FROM jsonb_array_elements(workspace->'schedule'->'items') s WHERE s->>'order_id'=o->>'id')),'Confirmed membership matches embedded items exactly');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'schedule'->'items') s WHERE (SELECT count(*) FROM jsonb_array_elements(workspace->'orders') o WHERE o->>'id'=s->>'order_id' AND o->>'status'='confirmed')<>1),'each schedule item has one Confirmed order');
SELECT is((SELECT array_agg((s->>'effective_position')::integer ORDER BY (s->>'effective_position')::integer) FROM result_204,jsonb_array_elements(workspace->'schedule'->'items') s),ARRAY(SELECT generate_series(1,22)),'effective positions contiguous');
SELECT is((SELECT workspace->'schedule'->'items'->0->>'order_id' FROM result_204),(SELECT order_id::text FROM queue_204_orders WHERE label='a-color'),'earliest Walk-in precedes Registered');
SELECT is((SELECT workspace->'schedule'->'items'->1->>'order_id' FROM result_204),(SELECT order_id::text FROM queue_204_orders WHERE label='a-photo'),'Walk-in FIFO retained');
SELECT is((SELECT workspace->'schedule'->'items'->5->>'order_id' FROM result_204),(SELECT order_id::text FROM queue_204_orders WHERE label='a-bw'),'five-Walk-in sequence gives earliest Registered next turn');
SELECT is((SELECT workspace->'schedule'->'items'->6->>'order_type' FROM result_204),'walk_in','Walk-in preference resumes after Registered turn');
SELECT is((SELECT (workspace->'schedule'->>'capacity')::integer FROM result_204),1,'capacity unchanged');
SELECT is((SELECT (workspace->'schedule'->>'in_use')::integer FROM result_204),1,'processing count authoritative');
SELECT is((SELECT (workspace->'schedule'->>'available_slots')::integer FROM result_204),0,'capacity math retained');
SELECT is((SELECT workspace->'schedule'->'items'->0->>'start_block_reason' FROM result_204),'capacity_full','capacity prevents immediate start');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'status'<>'confirmed' AND (o->'position'<>'null'::jsonb OR o->'standard_queue'<>'null'::jsonb)),'nonwaiting work has no active position or item');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE ARRAY(SELECT jsonb_object_keys(o) ORDER BY 1) IS DISTINCT FROM ARRAY(SELECT unnest(ARRAY['id','order_reference','customer_name','order_type','service_code','status','quantity','total_pages','printable_pages','blank_pages','paper_size','paper_stock_display_name','position','earliest_ready_at','created_at','finishing_items','standard_queue']) ORDER BY 1)),'every order has exactly the 17 approved keys, excluding payment files history analyses claims storage and secrets');
SELECT is((SELECT (o->>'printable_pages')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-bw'),1,'B&W trusted helper overrides unchecked snapshot scalar 99');
SELECT is((SELECT (o->>'blank_pages')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-bw'),0,'B&W blank semantics validated');
SELECT is((SELECT (o->>'printable_pages')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-color'),1,'Colored trusted locked scalar retained');
SELECT is((SELECT (o->>'blank_pages')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-color'),0,'Colored blank scalar retained');
SELECT is((SELECT (o->>'total_pages')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-book'),1,'Book Binding persisted workload');
SELECT is((SELECT (o->>'quantity')::integer FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-photo'),1,'Photo persisted quantity');
SELECT is((SELECT o->'finishing_items' FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-bw'),'[{"finishing_code":"staple","quantity":1}]'::jsonb,'locked finishing array retained');
SELECT is((SELECT (o->>'earliest_ready_at')::timestamptz FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->>'order_reference'='BA-204-a-bw'),'2026-10-07 01:00:00+00'::timestamptz,'persisted estimate retained');
SELECT ok(EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(workspace->'orders') o WHERE o->'earliest_ready_at'='null'::jsonb),'absent estimates stay null');
SELECT is((SELECT dashboard->>'standard_queue_contract_version' FROM result_204),'1','Dashboard v1');
SELECT is((SELECT dashboard->'standard_queue' FROM result_204),public.get_branch_standard_queue_schedule(),'Dashboard embeds authoritative schedule');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(dashboard->'recent_active_orders') o WHERE o->>'status'='confirmed' AND o->>'queue_lane'='standard' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(dashboard->'standard_queue'->'items') s WHERE s->>'order_id'=o->>'id')),'Dashboard recent waiting summaries reconcile');
SELECT is((SELECT orders->>'standard_queue_contract_version' FROM result_204),'1','Orders v1');
SELECT ok(NOT EXISTS(SELECT 1 FROM result_204,jsonb_array_elements(orders->'items') o WHERE o->>'queue_lane'='standard' AND o->'queue_position' IS DISTINCT FROM (SELECT s->'effective_position' FROM jsonb_array_elements(workspace->'schedule'->'items') s WHERE s->>'order_id'=o->>'id')),'Orders effective position derived within same read');
SELECT is((SELECT (orders->>'page_size')::integer FROM result_204),25,'Orders page size unchanged');
SELECT is((SELECT detail->>'standard_queue_contract_version' FROM result_204),'1','Detail v1');
SELECT is((SELECT detail->'standard_queue' FROM result_204),(SELECT s FROM result_204,jsonb_array_elements(workspace->'schedule'->'items') s WHERE s->>'order_id'=(SELECT order_id::text FROM queue_204_orders WHERE label='a-bw')),'Detail matching embedded queue item');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-processing'))->'standard_queue'='null'::jsonb,'Processing Detail null queue');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-ready'))->'standard_queue'='null'::jsonb,'Ready Detail null queue');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-tarp'))->'standard_queue'='null'::jsonb,'Tarpaulin Detail null Standard queue');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-pending'))->'standard_queue'='null'::jsonb,'Pending Detail null queue');
SELECT ok(public.get_branch_admin_order_detail((SELECT order_id FROM queue_204_orders WHERE label='a-completed'))->'standard_queue'='null'::jsonb,'Completed Detail null queue');
SELECT throws_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM queue_204_orders WHERE label='b-photo')),'P0002',NULL,'wrong branch Detail unavailable');
RESET ROLE;
SELECT is(pg_temp.state_204(),(SELECT state FROM before_204),'all reads preserve statuses queue positions history estimates and payments');
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='B'),true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_branch_standard_operations_workspace()->'orders'),1,'B sees only its one order');
SELECT is(public.get_branch_standard_operations_workspace()->'orders'->0->>'id',(SELECT order_id::text FROM queue_204_orders WHERE label='b-photo'),'B cannot see A workspace');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='five'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_operations_workspace()->'schedule'->'items'->0->>'order_id',(SELECT order_id::text FROM queue_204_orders WHERE label='five-r'),'historical five-Walk-in streak gives Registered next turn');
SELECT is(public.get_branch_standard_operations_workspace()->'schedule'->'items'->1->>'order_id',(SELECT order_id::text FROM queue_204_orders WHERE label='five-w'),'Walk-in resumes after historical fairness turn');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub','00000000-0000-0000-0000-000000204099','role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_operations_workspace()','42501',NULL,'customer cannot use workspace');
RESET ROLE;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE id=(SELECT admin_id FROM queue_204_branches WHERE label='B');
ALTER TABLE public.profiles ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='B'),true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_operations_workspace()','42501',NULL,'inactive profile rejected');
RESET ROLE;
ALTER TABLE public.branches DISABLE TRIGGER USER;
UPDATE public.branches SET is_active=false WHERE id=(SELECT branch_id FROM queue_204_branches WHERE label='full');
ALTER TABLE public.branches ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='full'),true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_operations_workspace()','42501',NULL,'inactive assigned branch rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_204_branches WHERE label='A'),true);
-- A missing active mapping is real corruption. Every coherent reader must fail closed.
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
UPDATE public.queue_entries SET removed_at=now(),removal_reason='test corruption' WHERE order_id=(SELECT order_id FROM queue_204_orders WHERE label='a-bw');
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_operations_workspace()','22023',NULL,'workspace rejects missing same-snapshot Confirmed membership');
SELECT throws_ok('SELECT public.get_branch_admin_orders(''confirmed'')','22023',NULL,'Orders rejects missing mapping before pagination');
SELECT throws_ok('SELECT public.get_branch_admin_dashboard()','22023',NULL,'Dashboard rejects missing recent mapping');
SELECT throws_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM queue_204_orders WHERE label='a-bw')),'22023',NULL,'Detail rejects missing mapping');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
