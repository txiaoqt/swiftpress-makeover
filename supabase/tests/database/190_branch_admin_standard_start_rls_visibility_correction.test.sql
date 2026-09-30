BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(38);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'application table count remains 40');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20260930090000'),1::bigint,'start visibility correction migration is applied once');
SELECT has_function('public','swiftpress_start_next_standard_order',ARRAY['uuid','text'],'shared Standard start engine exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure),'swiftpress_registered_order_owner','shared engine retains protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure),true,'shared engine remains SECURITY DEFINER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'shared engine retains exact safe search path');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_start_next_standard_order(uuid,text)','EXECUTE') AND NOT has_function_privilege('anon','public.swiftpress_start_next_standard_order(uuid,text)','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_start_next_standard_order(uuid,text)','EXECUTE'),'internal engine remains unavailable for direct client execution');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc p, pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) acl WHERE p.oid='public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),'PUBLIC has no direct engine EXECUTE grant');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='queue_entries' AND policyname='queue_entries_branch_admin_colored_fairness_select' AND permissive='RESTRICTIVE' AND cmd='SELECT' AND roles=ARRAY['swiftpress_registered_order_owner']::name[]),'historical restrictive Colored fairness policy remains');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.start_next_standard_colored_print_order(uuid)'::regprocedure),false,'Colored wrapper remains SECURITY INVOKER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.start_next_standard_colored_print_order(uuid)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'Colored wrapper retains safe search path');
SELECT ok(has_function_privilege('authenticated','public.start_next_standard_colored_print_order(uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.start_next_standard_colored_print_order(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.start_next_standard_colored_print_order(uuid)','EXECUTE'),'Colored wrapper remains authenticated-only');

CREATE TEMP TABLE queue_190_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_190_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_190_branches, queue_190_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_190_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Queue 190 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Queue 190 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO queue_190_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_190_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_190_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000190099';
  END IF;
  INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,
      service_code,order_type,status,paper_size,quantity,total_pages,
      subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
    VALUES(v_submission,v_branch,v_customer,v_guest,p_service,p_type,
      CASE WHEN p_type='registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      1,CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,10,'{}',now()-interval '1 hour');
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,
      guest_session_id,service_code,order_type,status,queue_lane,quantity,
      paper_size,total_pages,total_amount,customer_display_name_snapshot,
      service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,
      processing_started_at,ready_at)
    VALUES(v_order,'BA-190-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Queue 190 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO queue_190_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000190099','authenticated','authenticated','customer@queue-190.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-0000-0000-000000190099','Queue 190 Customer','customer',NULL,true);
SELECT pg_temp.queue_190_branch('A');
SELECT pg_temp.queue_190_branch('B');
SELECT pg_temp.queue_190_branch('C');

-- Four completed Walk-in starts precede the four active rows. The Colored
-- Walk-in at persisted 2 is effective Queue #1; the Registered row at 3
-- would collide with it if its removal were hidden by the legacy SELECT shim.
SELECT pg_temp.queue_190_order('A','a-h1','bw_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_190_order('A','a-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_190_order('A','a-h3','book_binding','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_190_order('A','a-h4','bw_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_190_order('A','a-r1','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_190_order('A','a-target','colored_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_190_order('A','a-r2','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.queue_190_order('A','a-w2','photo_print','walk_in','standard','confirmed',4);
SELECT pg_temp.queue_190_order('A','a-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',7);
SELECT pg_temp.queue_190_order('B','b-standard','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_190_order('C','c-target','colored_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_190_order('C','c-next','bw_print','registered','standard','confirmed',2);

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT is((SELECT count(*) FROM public.orders WHERE branch_id=(SELECT branch_id FROM queue_190_branches WHERE label='A') AND queue_lane='standard' AND processing_started_at IS NOT NULL AND order_type='walk_in'),4::bigint,'A has exactly four prior Standard Walk-in starts');
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_190_branches WHERE label='A'),true);
SELECT set_config('swiftpress.ba3_colored_start_fairness','off',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid,(SELECT order_id FROM queue_190_orders WHERE label='a-target'),'Colored Walk-in target is effective Queue one');
SELECT is((SELECT item->>'can_start_now' FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') item WHERE item->>'order_id'=(SELECT order_id::text FROM queue_190_orders WHERE label='a-target')),'true','target is startable before mutation');
SELECT lives_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM queue_190_orders WHERE label='a-target')),'Colored wrapper Start survives fifth Walk-in and position collision');
SELECT is(pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness',true),'off','wrapper fairness scope is restored after success');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid,(SELECT order_id FROM queue_190_orders WHERE label='a-r1'),'fifth Walk-in makes earliest Registered the mandatory next turn');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'can_start_now'),'true','mandatory Registered next turn is startable');
SELECT ok(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') item WHERE item->>'order_id'=(SELECT order_id::text FROM queue_190_orders WHERE label='a-w2')),'remaining Walk-in is visible after wrapper scope restoration');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-w2') AND removed_at IS NULL),1::bigint,'remaining Walk-in remains active after wrapper scope restoration');

SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM queue_190_orders WHERE label='a-target')),'processing','target is Processing');
SELECT ok((SELECT processing_started_at IS NOT NULL FROM public.orders WHERE id=(SELECT order_id FROM queue_190_orders WHERE label='a-target')),'target has processing start timestamp');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-target') AND removed_at IS NOT NULL AND removal_reason='processing_started'),1::bigint,'selected active queue row was removed');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-target')),2,'removed target retains its historical persisted position');
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE branch_id=(SELECT branch_id FROM queue_190_branches WHERE label='A') AND queue_lane='standard' AND removed_at IS NULL),ARRAY[1,2,3],'remaining active Standard positions are contiguous');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-r2')),2,'Registered row after target compacts safely into vacated position');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-target') AND from_status='confirmed' AND to_status='processing'),1::bigint,'exactly one expected target status transition is recorded');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-target')),1::bigint,'no extra target status transition is recorded');
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM queue_190_orders WHERE label='b-standard')),'confirmed','other branch order remains Confirmed');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='b-standard') AND removed_at IS NULL),1,'other branch queue position remains unchanged');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='a-tarp') AND removed_at IS NULL),7,'Tarpaulin lane position remains unchanged');

-- A test-only trigger suppresses the selected row's removal. A distinct error
-- on any position UPDATE proves the engine raises its row-count failure first.
CREATE FUNCTION pg_temp.queue_190_suppress_removal() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  IF NEW.position IS DISTINCT FROM OLD.position THEN
    RAISE EXCEPTION 'normalization entered after failed removal' USING ERRCODE='P1901';
  END IF;
  IF NEW.order_id=pg_catalog.current_setting('swiftpress.test190_block_order',true)::uuid
     AND NEW.removed_at IS DISTINCT FROM OLD.removed_at THEN
    RETURN NULL;
  END IF;
  RETURN NEW;
END;$f$;
CREATE TRIGGER queue_190_suppress_removal BEFORE UPDATE ON public.queue_entries
FOR EACH ROW EXECUTE FUNCTION pg_temp.queue_190_suppress_removal();
SELECT set_config('swiftpress.test190_block_order',(SELECT order_id::text FROM queue_190_orders WHERE label='c-target'),true);
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_190_branches WHERE label='C'),true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM queue_190_orders WHERE label='c-target')),'55000','SwiftPress Standard queue removal failed','zero-row selected queue removal fails closed before normalization');
SELECT is(pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness',true),'off','wrapper fairness scope is restored after failed removal');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM queue_190_orders WHERE label='c-target')),'confirmed','failed removal rolls back Processing');
SELECT ok((SELECT processing_started_at IS NULL FROM public.orders WHERE id=(SELECT order_id FROM queue_190_orders WHERE label='c-target')),'failed removal rolls back start timestamp');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM queue_190_orders WHERE label='c-target')),0::bigint,'failed removal rolls back status history');
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE branch_id=(SELECT branch_id FROM queue_190_branches WHERE label='C') AND queue_lane='standard' AND removed_at IS NULL),ARRAY[1,2],'failed removal leaves active positions unchanged');

SELECT * FROM finish();
ROLLBACK;
