BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_230_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_230_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_230_branches,capacity_230_orders TO authenticated,anon,service_role;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_230_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 230 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 230 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_230_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_230_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_230_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-4000-8000-000000230099';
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
    VALUES(v_order,'MR08-230-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 230 Customer',p_service,'{}',now()-interval '1 hour',
      CASE WHEN p_status<>'pending' THEN now()-interval '59 minutes' END,p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_230_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000230099','authenticated','authenticated','customer@capacity-230.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000230099','Capacity 230 Customer','customer',true);
SELECT pg_temp.capacity_230_branch('A');
SELECT pg_temp.capacity_230_branch('B');
SELECT pg_temp.capacity_230_order('A','before','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_230_order('A','start','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_230_order('A','last','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_230_order('A','after','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_230_order('B','other','book_binding','registered','standard','confirmed',NULL);
UPDATE public.orders o SET closed_at=CASE f.label
 WHEN 'before' THEN '2001-01-01 15:59:59+00'::timestamptz
 WHEN 'start' THEN '2001-01-01 16:00:00+00'::timestamptz
 WHEN 'last' THEN '2001-01-02 15:59:59+00'::timestamptz
 WHEN 'after' THEN '2001-01-02 16:00:00+00'::timestamptz
 WHEN 'other' THEN '2001-01-02 00:00:00+00'::timestamptz END,
 closure_reason='Synthetic cancellation history',closure_actor=(SELECT admin_id FROM capacity_230_branches WHERE label='A')
 FROM capacity_230_orders f WHERE o.id=f.order_id;
CREATE TEMP TABLE history230_super(id uuid);
INSERT INTO history230_super SELECT id FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
DO $fixture$ DECLARE v_id uuid:=gen_random_uuid(); BEGIN
 IF NOT EXISTS(SELECT 1 FROM history230_super) THEN
 INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES(v_id,'authenticated','authenticated',v_id::text||'@history230.invalid','',now(),'{}','{}',now(),now());
 INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(v_id,'Synthetic History Super Admin','super_admin',true);
 INSERT INTO history230_super VALUES(v_id);
 END IF;
END $fixture$;
CREATE TEMP TABLE history230_results(label text,data jsonb);
GRANT SELECT ON history230_super TO authenticated;
GRANT SELECT,INSERT ON history230_results TO authenticated;
SELECT ok((SELECT proowner='swiftpress_registered_order_owner'::regrole AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_admin_cancelled_orders_report(uuid,date,date)'::regprocedure),'Protected stable owner and search path');
SELECT ok(has_function_privilege('authenticated','public.get_admin_cancelled_orders_report(uuid,date,date)','EXECUTE'),'Authenticated execution');
SELECT ok(NOT has_function_privilege('anon','public.get_admin_cancelled_orders_report(uuid,date,date)','EXECUTE'),'No anon execution');
SELECT ok(NOT has_function_privilege('service_role','public.get_admin_cancelled_orders_report(uuid,date,date)','EXECUTE'),'No service-role execution');
SELECT is((SELECT count(*)::integer FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NULL
 AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 WHEN EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relnamespace='public'::regnamespace AND relkind='r')
 AND EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relnamespace='public'::regnamespace AND relkind='r') THEN 43
 ELSE -1 END)::integer,'stage-sensitive application base tables');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'No permanent schema CREATE');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_230_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO history230_results VALUES('branch',public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='A'),'2001-01-02','2001-01-02'));
SELECT throws_ok($q$SELECT public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='B'),'2001-01-02','2001-01-02')$q$,'42501','Active assigned Branch Admin required','Cross-branch history denied');
SELECT throws_ok($q$SELECT public.get_admin_cancelled_orders_report(NULL,'2001-01-02','2001-01-02')$q$,'42501','Active assigned Branch Admin required','Branch Admin cannot request all branches');
INSERT INTO history230_results VALUES('empty',public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='A'),'2001-01-04','2001-01-04'));
RESET ROLE;
SELECT is((SELECT (data->>'total_count')::integer FROM history230_results WHERE label='branch'),2,'Inclusive Manila day uses closed_at');
SELECT is((SELECT data->'items'->0->>'closed_at' FROM history230_results WHERE label='branch'),'2001-01-02T15:59:59+00:00','Newest cancellation first');
SELECT is((SELECT data->'items'->1->>'closed_at' FROM history230_results WHERE label='branch'),'2001-01-01T16:00:00+00:00','Midnight Manila start included');
SELECT is((SELECT data->'items'->0->>'closure_reason' FROM history230_results WHERE label='branch'),'Synthetic cancellation history','Real cancellation reason preserved');
SELECT is((SELECT data->'items'->0->>'customer_display_name' FROM history230_results WHERE label='branch'),'Capacity 230 Customer','Real customer snapshot preserved');
SELECT is((SELECT (data->>'total_count')::integer FROM history230_results WHERE label='empty'),0,'No in-period cancellations despite historical rows');
SELECT is((SELECT jsonb_array_length(data->'items') FROM history230_results WHERE label='empty'),0,'No empty-section records');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM history230_super),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO history230_results VALUES('selected',public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='A'),'2001-01-02','2001-01-02'));
INSERT INTO history230_results VALUES('all',public.get_admin_cancelled_orders_report(NULL,'2001-01-02','2001-01-02'));
SELECT throws_ok($q$SELECT public.get_admin_cancelled_orders_report(NULL,'2001-01-03','2001-01-02')$q$,'22023','Valid inclusive reporting dates required','Reversed period rejected');
RESET ROLE;
SELECT is((SELECT data FROM history230_results WHERE label='selected'),(SELECT data FROM history230_results WHERE label='branch'),'Both admin roles agree for selected branch');
SELECT is((SELECT (data->>'total_count')::integer FROM history230_results WHERE label='all'),3,'Super Admin all-branch count');
SELECT is((SELECT count(DISTINCT r->>'branch_id')::integer FROM history230_results,jsonb_array_elements(data->'items') r WHERE label='all'),2,'All-branch rows identify both branches');
SELECT pg_temp.capacity_230_order('A','bound-'||n::text,'book_binding','registered','standard','confirmed',NULL) FROM generate_series(1,12) n;
UPDATE public.orders o SET closed_at='2001-01-02 02:00:00+00',closure_reason='Bounded synthetic cancellation',
 closure_actor=(SELECT admin_id FROM capacity_230_branches WHERE label='A') FROM capacity_230_orders f WHERE f.order_id=o.id AND f.label LIKE 'bound-%';
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_230_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO history230_results VALUES('bounded',public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='A'),'2001-01-02','2001-01-02'));
RESET ROLE;
SELECT is((SELECT (data->>'total_count')::integer FROM history230_results WHERE label='bounded'),14,'True count is independent of row limit');
SELECT is((SELECT jsonb_array_length(data->'items') FROM history230_results WHERE label='bounded'),10,'List bounded at ten');
SELECT ok(NOT EXISTS(SELECT 1 FROM (SELECT r,lag(r) OVER(ORDER BY ord) prev FROM history230_results,jsonb_array_elements(data->'items') WITH ORDINALITY x(r,ord) WHERE label='bounded') t WHERE prev->>'closed_at'=r->>'closed_at' AND (prev->>'order_id')::uuid>(r->>'order_id')::uuid),'UUID tie ordering deterministic');
UPDATE public.profiles SET is_active=false WHERE id=(SELECT admin_id FROM capacity_230_branches WHERE label='A');
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.get_admin_cancelled_orders_report((SELECT branch_id FROM capacity_230_branches WHERE label='A'),'2001-01-02','2001-01-02')$q$,'42501',NULL,'Inactive Branch Admin denied');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub','00000000-0000-4000-8000-000000230099','role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.get_admin_cancelled_orders_report(NULL,'2001-01-02','2001-01-02')$q$,'42501','Active administrator required','Customer denied');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
