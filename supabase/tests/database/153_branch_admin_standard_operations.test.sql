BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(64);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'BA-3 tables remain with two MR04 transfer tables');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='20260915003000'),1::bigint,'migration 03000 is applied exactly once');
SELECT has_function('public','swiftpress_standard_lane_requires_registered',ARRAY['uuid'],'fairness predicate exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.swiftpress_standard_lane_requires_registered(uuid)'::regprocedure),false,'fairness predicate is SECURITY INVOKER');
SELECT volatility_is('public','swiftpress_standard_lane_requires_registered',ARRAY['uuid'],'stable','fairness predicate is STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.swiftpress_standard_lane_requires_registered(uuid)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'fairness predicate has exact safe search path');
SELECT ok(NOT has_function_privilege('anon','public.swiftpress_standard_lane_requires_registered(uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.swiftpress_standard_lane_requires_registered(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.swiftpress_standard_lane_requires_registered(uuid)','EXECUTE'),'browser and service roles cannot call fairness predicate');
SELECT ok(has_function_privilege('swiftpress_registered_order_owner','public.swiftpress_standard_lane_requires_registered(uuid)','EXECUTE'),'only the existing engine owner receives predicate execution');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='queue_entries' AND policyname='queue_entries_branch_admin_colored_fairness_select' AND permissive='RESTRICTIVE' AND cmd='SELECT' AND roles=ARRAY['swiftpress_registered_order_owner']::name[]),'queue shim is one restrictive owner-only SELECT policy');
SELECT has_function('public','start_next_standard_colored_print_order',ARRAY['uuid'],'Colored fairness wrapper exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.start_next_standard_colored_print_order(uuid)'::regprocedure),false,'wrapper is SECURITY INVOKER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.start_next_standard_colored_print_order(uuid)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'wrapper has exact safe search path');
SELECT ok(has_function_privilege('authenticated','public.start_next_standard_colored_print_order(uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.start_next_standard_colored_print_order(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.start_next_standard_colored_print_order(uuid)','EXECUTE'),'wrapper is authenticated-only');
SELECT has_function('public','enforce_branch_admin_standard_processing_selection',ARRAY[]::text[],'fairness integrity function exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.enforce_branch_admin_standard_processing_selection()'::regprocedure),false,'fairness integrity function is SECURITY INVOKER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.enforce_branch_admin_standard_processing_selection()'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'integrity function has exact safe search path');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='enforce_branch_admin_standard_processing_selection' AND NOT tgisinternal AND (tgtype & 2)=2 AND (tgtype & 16)=16),'orders fairness trigger is BEFORE UPDATE');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.start_next_colored_print_order(uuid)'::regprocedure),'swiftpress_registered_order_owner','old Colored engine owner is unchanged');
SELECT ok(pg_get_functiondef('public.start_next_colored_print_order(uuid)'::regprocedure) NOT LIKE '%v_walk_in_streak%','old Colored engine definition remains historically unchanged');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_branch_admin_standard_start_owner'),'03000 creates no database role');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates(uuid)'::regprocedure),'swiftpress_registered_order_owner','estimate helper owner is unchanged');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.swiftpress_order_duration_seconds(uuid)'::regprocedure),'swiftpress_registered_order_owner','duration helper owner is unchanged');
SELECT has_function('public','suppress_registered_notification_for_walk_in_ready',ARRAY[]::text[],'Walk-in Ready compatibility function exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.suppress_registered_notification_for_walk_in_ready()'::regprocedure),false,'Walk-in Ready compatibility function is SECURITY INVOKER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.suppress_registered_notification_for_walk_in_ready()'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'Walk-in Ready compatibility function has exact safe search path');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.notifications'::regclass AND tgname='suppress_registered_notification_for_walk_in_ready' AND NOT tgisinternal AND (tgtype & 2)=2 AND (tgtype & 4)=4),'Walk-in Ready trigger is BEFORE INSERT');
SELECT ok(NOT has_function_privilege('anon','public.suppress_registered_notification_for_walk_in_ready()','EXECUTE') AND NOT has_function_privilege('authenticated','public.suppress_registered_notification_for_walk_in_ready()','EXECUTE') AND NOT has_function_privilege('service_role','public.suppress_registered_notification_for_walk_in_ready()','EXECUTE'),'Ready trigger function has no direct browser or service execution');

CREATE TEMP TABLE ba3_branches(label text PRIMARY KEY, branch_id uuid, admin_id uuid);
CREATE TEMP TABLE ba3_orders(label text PRIMARY KEY, order_id uuid, branch_id uuid);
GRANT SELECT ON ba3_branches,ba3_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.add_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE b uuid:=gen_random_uuid(); a uuid:=gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active) VALUES(b,'BA3 '||p_label,'Test',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(a,'authenticated','authenticated',p_label||'@ba3-153.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(a,'BA3 Admin '||p_label,'branch_admin',b,true);
  INSERT INTO ba3_branches VALUES(p_label,b,a);
END;$f$;

CREATE FUNCTION pg_temp.add_order(p_branch text,p_label text,p_service text,p_type public.order_type,p_status public.order_status,p_position integer,p_started timestamptz DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE b ba3_branches%ROWTYPE; s uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); c uuid; g uuid; conf timestamptz:=COALESCE(p_started-interval '1 minute',now()-interval '20 minutes');
BEGIN
  SELECT * INTO b FROM ba3_branches WHERE label=p_branch;
  IF p_type='registered' THEN SELECT id INTO c FROM public.profiles WHERE full_name='BA3 Test Customer';
  ELSE g:=gen_random_uuid(); INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES(g,b.branch_id,'BA3-'||p_label,'open',now()+interval '1 hour'); END IF;
  INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
  VALUES(s,b.branch_id,c,g,p_service,p_type,CASE WHEN p_type='registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,CASE WHEN p_service='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,1,CASE WHEN p_service='photo_print' THEN NULL ELSE 1 END,10,10,'{}',now());
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
  VALUES(o,'BA3-153-'||p_label,s,b.branch_id,c,g,p_service,p_type,p_status,'standard',1,CASE WHEN p_service='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,CASE WHEN p_service='photo_print' THEN NULL ELSE 1 END,10,CASE WHEN p_type='walk_in' THEN 'Walk-in' ELSE 'BA3 Customer' END,CASE p_service WHEN 'bw_print' THEN 'B&W Print' WHEN 'colored_print' THEN 'Colored Print' WHEN 'book_binding' THEN 'Book Binding' ELSE 'Photo Print' END,CASE WHEN p_service='photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,conf-interval '1 minute',conf,p_started,CASE WHEN p_status IN('ready_for_claiming','completed') THEN p_started+interval '1 second' END,CASE WHEN p_status='completed' THEN p_started+interval '2 seconds' END);
  IF p_position IS NOT NULL THEN INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES(o,b.branch_id,'standard',p_position,conf); END IF;
  INSERT INTO ba3_orders VALUES(p_label,o,b.branch_id); RETURN o;
END;$f$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000153099','authenticated','authenticated','customer@ba3-153.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES('00000000-0000-0000-0000-000000153099','BA3 Test Customer','customer',NULL,true);
SELECT pg_temp.add_branch(x) FROM unnest(ARRAY['five','direct','normal','noreg','crossservice','bw','book','photo','other','attacker','ready-bw-r','ready-bw-w','ready-color-r','ready-color-w','ready-book-r','ready-book-w','ready-photo-r','ready-photo-w']) x;
DO $f$ DECLARE b text;i int; BEGIN
  FOREACH b IN ARRAY ARRAY['five','direct','noreg','crossservice'] LOOP FOR i IN 1..5 LOOP PERFORM pg_temp.add_order(b,b||'-hist-'||i,'colored_print','walk_in','completed',NULL,now()-make_interval(mins=>i)); END LOOP; END LOOP;
  FOR i IN 1..4 LOOP PERFORM pg_temp.add_order('normal','normal-hist-'||i,'colored_print','walk_in','completed',NULL,now()-make_interval(mins=>i)); END LOOP;
END;$f$;
SELECT pg_temp.add_order('five','five-reg','colored_print','registered','confirmed',1,NULL),pg_temp.add_order('five','five-walk','colored_print','walk_in','confirmed',2,NULL);
SELECT pg_temp.add_order('direct','direct-reg','colored_print','registered','confirmed',1,NULL),pg_temp.add_order('direct','direct-walk','colored_print','walk_in','confirmed',2,NULL);
SELECT pg_temp.add_order('normal','normal-reg','colored_print','registered','confirmed',1,NULL),pg_temp.add_order('normal','normal-walk','colored_print','walk_in','confirmed',2,NULL);
SELECT pg_temp.add_order('noreg','noreg-walk','colored_print','walk_in','confirmed',1,NULL);
SELECT pg_temp.add_order('crossservice','cross-bw','bw_print','registered','confirmed',1,NULL),pg_temp.add_order('crossservice','cross-colored','colored_print','registered','confirmed',2,NULL),pg_temp.add_order('crossservice','cross-walk','colored_print','walk_in','confirmed',3,NULL);
SELECT pg_temp.add_order('bw','compat-bw','bw_print','walk_in','confirmed',1,NULL),pg_temp.add_order('book','compat-book','book_binding','walk_in','confirmed',1,NULL),pg_temp.add_order('photo','compat-photo','photo_print','walk_in','confirmed',1,NULL);
SELECT pg_temp.add_order('other','other-colored','colored_print','registered','confirmed',1,NULL);
SELECT pg_temp.add_order('ready-bw-r','ready-bw-r-order','bw_print','registered','processing',NULL,now()-interval '1 minute'),pg_temp.add_order('ready-bw-w','ready-bw-w-order','bw_print','walk_in','processing',NULL,now()-interval '1 minute');
SELECT pg_temp.add_order('ready-color-r','ready-color-r-order','colored_print','registered','processing',NULL,now()-interval '1 minute'),pg_temp.add_order('ready-color-w','ready-color-w-order','colored_print','walk_in','processing',NULL,now()-interval '1 minute');
SELECT pg_temp.add_order('ready-book-r','ready-book-r-order','book_binding','registered','processing',NULL,now()-interval '1 minute'),pg_temp.add_order('ready-book-w','ready-book-w-order','book_binding','walk_in','processing',NULL,now()-interval '1 minute');
SELECT pg_temp.add_order('ready-photo-r','ready-photo-r-order','photo_print','registered','processing',NULL,now()-interval '1 minute'),pg_temp.add_order('ready-photo-w','ready-photo-w-order','photo_print','walk_in','processing',NULL,now()-interval '1 minute');
INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,unavailable_reason,calculation_snapshot,calculated_at)
SELECT order_id,branch_id,'standard','queue_based','unavailable',0,0,'missing_etc_baseline','{}',now() FROM ba3_orders WHERE label LIKE 'ready-%-order';
ALTER TABLE public.branches ENABLE TRIGGER USER; ALTER TABLE public.profiles ENABLE TRIGGER USER; ALTER TABLE public.guest_sessions ENABLE TRIGGER USER; ALTER TABLE public.order_submissions ENABLE TRIGGER USER; ALTER TABLE public.orders ENABLE TRIGGER USER; ALTER TABLE public.queue_entries ENABLE TRIGGER USER; ALTER TABLE public.order_status_history ENABLE TRIGGER USER; ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='five'),true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='five-reg')),'wrapper starts Registered Colored after five Walk-ins');
SELECT isnt(current_setting('swiftpress.ba3_colored_start_fairness',true),'on','fairness scope is restored after success'); RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM ba3_orders WHERE label='five-reg')),'processing','Registered Colored becomes Processing');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM ba3_orders WHERE label='five-reg') AND from_status='confirmed' AND to_status='processing'),1::bigint,'existing engine writes one Processing history row');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=(SELECT order_id FROM ba3_orders WHERE label='five-reg') AND removed_at IS NULL),'existing engine removes selected queue row');
SELECT ok(EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=(SELECT order_id FROM ba3_orders WHERE label='five-walk') AND removed_at IS NULL AND position=1),'remaining Walk-in is visible and normalized after update');
SELECT ok(EXISTS(SELECT 1 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba3_orders WHERE label='five-walk')),'estimate recalculation sees complete remaining queue');
SELECT ok(EXISTS(SELECT 1 FROM public.order_estimates WHERE order_id=(SELECT order_id FROM ba3_orders WHERE label='five-reg')),'existing Colored engine creates processing estimate');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='direct'),true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='direct-walk')),'55000',NULL,'direct old unfair Colored call fails closed'); RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE branch_id=(SELECT branch_id FROM ba3_branches WHERE label='direct') AND status='processing'),0::bigint,'failed direct call leaves statuses unchanged');
SELECT is((SELECT array_agg(position ORDER BY position) FROM public.queue_entries WHERE branch_id=(SELECT branch_id FROM ba3_branches WHERE label='direct') AND removed_at IS NULL),ARRAY[1,2],'failed direct call leaves queue unchanged');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='normal'),true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='normal-reg')),'55000',NULL,'Registered cannot bypass normal Walk-in priority');
SELECT isnt(current_setting('swiftpress.ba3_colored_start_fairness',true),'on','fairness scope is restored after failure');
SELECT lives_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='normal-walk')),'normal Walk-in-first selection still passes'); RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='noreg'),true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='noreg-walk')),'Walk-in may start after five when no Registered order waits'); RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='crossservice'),true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='cross-colored')),'55000',NULL,'Colored wrapper cannot bypass earlier Registered B&W order');
SELECT lives_ok(format('SELECT public.start_next_bw_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='cross-bw')),'earliest cross-service Registered order starts'); RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='bw'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.start_next_bw_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='compat-bw')),'existing B&W Start remains compatible'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='book'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.start_next_book_binding_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='compat-book')),'existing Book Start remains compatible'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='photo'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='compat-photo')),'existing Photo Start remains compatible'); RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000153099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='other-colored')),'42501',NULL,'customer cannot use Colored wrapper'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='attacker'),true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM ba3_orders WHERE label='other-colored')),'55000',NULL,'another Branch Admin cannot start the order'); RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-bw-r'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_bw_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-bw-r-order')),'Registered B&W Ready remains successful'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-bw-w'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_bw_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-bw-w-order')),'Walk-in B&W Ready succeeds'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-color-r'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_colored_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-color-r-order')),'Registered Colored Ready remains successful'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-color-w'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_colored_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-color-w-order')),'Walk-in Colored Ready succeeds'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-book-r'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_book_binding_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-book-r-order')),'Registered Book Ready remains successful'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-book-w'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_book_binding_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-book-w-order')),'Walk-in Book Ready succeeds'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-photo-r'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_photo_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-photo-r-order')),'Registered Photo Ready remains successful'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='ready-photo-w'),true); SET LOCAL ROLE authenticated; SELECT lives_ok(format('SELECT public.mark_photo_print_order_ready(%L)',(SELECT order_id FROM ba3_orders WHERE label='ready-photo-w-order')),'Walk-in Photo Ready succeeds'); RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders o JOIN ba3_orders x ON x.order_id=o.id WHERE x.label LIKE 'ready-%-order' AND o.status='ready_for_claiming'),8::bigint,'all four Registered and Walk-in service families reach Ready');
SELECT is((SELECT count(*) FROM public.order_status_history h JOIN ba3_orders x ON x.order_id=h.order_id WHERE x.label LIKE 'ready-%-order' AND h.to_status='ready_for_claiming'),8::bigint,'all Ready transitions write history');
SELECT is((SELECT count(*) FROM public.claim_tokens c JOIN ba3_orders x ON x.order_id=c.order_id WHERE x.label LIKE 'ready-%-order' AND c.generation_number=1 AND c.status='active'),8::bigint,'all Ready transitions create initial active claim tokens');
SELECT is((SELECT count(*) FROM public.order_estimates e JOIN ba3_orders x ON x.order_id=e.order_id WHERE x.label LIKE 'ready-%-order'),0::bigint,'all Ready transitions remove current estimates');
SELECT is((SELECT count(*) FROM public.notifications n JOIN ba3_orders x ON x.order_id=n.order_id WHERE x.label IN('ready-bw-r-order','ready-color-r-order','ready-book-r-order','ready-photo-r-order') AND n.type='ready_for_claiming'),4::bigint,'Registered Ready notifications remain unchanged');
SELECT is((SELECT count(*) FROM public.notifications n JOIN ba3_orders x ON x.order_id=n.order_id WHERE x.label IN('ready-bw-w-order','ready-color-w-order','ready-book-w-order','ready-photo-w-order')),0::bigint,'canonical Walk-in Ready notifications are suppressed');
CREATE FUNCTION public.ba3_test_malformed_ready_notification() RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(NULL,NULL,'ready_for_claiming','Malformed','Malformed','{}'); $f$;
GRANT EXECUTE ON FUNCTION public.ba3_test_malformed_ready_notification() TO authenticated;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba3_branches WHERE label='attacker'),true); SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.ba3_test_malformed_ready_notification()','23502',NULL,'malformed NULL-customer notification remains fail-closed'); RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
