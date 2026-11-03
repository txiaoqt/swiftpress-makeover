-- Rollback-only synthetic compatibility test. Requires the explicitly isolated replay harness.
BEGIN;
DO $guard$ BEGIN IF current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
RAISE EXCEPTION 'Isolated compatibility test opt-in required'; END IF; END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE compat259_functions AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE compat259_members AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE compat259_policies AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
SET LOCAL ROLE postgres;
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
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,submission_expires_at)
 SELECT '00000000-0000-4000-8000-000000258011',branch,'synthetic-258',now()+interval '1 hour' FROM backend258_branch;
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,branch_locked_at)
SELECT '00000000-0000-4000-8000-000000258101',branch,'00000000-0000-4000-8000-000000258010',NULL,'book_binding','registered','draft',now() FROM backend258_branch;
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,branch_locked_at)
SELECT '00000000-0000-4000-8000-000000258102',branch,NULL,'00000000-0000-4000-8000-000000258011','book_binding','walk_in','draft',now() FROM backend258_branch;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000258201','00000000-0000-4000-8000-000000258101',1,'registered','synthetic.pdf','application/pdf','pdf',100,'order-files','test/258/registered',1,'valid'),
('00000000-0000-4000-8000-000000258202','00000000-0000-4000-8000-000000258102',1,'walk_in_temporary','synthetic.pdf','application/pdf','pdf',100,'order-files','test/258/guest',1,'valid');
INSERT INTO public.file_analyses(file_id,service_code,status,created_at) VALUES
('00000000-0000-4000-8000-000000258201','book_binding','queued',now()),
('00000000-0000-4000-8000-000000258202','book_binding','queued',now()-interval '1 minute');

 INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000259010','authenticated','authenticated','foreign259@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000259013','authenticated','authenticated','otherstaff259@example.invalid','',now(),
 '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000259112"}','{}',now(),now());
 INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000259010','Foreign customer','customer',true);
 SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
 CREATE TEMP TABLE other_branch(branch uuid);
 GRANT SELECT,INSERT ON other_branch TO authenticated;
 SET LOCAL ROLE authenticated;
 INSERT INTO other_branch SELECT public.create_branch_with_invited_admin('Other synthetic 259','Synthetic',
 '00000000-0000-4000-8000-000000259013','Other branch admin','00000000-0000-4000-8000-000000259112');
 RESET ROLE; SET LOCAL ROLE postgres;
 SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
 SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000259013',branch,
 '00000000-0000-4000-8000-000000259112','00000000-0000-4000-8000-000000259211',action)
 FROM other_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
 SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000259013',branch,
 '00000000-0000-4000-8000-000000259112','00000000-0000-4000-8000-000000259212','login') FROM other_branch;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 SELECT '00000000-0000-4000-8000-000000258301',branch,'00000000-0000-4000-8000-000000258010',
 'book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
 '{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now() FROM backend258_branch;
 
 CREATE TEMP TABLE observations(context text,operation text,result jsonb);
 GRANT INSERT ON observations TO authenticated,anon,service_role;
 DO $grant$ DECLARE ns name; BEGIN SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
 EXECUTE format('GRANT USAGE ON SCHEMA %I TO authenticated,anon,service_role',ns); END $grant$;
 GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
 CREATE FUNCTION pg_temp.owner_probe(op text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 DECLARE n int; BEGIN
 IF op='lock' THEN SELECT count(*) INTO n FROM (SELECT id FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000258301' FOR UPDATE)q;
 RETURN jsonb_build_object('rows',n); END IF;
 BEGIN
 IF op='expire' THEN UPDATE public.order_submissions SET status='expired' WHERE id='00000000-0000-4000-8000-000000258301';
 ELSIF op='change_status' THEN UPDATE public.order_submissions SET status='converted' WHERE id='00000000-0000-4000-8000-000000258301';
 ELSIF op='change_id' THEN UPDATE public.order_submissions SET id='00000000-0000-4000-8000-000000259399' WHERE id='00000000-0000-4000-8000-000000258301';
 ELSE RAISE EXCEPTION 'Invalid probe'; END IF;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n>0 THEN RAISE EXCEPTION USING ERRCODE='PZ001',MESSAGE='Synthetic update succeeded and must roll back'; END IF;
 RETURN jsonb_build_object('rows',n);
 EXCEPTION WHEN SQLSTATE 'PZ001' THEN RETURN jsonb_build_object('would_update',true,'rolled_back',true);
 WHEN OTHERS THEN RETURN jsonb_build_object('sqlstate',SQLSTATE); END;
 END $f$;
 REVOKE ALL ON FUNCTION pg_temp.owner_probe(text) FROM PUBLIC;
 GRANT EXECUTE ON FUNCTION pg_temp.owner_probe(text) TO authenticated,anon,service_role;
 RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
CREATE FUNCTION pg_temp.payment_probe() RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
 DECLARE r jsonb; BEGIN
 r:=public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000258301');
 RETURN jsonb_build_object('success',true);
 EXCEPTION WHEN OTHERS THEN RETURN jsonb_build_object('sqlstate',SQLSTATE); END $f$;
 GRANT EXECUTE ON FUNCTION pg_temp.payment_probe() TO authenticated,anon,service_role;
 
 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258010',
 'session_id',NULL,'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258010'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'own_customer',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('own_customer','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000259010',
 'session_id',NULL,'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000259010'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'foreign_customer',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('foreign_customer','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258013',
 'session_id','00000000-0000-4000-8000-000000258212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258013'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'assigned_admin',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('assigned_admin','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000259013',
 'session_id','00000000-0000-4000-8000-000000259212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000259013'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'other_branch_admin',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('other_branch_admin','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258012',
 'session_id',NULL,'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258012'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'super_admin',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('super_admin','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','anon','sub',NULL,
 'session_id',NULL,'app_metadata','{}'::jsonb)::text,true);
 RESET ROLE;
  SET LOCAL ROLE anon;
 INSERT INTO pg_temp.observations SELECT 'anonymous',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('anonymous','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','service_role','sub',NULL,
 'session_id',NULL,'app_metadata','{}'::jsonb)::text,true);
 RESET ROLE;
  SET LOCAL ROLE service_role;
 INSERT INTO pg_temp.observations SELECT 'service',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('service','payment',pg_temp.payment_probe());
 

 RESET ROLE; SET LOCAL ROLE postgres;
 UPDATE public.profiles SET is_active=false WHERE id='00000000-0000-4000-8000-000000258010';
 SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258010',
 'session_id',NULL,'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258010'))::text,true);
 RESET ROLE;
  SET LOCAL ROLE authenticated;
 INSERT INTO pg_temp.observations SELECT 'inactive_customer',op,pg_temp.owner_probe(op) FROM unnest(ARRAY['lock','expire','change_status','change_id'])op;
 INSERT INTO pg_temp.observations VALUES('inactive_customer','payment',pg_temp.payment_probe());
 
 RESET ROLE; SET LOCAL ROLE postgres;
 
SELECT is((result->>'rows')::int,CASE WHEN context IN ('own_customer','assigned_admin','super_admin','service') THEN 1 ELSE 0 END,'protected parent lock: '||context)
FROM observations WHERE operation='lock' ORDER BY context;
SELECT is(coalesce((result->>'success')::boolean,false),context='own_customer','payment business authority: '||context)
FROM observations WHERE operation='payment' ORDER BY context;
SELECT is(result->>'sqlstate','42501','owner direct mutation remains denied: '||context||'/'||operation)
FROM observations WHERE context IN ('own_customer','assigned_admin','super_admin') AND operation IN ('change_id','change_status','expire') ORDER BY context,operation;
SELECT is(result->>'would_update','true','existing service-only expiration remains functional') FROM observations WHERE context='service' AND operation='expire';
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000258301'),1::bigint,'one canonical pending payment created');
UPDATE public.profiles SET is_active=true WHERE id='00000000-0000-4000-8000-000000258010';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000258301')->>'payment_id',
 public.get_or_create_registered_customer_paymongo_payment('00000000-0000-4000-8000-000000258301')->>'payment_id','explicit idempotent preparation reuses the same pending payment');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000258301'),1::bigint,'no duplicate payment preparation');
SELECT is((SELECT amount FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000258301'),1000.01::numeric,'authoritative locked quote amount unchanged');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at,created_at)
SELECT '00000000-0000-4000-8000-000000259302',branch,'00000000-0000-4000-8000-000000258010','book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
'{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()-interval '25 hours',now()-interval '25 hours' FROM backend258_branch;
CREATE FUNCTION pg_temp.payment_for(p_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN PERFORM public.get_or_create_registered_customer_paymongo_payment(p_id); RETURN '{"success":true}'::jsonb;
EXCEPTION WHEN OTHERS THEN RETURN jsonb_build_object('sqlstate',SQLSTATE); END $f$;
GRANT EXECUTE ON FUNCTION pg_temp.payment_for(uuid) TO authenticated;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(pg_temp.payment_for('00000000-0000-4000-8000-000000259302') ? 'sqlstate','expired locked Registered quotation cannot create a payment');
SELECT ok(pg_temp.payment_for('00000000-0000-4000-8000-000000258101') ? 'sqlstate','unlocked Registered draft cannot create a payment');
SELECT ok(pg_temp.payment_for('00000000-0000-4000-8000-000000258102') ? 'sqlstate','Registered payment RPC does not admit Guest submissions');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id IN ('00000000-0000-4000-8000-000000259302','00000000-0000-4000-8000-000000258101','00000000-0000-4000-8000-000000258102')),0::bigint,'rejected expired/unlocked/Guest payment attempts leave no payment');
SELECT ok(NOT has_table_privilege('authenticated','public.order_submissions','UPDATE'),'no browser table UPDATE grant');
SELECT ok(NOT has_table_privilege('service_role','public.order_submissions','UPDATE'),'no blanket service UPDATE grant');
SELECT is((SELECT pg_get_expr(polwithcheck,polrelid) FROM pg_policy WHERE polname='retention_registered_locked_parent_lock' AND polrelid='public.order_submissions'::regclass),'false','new policy supplies no positive WITH CHECK');
SELECT ok((SELECT polcmd='w' AND polpermissive AND polroles=ARRAY['swiftpress_function_owner'::regrole::oid] FROM pg_policy WHERE polname='retention_registered_locked_parent_lock' AND polrelid='public.order_submissions'::regclass),'only the existing owner receives UPDATE row visibility');
SELECT ok((SELECT NOT polpermissive FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'),'Manual restrictive policy preserved');
SELECT ok(NOT EXISTS(SELECT 1 FROM compat259_functions b FULL JOIN (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace)p USING(oid) WHERE p.metadata IS DISTINCT FROM b.metadata),'all public function bodies/metadata/grants unchanged');
SELECT ok(NOT EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM compat259_members) UNION ALL (SELECT * FROM compat259_members EXCEPT SELECT * FROM pg_auth_members)),'temporary test membership fully restored');
SELECT ok(NOT EXISTS(SELECT 1 FROM compat259_policies b FULL JOIN pg_policy p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata),'all policy definitions unchanged by test');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled),'no retention control activation');
SELECT * FROM finish();
ROLLBACK;
