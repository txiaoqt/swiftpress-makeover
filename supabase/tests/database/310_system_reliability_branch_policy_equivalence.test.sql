-- Real policy visibility matrix under current role/JWT/branch/fairness contexts.
-- Connect as supabase_admin; all fixtures, policy swaps and writes roll back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE branch_planning_metadata AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE branch_planning_members AS SELECT * FROM pg_auth_members;
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_class WHERE oid IN ('public.orders'::regclass,'public.queue_entries'::regclass)),'Operational RLS remains enabled');
SELECT ok(NOT has_table_privilege('authenticated','public.orders','INSERT'),'No direct order insertion authority added');
CREATE TEMP TABLE queue_307_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_307_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_307_branches, queue_307_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_307_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id, name, address, is_active)
    VALUES(v_branch, 'Queue 307 ' || p_label, 'Test Address', true);
  INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES(v_admin, 'authenticated', 'authenticated', p_label || '@queue-307.invalid', '', now(), '{}', '{}', now(), now());
  INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
    VALUES(v_admin, 'Queue 307 Admin ' || p_label, 'branch_admin', v_branch, true);
  INSERT INTO queue_307_branches VALUES(p_label, v_branch, v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_307_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_307_branches WHERE label = p_branch;
  IF p_type = 'walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id, branch_id, access_token_hash, status, submission_expires_at)
      VALUES(v_guest, v_branch, 'queue-307-' || p_label, 'open', now() + interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000307099';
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
    VALUES(v_order, 'BA-307-' || p_label, v_submission, v_branch, v_customer,
      v_guest, p_service, p_type, p_status, p_lane, 1,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 'Queue 307 Customer', p_service,
      CASE WHEN p_service = 'photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,
      now() - interval '1 hour', now() - interval '59 minutes', p_started,
      CASE WHEN p_status = 'ready_for_claiming' THEN p_started + interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
      VALUES(v_order, v_branch, p_lane, p_position, now() - interval '59 minutes');
  END IF;
  INSERT INTO queue_307_orders VALUES(p_label, v_order, v_branch);
  RETURN v_order;
END;$f$;

SELECT pg_temp.queue_307_branch('A');
SELECT pg_temp.queue_307_branch('B');
SELECT pg_temp.queue_307_branch('C');
SELECT pg_temp.queue_307_branch('D');
SELECT pg_temp.queue_307_branch('E');
SELECT pg_temp.queue_307_branch('F');
INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES('00000000-0000-0000-0000-000000307099', 'authenticated', 'authenticated',
    'customer@queue-307.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
  VALUES('00000000-0000-0000-0000-000000307099', 'Queue 307 Customer', 'customer', NULL, true);

-- Admission positions deliberately interleave Registered and Walk-in orders.
SELECT pg_temp.queue_307_order('A','a-r1','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('A','a-w1','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('A','a-w2','colored_print','walk_in','standard','confirmed',3);
SELECT pg_temp.queue_307_order('A','a-r2','book_binding','registered','standard','confirmed',4);
SELECT pg_temp.queue_307_order('A','a-w3','book_binding','walk_in','standard','confirmed',5);
SELECT pg_temp.queue_307_order('A','a-w4','bw_print','walk_in','standard','confirmed',6);
SELECT pg_temp.queue_307_order('A','a-w5','photo_print','walk_in','standard','confirmed',7);
SELECT pg_temp.queue_307_order('A','a-w6','photo_print','walk_in','standard','confirmed',8);
SELECT pg_temp.queue_307_order('A','a-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',1);

SELECT pg_temp.queue_307_order('B','b-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_307_order('B','b-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_307_order('B','b-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_307_order('B','b-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_307_order('B','b-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('B','b-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('C','c-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_307_order('C','c-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_307_order('C','c-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_307_order('C','c-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_307_order('C','c-h5','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '10 minutes');
SELECT pg_temp.queue_307_order('C','c-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('C','c-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('D','d-w1','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_307_order('D','d-w2','bw_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('E','e-r1','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('E','e-r2','colored_print','registered','standard','confirmed',2);
SELECT pg_temp.queue_307_order('F','f-w','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_307_order('F','f-processing','photo_print','walk_in','standard','processing',NULL,now()-interval '2 minutes');
SELECT pg_temp.queue_307_order('F','f-processing-'||n,'photo_print','walk_in','standard','processing',NULL,now()-interval '2 minutes') FROM generate_series(2,10) n;

UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id IN(SELECT branch_id FROM queue_307_branches);
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;


-- Current authoritative onboarding, not a forged active-profile shortcut.
ALTER TABLE queue_307_branches ADD COLUMN generation uuid DEFAULT gen_random_uuid();
ALTER TABLE queue_307_branches ADD COLUMN first_session uuid DEFAULT gen_random_uuid();
ALTER TABLE queue_307_branches ADD COLUMN second_session uuid DEFAULT gen_random_uuid();
GRANT SELECT ON queue_307_branches TO swiftpress_super_admin_branch_owner,service_role;
GRANT swiftpress_super_admin_branch_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches b SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(b.staff_onboarding,q.admin_id,q.generation)
 FROM queue_307_branches q WHERE b.id=q.branch_id;
RESET ROLE;
REVOKE swiftpress_super_admin_branch_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'accepted') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'setup') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'signout') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,second_session,'login') FROM queue_307_branches;
RESET ROLE;

CREATE TEMP TABLE branch_planning_super AS SELECT coalesce((SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1),'00000000-0000-4000-8000-000000310001'::uuid) id;
DO $super$ DECLARE fixture_id uuid:=(SELECT id FROM branch_planning_super); BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=fixture_id) THEN
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES(fixture_id,'authenticated','authenticated','super-310@example.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(fixture_id,'Synthetic policy Super Admin','super_admin',true);
 END IF;
END $super$;
CREATE TEMP TABLE branch_planning_claims(label text,modern text,legacy text);
INSERT INTO branch_planning_claims VALUES
 ('branch-a',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='A'),'role','authenticated')::text,''),
 ('branch-b',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,''),
 ('customer','{"sub":"00000000-0000-0000-0000-000000307099","role":"authenticated"}',''),
 ('super',jsonb_build_object('sub',(SELECT id FROM branch_planning_super),'role','authenticated')::text,''),
 ('legacy-super','',(SELECT id::text FROM branch_planning_super)),
 ('modern-precedes-legacy','{"sub":"00000000-0000-0000-0000-000000307099","role":"authenticated"}',(SELECT id::text FROM branch_planning_super)),
 ('service','{"role":"service_role"}',''),('missing','{}',''),('malformed-subject','{"sub":"bad"}',''),('malformed-json','{','');
CREATE TEMP TABLE branch_planning_results(phase text,caller text,label text,fairness text,relation text,result text);
ALTER POLICY "orders_lifecycle_owner_select" ON public."orders" USING ((public.swiftpress_is_service_role_request() OR ((customer_id = public.current_profile_id()) AND (order_type = 'registered'::public.order_type) AND (public.current_user_role() = 'customer'::public.user_role)) OR public.can_access_branch(branch_id)));
ALTER POLICY "queue_entries_lifecycle_owner_all" ON public."queue_entries" USING ((public.swiftpress_is_service_role_request() OR public.can_access_branch(branch_id)));
DO $matrix$ DECLARE claim record; caller text; fairness text; relation text; result text; BEGIN
 FOR claim IN SELECT * FROM branch_planning_claims ORDER BY label LOOP
  PERFORM set_config('request.jwt.claims',claim.modern,true);PERFORM set_config('request.jwt.claim.sub',claim.legacy,true);
  FOREACH fairness IN ARRAY ARRAY['off','on'] LOOP
   PERFORM set_config('swiftpress.ba3_colored_start_fairness',fairness,true);
   FOREACH caller IN ARRAY ARRAY['authenticated','anon','service_role','swiftpress_registered_order_owner','swiftpress_super_admin_reporting_owner'] LOOP
    FOREACH relation IN ARRAY ARRAY['orders','queue_entries'] LOOP
     EXECUTE format('SET LOCAL ROLE %I',caller);
     BEGIN EXECUTE format('SELECT coalesce(jsonb_agg(id ORDER BY id),''[]''::jsonb)::text FROM public.%I',relation) INTO result;
     EXCEPTION WHEN OTHERS THEN result:='SQLSTATE:'||SQLSTATE; END;
     RESET ROLE;
     INSERT INTO branch_planning_results VALUES('baseline',caller,claim.label,fairness,relation,result);
    END LOOP;
   END LOOP;
  END LOOP;
 END LOOP;
END $matrix$;
ALTER POLICY "orders_lifecycle_owner_select" ON public."orders" USING (((SELECT public.swiftpress_is_service_role_request()) OR ((customer_id = (SELECT public.current_profile_id())) AND (order_type = 'registered'::public.order_type) AND ((SELECT public.current_user_role()) = 'customer'::public.user_role)) OR (CASE WHEN branch_id = (SELECT public.current_branch_id()) THEN (SELECT public.can_access_branch(public.current_branch_id())) ELSE public.can_access_branch(branch_id) END)));
ALTER POLICY "queue_entries_lifecycle_owner_all" ON public."queue_entries" USING (((SELECT public.swiftpress_is_service_role_request()) OR (CASE WHEN branch_id = (SELECT public.current_branch_id()) THEN (SELECT public.can_access_branch(public.current_branch_id())) ELSE public.can_access_branch(branch_id) END)));
DO $matrix$ DECLARE claim record; caller text; fairness text; relation text; result text; BEGIN
 FOR claim IN SELECT * FROM branch_planning_claims ORDER BY label LOOP
  PERFORM set_config('request.jwt.claims',claim.modern,true);PERFORM set_config('request.jwt.claim.sub',claim.legacy,true);
  FOREACH fairness IN ARRAY ARRAY['off','on'] LOOP
   PERFORM set_config('swiftpress.ba3_colored_start_fairness',fairness,true);
   FOREACH caller IN ARRAY ARRAY['authenticated','anon','service_role','swiftpress_registered_order_owner','swiftpress_super_admin_reporting_owner'] LOOP
    FOREACH relation IN ARRAY ARRAY['orders','queue_entries'] LOOP
     EXECUTE format('SET LOCAL ROLE %I',caller);
     BEGIN EXECUTE format('SELECT coalesce(jsonb_agg(id ORDER BY id),''[]''::jsonb)::text FROM public.%I',relation) INTO result;
     EXCEPTION WHEN OTHERS THEN result:='SQLSTATE:'||SQLSTATE; END;
     RESET ROLE;
     INSERT INTO branch_planning_results VALUES('candidate',caller,claim.label,fairness,relation,result);
    END LOOP;
   END LOOP;
  END LOOP;
 END LOOP;
END $matrix$;
SELECT is(c.result,b.result,format('Exact policy result: %s / %s / %s / %s',c.caller,c.label,c.fairness,c.relation))
 FROM branch_planning_results b JOIN branch_planning_results c USING(caller,label,fairness,relation)
 WHERE b.phase='baseline' AND c.phase='candidate' ORDER BY c.caller,c.label,c.fairness,c.relation;
SELECT ok(NOT EXISTS(SELECT 1 FROM branch_planning_metadata old JOIN pg_proc p USING(oid) WHERE old.metadata IS DISTINCT FROM to_jsonb(p)),'Protected function bodies, owners, volatility and grants remain unchanged');
SELECT ok(NOT EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM branch_planning_members) UNION ALL (SELECT * FROM branch_planning_members EXCEPT SELECT * FROM pg_auth_members)),'No role membership changed');
SELECT set_config('request.jwt.claims',(SELECT modern FROM branch_planning_claims WHERE label='branch-a'),true);
SELECT set_config('request.jwt.claim.sub','',true);SELECT set_config('swiftpress.ba3_colored_start_fairness','off',true);
PREPARE branch_planning_probe AS SELECT count(*) FROM public.orders;
CREATE FUNCTION pg_temp.execute_branch_planning_probe() RETURNS bigint LANGUAGE plpgsql AS $probe$
DECLARE value bigint; BEGIN EXECUTE 'EXECUTE branch_planning_probe' INTO value; RETURN value; END $probe$;
GRANT EXECUTE ON FUNCTION pg_temp.execute_branch_planning_probe() TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.execute_branch_planning_probe()>0,'Prepared query initially sees active assigned-branch fixture orders');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT modern FROM branch_planning_claims WHERE label='super'),true);
UPDATE public.profiles SET is_active=false WHERE id=(SELECT admin_id FROM queue_307_branches WHERE label='A');
SELECT set_config('request.jwt.claims',(SELECT modern FROM branch_planning_claims WHERE label='branch-a'),true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT is((SELECT count(*) FROM public.orders),0::bigint,'Next statement denies revoked profile in the same backend');
SELECT is(pg_temp.execute_branch_planning_probe(),0::bigint,'Prepared statement rechecks revoked authority');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
