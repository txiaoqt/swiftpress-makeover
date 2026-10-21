BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT no_plan();

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'capacity follow-up coexists with two MR04 transfer tables');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20260915012000'),1::bigint,'capacity follow-up migration is applied exactly once');
SELECT has_column('public','branches','standard_processing_capacity','branches exposes Standard capacity');
SELECT col_type_is('public','branches','standard_processing_capacity','smallint','Standard capacity uses smallint');
SELECT col_not_null('public','branches','standard_processing_capacity','Standard capacity is required');
SELECT col_default_is('public','branches','standard_processing_capacity','3','Standard capacity defaults to three');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.branches'::regclass AND conname='branches_standard_processing_capacity_check' AND pg_get_constraintdef(oid) LIKE '%standard_processing_capacity >= 1%'),'Standard capacity enforces a minimum of one');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branches WHERE standard_processing_capacity<>3),'all pre-existing branches received capacity three');
SELECT has_function('public','get_branch_standard_processing_capacity',ARRAY[]::text[],'branch-safe capacity projection exists');
SELECT ok(has_function_privilege('authenticated','public.get_branch_standard_processing_capacity()','EXECUTE') AND NOT has_function_privilege('anon','public.get_branch_standard_processing_capacity()','EXECUTE'),'capacity projection is authenticated-only');
SELECT ok(pg_get_functiondef('public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure) LIKE '%pg_advisory_xact_lock%' AND pg_get_functiondef('public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure) LIKE '%v_processing >= v_capacity%','shared Standard start checks capacity while holding the branch advisory lock');
SELECT ok(pg_get_functiondef('public.swiftpress_recalculate_standard_estimates_at(uuid,timestamp with time zone)'::regprocedure) LIKE '%unnest(v_slots)%' AND pg_get_functiondef('public.swiftpress_recalculate_standard_estimates_at(uuid,timestamp with time zone)'::regprocedure) LIKE '%standard_processing_capacity%','ETC recalculation uses capacity-recorded virtual slots');

CREATE TEMP TABLE ba_followup_branches(label text PRIMARY KEY, branch_id uuid, admin_id uuid);
CREATE TEMP TABLE ba_followup_orders(label text PRIMARY KEY, order_id uuid, branch_id uuid);
CREATE TEMP TABLE ba_followup_durations(label text PRIMARY KEY, duration integer);
GRANT SELECT ON ba_followup_branches,ba_followup_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.add_followup_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE b uuid:=gen_random_uuid(); a uuid:=gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active) VALUES(b,'Capacity '||p_label,'Test Address',true);
  UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id=b;
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(a,'authenticated','authenticated',p_label||'@ba-followup.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(a,'Capacity Admin '||p_label,'branch_admin',b,true);
  INSERT INTO ba_followup_branches VALUES(p_label,b,a);
END;$f$;

CREATE FUNCTION pg_temp.add_followup_order(
  p_branch text,p_label text,p_service text,p_lane public.queue_lane,
  p_status public.order_status,p_position integer,p_created timestamptz
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  b ba_followup_branches%ROWTYPE;
  s uuid:=gen_random_uuid();
  o uuid:=gen_random_uuid();
  g uuid;
  c uuid;
  v_type public.order_type:=CASE WHEN p_service='tarpaulin_printing' THEN 'registered'::public.order_type ELSE 'walk_in'::public.order_type END;
BEGIN
  SELECT * INTO b FROM ba_followup_branches WHERE label=p_branch;
  IF v_type='registered' THEN
    SELECT id INTO c FROM public.profiles WHERE full_name='BA 159 Customer';
  ELSE
    g:=gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(g,b.branch_id,'followup-'||p_label,'open',now()+interval '1 hour');
  END IF;
  INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
    VALUES(s,b.branch_id,c,g,p_service,v_type,CASE WHEN v_type='registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,
      CASE WHEN p_service IN('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      1,CASE WHEN p_service IN('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,10,10,'{}',p_created);
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at)
    VALUES(o,'BA-159-'||p_label,s,b.branch_id,c,g,p_service,v_type,p_status,p_lane,1,
      CASE WHEN p_service IN('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,10,CASE WHEN v_type='registered' THEN 'BA 159 Customer' ELSE 'Walk-in' END,
      CASE p_service WHEN 'photo_print' THEN 'Photo Print' WHEN 'tarpaulin_printing' THEN 'Tarpaulin Printing' ELSE 'B&W Print' END,
      CASE WHEN p_service='photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,
      p_created,p_created+interval '1 minute',CASE WHEN p_status='processing' THEN p_created+interval '2 minutes' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(o,b.branch_id,p_lane,p_position,p_created+interval '1 minute');
  END IF;
  INSERT INTO ba_followup_orders VALUES(p_label,o,b.branch_id);
  RETURN o;
END;$f$;

SELECT pg_temp.add_followup_branch('A');
SELECT pg_temp.add_followup_branch('B');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000159099','authenticated','authenticated','customer@ba-159.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-0000-0000-000000159099','BA 159 Customer','customer',NULL,true);
UPDATE public.branches SET standard_processing_capacity=1 WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='B');

SELECT pg_temp.add_followup_order('A','std-1','photo_print','standard','confirmed',1,now()-interval '40 minutes');
SELECT pg_temp.add_followup_order('A','tarp-earlier','tarpaulin_printing','tarpaulin','confirmed',1,now()-interval '50 minutes');
SELECT pg_temp.add_followup_order('A','std-2','photo_print','standard','confirmed',2,now()-interval '30 minutes');
SELECT pg_temp.add_followup_order('A','std-3','photo_print','standard','confirmed',3,now()-interval '20 minutes');
SELECT pg_temp.add_followup_order('A','std-4','photo_print','standard','confirmed',4,now()-interval '10 minutes');
SELECT pg_temp.add_followup_order('A','tarp-processing','tarpaulin_printing','tarpaulin','processing',NULL,now()-interval '60 minutes');
SELECT pg_temp.add_followup_order('B','other-branch','photo_print','standard','confirmed',1,now()-interval '2 hours');
SELECT pg_temp.add_followup_order('B','paused-order','photo_print','standard','confirmed',2,now()-interval '1 hour');

INSERT INTO ba_followup_durations
SELECT label,30
FROM ba_followup_orders WHERE label LIKE 'std-%';

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT is((SELECT standard_processing_capacity FROM public.branches WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='A')),3::smallint,'branch A retains default capacity three');
SELECT is((SELECT standard_processing_capacity FROM public.branches WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='B')),1::smallint,'branch B capacity is independent');
SELECT throws_ok(format('UPDATE public.branches SET standard_processing_capacity=0 WHERE id=%L',(SELECT branch_id FROM ba_followup_branches WHERE label='B')),'23514',NULL,'capacity below one is rejected');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba_followup_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_processing_capacity()->>'capacity')::integer,3,'capacity projection returns assigned branch capacity');
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,0,'Processing Tarpaulin does not consume Standard capacity');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'->0->>'order_reference'),'BA-159-std-1','Confirmed Orders place the Standard lane first in authoritative effective queue order');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'->1->>'order_reference'),'BA-159-std-2','Confirmed Standard rows preserve effective queue order');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'->1->>'queue_lane'),'standard','Orders projection exposes current Standard lane');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items'->1->>'queue_position')::integer,2,'Second Standard row exposes effective Standard Queue position 2');
SELECT ok(NOT (public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') @> '[{"order_reference":"BA-159-other-branch"}]'::jsonb,'Orders projection hides another branch');
RESET ROLE;

UPDATE public.branches SET standard_processing_capacity=2 WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='A');
UPDATE public.branches SET standard_processing_capacity=3 WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='A');
SELECT is((SELECT count(*) FROM public.order_estimates e JOIN ba_followup_orders x ON x.order_id=e.order_id WHERE x.label LIKE 'std-%' AND e.calculation_snapshot->>'standard_processing_capacity'='3'),4::bigint,'all queued estimates record capacity three');
SELECT is((SELECT count(*) FROM public.order_estimates e JOIN ba_followup_orders x ON x.order_id=e.order_id WHERE x.label IN('std-1','std-2','std-3') AND e.queue_wait_seconds=0),3::bigint,'first three queued jobs occupy immediately available virtual slots');
SELECT ok((SELECT queue_wait_seconds BETWEEN 25 AND 35 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='std-4')),'fourth queued job waits for the earliest virtual slot');
SELECT ok((SELECT queue_wait_seconds<60 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='std-4')),'fourth wait is not a serial cumulative approximation');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba_followup_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-1')),'first Standard job starts');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-2')),'second Standard job starts while first is active');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-3')),'third Standard job starts while two are active');
SELECT throws_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-4')),'55000',NULL,'fourth Standard start is rejected at capacity');
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,3,'exactly three Standard slots are in use');
SELECT is((SELECT item->>'queue_lane' FROM jsonb_array_elements(public.get_branch_admin_orders('processing',NULL,NULL,NULL,1)->'items') AS item WHERE item->>'order_reference'='BA-159-std-1'),'standard','Processing Standard order retains its authoritative lane after queue-entry removal');
SELECT is((SELECT item->>'queue_position' FROM jsonb_array_elements(public.get_branch_admin_orders('processing',NULL,NULL,NULL,1)->'items') AS item WHERE item->>'order_reference'='BA-159-std-1'),NULL,'Processing Standard order has no fabricated queue position after queue-entry removal');
SELECT is((SELECT item->>'queue_lane' FROM jsonb_array_elements(public.get_branch_admin_dashboard()->'recent_active_orders') AS item WHERE item->>'order_reference'='BA-159-std-1'),'standard','Dashboard Processing Standard order retains its authoritative lane after queue-entry removal');
SELECT is((SELECT item->>'queue_position' FROM jsonb_array_elements(public.get_branch_admin_dashboard()->'recent_active_orders') AS item WHERE item->>'order_reference'='BA-159-std-1'),NULL,'Dashboard Processing Standard order has no fabricated queue position after queue-entry removal');
SELECT throws_ok('SELECT public.start_next_tarpaulin_order(gen_random_uuid())','55000','Tarpaulin lane already has a Processing order','second Tarpaulin is blocked while the first is Processing');
RESET ROLE;

SELECT is((SELECT count(*) FROM public.orders o JOIN ba_followup_orders x ON x.order_id=o.id WHERE x.label IN('std-1','std-2','std-3') AND o.status='processing'),3::bigint,'three Standard jobs are concurrently Processing');
SELECT is((SELECT count(DISTINCT (e.calculation_snapshot->>'virtual_slot')::integer) FROM public.order_estimates e JOIN ba_followup_orders x ON x.order_id=e.order_id WHERE x.label IN('std-1','std-2','std-3')),3::bigint,'active Standard jobs occupy three virtual slots');
SELECT ok((SELECT queue_wait_seconds BETWEEN 20 AND 35 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='std-4')),'waiting fourth job follows earliest active slot availability');
SELECT is((SELECT count(*) FROM ba_followup_durations d JOIN ba_followup_orders x USING(label) JOIN public.order_estimates e ON e.order_id=x.order_id WHERE d.duration=e.job_duration_seconds),4::bigint,'capacity scheduling leaves every frozen job duration unchanged');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.order_estimates e WHERE e.order_id=(SELECT order_id FROM ba_followup_orders WHERE label='std-4') AND e.calculation_snapshot::text LIKE '%tarpaulin%'),'Tarpaulin duration is absent from Standard calculation evidence');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba_followup_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.mark_photo_print_order_ready(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-1')),'Ready transition releases one Standard slot');
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,2,'capacity projection reflects released slot');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba_followup_orders WHERE label='std-4')),'next eligible queued job starts after slot release');
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,3,'three Standard slots are full again');
SELECT is((public.get_branch_admin_reports(current_date,current_date)->'order_operations'->'current_status_counts'->>'processing')::integer,4,'report counts all current Processing orders across Standard and Tarpaulin lanes');
SELECT is((public.get_branch_admin_reports(current_date,current_date)->'queue_performance'->>'current_queue_count')::integer,0,'report current Standard queue excludes Processing jobs');
SELECT ok((public.get_branch_admin_reports(current_date,current_date)->'daily_sales'->0->>'date') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$','report Daily Sales keeps exact YYYY-MM-DD');
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  (SELECT pg_catalog.jsonb_build_object('sub',admin_id,'role','authenticated')::text
   FROM ba_followup_branches WHERE label='B'),
  true
);

UPDATE public.branches SET queue_paused=true,queue_paused_at=now(),queue_paused_by=(SELECT admin_id FROM ba_followup_branches WHERE label='B')
WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='B');
UPDATE public.branches SET standard_processing_capacity=2 WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='B');
UPDATE public.branches SET standard_processing_capacity=1 WHERE id=(SELECT branch_id FROM ba_followup_branches WHERE label='B');
SELECT is((SELECT status::text FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='other-branch')),'unavailable','queue pause makes Standard estimate unavailable');
SELECT is((SELECT unavailable_reason FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='other-branch')),'branch_queue_paused','queue pause reason remains explicit');
SELECT is((SELECT calculation_snapshot->>'standard_processing_capacity' FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba_followup_orders WHERE label='other-branch')),'1','paused estimate retains capacity evidence');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba_followup_branches WHERE label='B'),true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_processing_capacity()->>'capacity')::integer,1,'branch B reads only its own capacity');
SELECT ok(NOT (public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') @> '[{"order_reference":"BA-159-std-4"}]'::jsonb,'branch B cannot read branch A queue data');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
