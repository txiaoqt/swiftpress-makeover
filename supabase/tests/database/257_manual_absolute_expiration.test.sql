-- Human-approved Manual automatic expiration. Isolated synthetic fixture only.
BEGIN;
DO $guard$ BEGIN IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 THEN RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000'; END IF; END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Establish a real synthetic active branch through the current onboarding contract.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025701'||n)::uuid,'authenticated','authenticated','retention-staff-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000257112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now()
 FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000257012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000257012"}',true);
CREATE TEMP TABLE retention257_branch(branch uuid);
GRANT SELECT,INSERT ON retention257_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO retention257_branch SELECT public.create_branch_with_invited_admin('Retention 257 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000257013','Synthetic branch admin','00000000-0000-4000-8000-000000257112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000257013',branch,
 '00000000-0000-4000-8000-000000257112','00000000-0000-4000-8000-000000257211',action)
 FROM retention257_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000257013',branch,
 '00000000-0000-4000-8000-000000257112','00000000-0000-4000-8000-000000257212','login') FROM retention257_branch;
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,
 '{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
 WHERE id=(SELECT branch FROM retention257_branch);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000257010','authenticated','authenticated','retention257@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000257010','Synthetic retention customer','customer',true);

CREATE TEMP TABLE manual257_ids(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON manual257_ids TO authenticated,service_role;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000257013',
 'session_id','00000000-0000-4000-8000-000000257212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000257013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO manual257_ids SELECT 'young',public.create_manual_order_submission('photo_print',gen_random_uuid());
INSERT INTO manual257_ids SELECT 'human',public.create_manual_order_submission('photo_print',gen_random_uuid());
RESET ROLE;
-- Historical creation is supplied at INSERT, never by disabling guards or moving a live deadline.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT INSERT(created_at) ON public.order_submissions TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
INSERT INTO public.order_submissions(id,branch_id,service_code,order_type,origin,initiating_branch_admin_id,creation_request_id,branch_locked_at,created_at)
 SELECT ('00000000-0000-4000-8000-00000025710'||n)::uuid,public.current_branch_id(),service,'walk_in','staff_initiated',
 '00000000-0000-4000-8000-000000257013',gen_random_uuid(),clock_timestamp()-interval '25 hours',clock_timestamp()-interval '25 hours'
 FROM unnest(ARRAY['bw_print','colored_print','book_binding','photo_print']) WITH ORDINALITY AS x(service,n);
INSERT INTO public.order_submissions(id,branch_id,service_code,order_type,origin,initiating_branch_admin_id,creation_request_id,branch_locked_at,created_at)
 VALUES('00000000-0000-4000-8000-000000257105',public.current_branch_id(),'photo_print','walk_in','staff_initiated',
 '00000000-0000-4000-8000-000000257013',gen_random_uuid(),clock_timestamp(),clock_timestamp()-interval '24 hours'+interval '8 seconds');
INSERT INTO public.order_submissions(id,branch_id,service_code,order_type,origin,initiating_branch_admin_id,creation_request_id,branch_locked_at,created_at)
 SELECT ('00000000-0000-4000-8000-0000002571'||lpad(n::text,2,'0'))::uuid,public.current_branch_id(),'photo_print','walk_in','staff_initiated',
 '00000000-0000-4000-8000-000000257013',gen_random_uuid(),clock_timestamp(),clock_timestamp()-interval '24 hours'+interval '8 seconds'
 FROM generate_series(6,10)n;
RESET ROLE;
REVOKE INSERT(created_at) ON public.order_submissions FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=clock_timestamp(),subtotal_amount=1,total_amount=1,
 calculation_snapshot='{"locked_total_amount":"1.00"}' WHERE id IN (SELECT ('00000000-0000-4000-8000-0000002571'||lpad(n::text,2,'0'))::uuid FROM generate_series(6,10)n);
INSERT INTO public.payments(id,submission_id,branch_id,method,status,amount,idempotency_key,paid_at,failed_at)
 SELECT gen_random_uuid(),('00000000-0000-4000-8000-0000002571'||lpad(n::text,2,'0'))::uuid,(SELECT branch FROM retention257_branch),'cash',
 CASE n WHEN 6 THEN 'pending'::public.payment_status WHEN 7 THEN 'successful'::public.payment_status ELSE 'failed'::public.payment_status END,
 1,'SYNTHETIC-MANUAL-257-'||n,CASE WHEN n=7 THEN clock_timestamp() END,CASE WHEN n=8 THEN clock_timestamp() END FROM generate_series(6,8)n;
INSERT INTO public.orders(order_reference,submission_id,branch_id,service_code,order_type,status,queue_lane,total_amount,pricing_snapshot,service_display_name_snapshot,confirmed_at)
 VALUES('SYNTHETIC-MANUAL-257-ORDER','00000000-0000-4000-8000-000000257109',(SELECT branch FROM retention257_branch),'photo_print','walk_in','confirmed','standard',1,'{}','Synthetic',clock_timestamp());
CREATE TEMP TABLE manual257_payment_snapshot AS SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY id)::text) AS digest FROM public.payments p;
-- A synthetic admitted Storage request remains unresolved through terminal expiry.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
INSERT INTO swiftpress_manual.capabilities(id,submission_id,branch_id,file_sequence,generation,token_digest,created_by,created_at,expires_at)
 SELECT '00000000-0000-4000-8000-000000257401',id,branch_id,1,'00000000-0000-4000-8000-000000257402',sha256('synthetic'),initiating_branch_admin_id,clock_timestamp(),clock_timestamp()+interval '10 minutes'
 FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000257105';
INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,slot_generation,writer_generation,writer_phase)
 SELECT '00000000-0000-4000-8000-000000257403',id,1,'order-files','manual/'||branch_id||'/'||id||'/1/00000000-0000-4000-8000-000000257403','registered_direct',true,sha256('synthetic'),
 '00000000-0000-4000-8000-000000257402','00000000-0000-4000-8000-000000257404','storage_started' FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000257105';
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000257013',
 'session_id','00000000-0000-4000-8000-000000257212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000257013'))::text,true);
SELECT lives_ok($$SELECT public.close_unpaid_manual_submission((SELECT id FROM manual257_ids WHERE label='human'),gen_random_uuid())$$,'existing Human abandonment remains available');
SELECT is((SELECT actor_id FROM swiftpress_manual.terminals WHERE submission_id=(SELECT id FROM manual257_ids WHERE label='human')),
 '00000000-0000-4000-8000-000000257013'::uuid,'Human terminal keeps the genuine actor');
SELECT ok(NOT has_function_privilege('anon','public.expire_manual_submission_at_deadline(uuid,uuid)','EXECUTE'),'anonymous cannot expire');
SELECT ok(NOT has_function_privilege('authenticated','public.expire_manual_submission_at_deadline(uuid,uuid)','EXECUTE'),'customers and Branch Admins cannot call System expiration');
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257101',gen_random_uuid())$$,'42501',NULL,'anonymous invocation is denied');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257101',gen_random_uuid())$$,'42501',NULL,'staff invocation is denied');
RESET ROLE;
SELECT ok(has_function_privilege('service_role','public.expire_manual_submission_at_deadline(uuid,uuid)','EXECUTE'),'service can invoke only the narrow RPC');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_file_retention','USAGE'),'service has no private schema access');
SELECT ok(NOT has_table_privilege('service_role','swiftpress_file_retention.manual_deadline_expirations','INSERT'),'service cannot forge audit receipts');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls AND NOT rolsuper FROM pg_roles WHERE rolname='swiftpress_manual_retention_owner'),'dedicated owner has no login, inheritance or RLS bypass');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='swiftpress_manual_retention_owner'::regrole OR (roleid='swiftpress_manual_retention_owner'::regrole AND (member<>'postgres'::regrole OR inherit_option OR set_option))),'no application membership or installer SET/INHERIT is retained');
SELECT ok(NOT has_column_privilege('swiftpress_manual_retention_owner','public.order_submissions','created_at','UPDATE'),'deadline authority cannot change creation');
SELECT ok(NOT has_column_privilege('swiftpress_manual_retention_owner','public.order_submissions','total_amount','UPDATE'),'deadline authority cannot change financial data');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='swiftpress_file_retention.manual_deadline_expirations'::regclass),'System audit forces RLS');
SELECT ok((SELECT NOT polpermissive FROM pg_policy WHERE polname='mr09_owner_manual_service_no_mutation'),'old Manual service policy remains restrictive');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257101',gen_random_uuid())->>'state','disabled','disabled maintenance cannot expire');
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_file_retention.control SET maintenance_enabled=true WHERE singleton;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SET LOCAL ROLE service_role;
SELECT is(public.expire_manual_submission_at_deadline((SELECT id FROM manual257_ids WHERE label='young'),gen_random_uuid())->>'state','not_due_or_terminal','young Manual is protected');
RESET ROLE;
SELECT throws_ok($$SELECT public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257101',NULL)$$,'22023','Expiration request required','request UUID is mandatory');
SELECT lives_ok($$SELECT public.coordinate_file_retention(10)$$,'coordinator uses approved Manual authority');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=('00000000-0000-4000-8000-00000025710'||n)::uuid),'expired','due Manual service expires: '||n) FROM generate_series(1,4)n;
SELECT is((SELECT count(*) FROM swiftpress_file_retention.manual_deadline_expirations),4::bigint,'one System receipt per due Manual');
SELECT ok((SELECT bool_and(actor_id IS NULL AND initiating_branch_admin_id='00000000-0000-4000-8000-000000257013' AND deadline=created_at+interval '24 hours' AND closed_at>=deadline) FROM swiftpress_file_retention.manual_deadline_expirations),'System actor NULL; staff attribution and immutable deadline recorded');
SELECT is((SELECT count(*) FROM swiftpress_manual.terminals),1::bigint,'System expiration does not fabricate Human abandonment');
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257101',gen_random_uuid())->>'state','expired','new request retry is idempotent');
SELECT is((SELECT count(*) FROM swiftpress_file_retention.manual_deadline_expirations),4::bigint,'retry never duplicates receipt');
SELECT throws_ok($$UPDATE swiftpress_file_retention.manual_deadline_expirations SET reason=reason$$,'42501',NULL,'installer has no direct audit mutation privilege');
GRANT swiftpress_manual_retention_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT USAGE ON SCHEMA extensions TO swiftpress_manual_retention_owner;
SET LOCAL ROLE swiftpress_manual_retention_owner;
SELECT throws_ok($$UPDATE swiftpress_file_retention.manual_deadline_expirations SET reason=reason$$,'55000','System Manual expiration is permanent','even the owner cannot rewrite audit');
RESET ROLE;
REVOKE swiftpress_manual_retention_owner FROM postgres GRANTED BY postgres;
SELECT throws_ok($$UPDATE public.order_submissions SET status='draft' WHERE id='00000000-0000-4000-8000-000000257101'$$,'55000','This order setup has expired','terminal Manual cannot restart');
SELECT throws_ok($$UPDATE public.order_submissions SET created_at=clock_timestamp() WHERE id='00000000-0000-4000-8000-000000257101'$$,'55000','Draft creation time is immutable','deadline cannot refresh');
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257105',gen_random_uuid())->>'state','not_due_or_terminal','boundary Manual is protected before real deadline');
SELECT pg_sleep(8.1);
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257105',gen_random_uuid())->>'state','expired','Manual becomes terminal after actual creation plus 24h');
SELECT ok((SELECT revoked_at IS NOT NULL FROM swiftpress_manual.capabilities WHERE id='00000000-0000-4000-8000-000000257401'),'System expiration revokes portal capability');
SELECT ok((SELECT writer_phase='storage_started' AND state='uncertain' AND writer_closed_at IS NULL AND registration_blocked_at IS NOT NULL FROM swiftpress_abandoned_drafts.writes WHERE attempt_id='00000000-0000-4000-8000-000000257403'),'started writer stays uncertain; only adoption closes');
SELECT is(public.expire_manual_submission_at_deadline(('00000000-0000-4000-8000-0000002571'||lpad(n::text,2,'0'))::uuid,gen_random_uuid())->>'state','expired','Manual deadline retires draft while preserving payment evidence: '||n) FROM generate_series(6,8)n;
SELECT is((SELECT md5(jsonb_agg(to_jsonb(p) ORDER BY id)::text) FROM public.payments p),(SELECT digest FROM manual257_payment_snapshot),'expiration leaves every financial record unchanged');
SELECT ok((SELECT bool_and(payment_review_required) FROM swiftpress_file_retention.manual_deadline_expirations WHERE submission_id IN (SELECT ('00000000-0000-4000-8000-0000002571'||lpad(n::text,2,'0'))::uuid FROM generate_series(6,8)n)),'payment review is explicit in immutable audit');
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257109',gen_random_uuid())->>'state','protected_order','actual submitted Manual order stays protected after draft deadline');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000257109'),'payment_pending','protected submission status is untouched');
SELECT throws_ok($$SELECT public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257110',(SELECT request_id FROM swiftpress_file_retention.manual_deadline_expirations WHERE submission_id='00000000-0000-4000-8000-000000257101'))$$,'23505',NULL,'request reuse across submissions is rejected');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000257110'),'payment_pending','failed receipt insert rolls terminal status back');
SELECT is((SELECT count(*) FROM swiftpress_file_retention.manual_deadline_expirations WHERE submission_id='00000000-0000-4000-8000-000000257110'),0::bigint,'failed expiration creates no partial audit');
SELECT is(public.expire_manual_submission_at_deadline('00000000-0000-4000-8000-000000257110',gen_random_uuid())->>'state','expired','unpaid locked quotation can expire');
SELECT ok((SELECT configuration_locked_at IS NOT NULL AND total_amount=1 AND calculation_snapshot='{"locked_total_amount":"1.00"}'::jsonb FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000257110'),'expiration preserves locked financial snapshot');
SELECT is(public.claim_file_retention_cleanup(),NULL::jsonb,'Manual expiration never activates deletion');
SELECT * FROM finish();
ROLLBACK;
