-- Disposable-local synthetic cancellation lifecycle verification. Never calls Storage DELETE or a provider.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031101'||n)::uuid,'authenticated','authenticated','backend-311-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000311112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000311012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311012"}',true);
CREATE TEMP TABLE backend311_branch(branch uuid);
GRANT SELECT,INSERT ON backend311_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend311_branch SELECT public.create_branch_with_invited_admin('Backend 311 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000311013','Synthetic branch admin','00000000-0000-4000-8000-000000311112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000311013',branch,
 '00000000-0000-4000-8000-000000311112','00000000-0000-4000-8000-000000311211',action)
 FROM backend311_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000311013',branch,
 '00000000-0000-4000-8000-000000311112','00000000-0000-4000-8000-000000311212','login') FROM backend311_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000311010','authenticated','authenticated','backend311@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000311010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend311_branch);


CREATE TEMP TABLE exit311_ids(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON exit311_ids TO authenticated,service_role;
GRANT SELECT ON exit311_ids TO swiftpress_registered_order_owner;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'draft',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'book_binding');
SELECT is(public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='draft')),'active','new Registered order opens');
SELECT lives_ok($$SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='draft'),'00000000-0000-4000-8000-000000311111',NULL,'join')$$,'first tab joins');
SELECT lives_ok($$SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='draft'),'00000000-0000-4000-8000-000000311112',NULL,'join')$$,'another device joins independently');
SELECT is(public.request_customer_order_cancellation((SELECT id FROM exit311_ids WHERE label='draft')),'accepted','explicit cancellation accepted while participants active');
SELECT is(public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='draft')),'closed','closed setup cannot be resumed');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
CREATE TEMP TABLE exit311_claim AS SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid') AS value;
SELECT is((SELECT value->>'submission_id' FROM exit311_claim),(SELECT id::text FROM exit311_ids WHERE label='draft'),'worker claims explicit cancellation');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),'[]'),true,'empty unpaid setup cancels durably');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=(SELECT id FROM exit311_ids WHERE label='draft')),'expired','cancelled setup is terminal');
SELECT ok(public.customer_order_cancelled((SELECT id FROM exit311_ids WHERE label='draft')),'confirmed cancellation qualifies cleanup');
SELECT ok(NOT has_function_privilege('anon','public.open_customer_order_session(uuid,uuid)','EXECUTE'),'anonymous cannot bypass customer authorization');
SELECT ok(NOT has_function_privilege('authenticated','public.finish_customer_order_cancellation(uuid,jsonb)','EXECUTE'),'customer cannot manufacture payment finality');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_customer_exit','USAGE'),'service cannot directly edit private cancellation state');

-- Synthetic locked Book Binding setups exercise the real payment-selection and
-- finalization contracts; no provider, customer data or storage writes are used.
CREATE FUNCTION pg_temp.exit311_setup(p_guest boolean,p_number integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); gid uuid:=gen_random_uuid(); fid uuid:=gen_random_uuid();
BEGIN
 IF p_guest THEN INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
 VALUES(gid,(SELECT branch FROM backend311_branch),extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '1 hour'); END IF;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,configuration_locked_at)
 VALUES(sid,(SELECT branch FROM backend311_branch),CASE WHEN NOT p_guest THEN '00000000-0000-4000-8000-000000311010'::uuid END,
 CASE WHEN p_guest THEN gid END,'book_binding',CASE WHEN p_guest THEN 'walk_in'::public.order_type ELSE 'registered'::public.order_type END,
 'payment_pending','a4',1,10,100,0,0,100,'{"version":1,"service_code":"book_binding","locked_total_amount":"100.00","locked_at":"2026-12-07T00:00:00Z"}',now(),now());
 INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
 VALUES(fid,sid,1,CASE WHEN p_guest THEN 'walk_in_temporary'::public.storage_scope ELSE 'registered'::public.storage_scope END,
 'synthetic.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files',
 CASE WHEN p_guest THEN 'walk-in/'||gid::text ELSE 'registered/00000000-0000-4000-8000-000000311010' END||'/'||sid::text||'/1',10,'valid');
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount,metadata)
 VALUES(sid,'book_binding_base','book_binding','Synthetic',1,100,'{}');
 RETURN sid;
END $f$;
INSERT INTO exit311_ids SELECT 'registered-payment',pg_temp.exit311_setup(false,1);
INSERT INTO exit311_ids SELECT 'guest-online',pg_temp.exit311_setup(true,2);
INSERT INTO exit311_ids SELECT 'guest-cash',pg_temp.exit311_setup(true,3);
INSERT INTO exit311_ids SELECT 'guest-counter',pg_temp.exit311_setup(true,4);
CREATE TEMP TABLE exit311_payments(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON exit311_payments TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='registered-payment')),'active','locked Registered payment remains an active setup');
INSERT INTO exit311_payments SELECT 'registered-payment',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM exit311_ids WHERE label='registered-payment'))->>'payment_id')::uuid;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
CREATE FUNCTION pg_temp.exit311_request(p_payment uuid) RETURNS jsonb LANGUAGE sql AS $f$
 SELECT jsonb_build_object('paymentId',p.id,'submissionId',p.submission_id,'idempotencyKey',p.idempotency_key,
 'amountCentavos',(p.amount*100)::bigint,'serviceDisplayName','Book Binding',
 'successUrl','https://swiftpress.example.invalid/success','cancelUrl','https://swiftpress.example.invalid/cancel') FROM public.payments p WHERE id=p_payment
$f$;
SELECT is(public.begin_customer_checkout(id,pg_temp.exit311_request(id)),'started','original checkout request journals before dispatch') FROM exit311_payments WHERE label='registered-payment';
SELECT is(public.record_customer_checkout(id,'rejected'),true,'definitive pre-collection rejection is recorded') FROM exit311_payments WHERE label='registered-payment';
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version) SELECT f.id,'book_binding','queued','synthetic311' FROM public.order_files f WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='registered-payment');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.request_customer_order_cancellation((SELECT id FROM exit311_ids WHERE label='registered-payment')),'accepted','unpaid locked Registered checkout accepts cancel');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),jsonb_build_array(jsonb_build_object('payment_id',(SELECT id FROM exit311_payments WHERE label='registered-payment'),'state','unknown'))),true,'unknown observation is durably deferred');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=(SELECT id FROM exit311_ids WHERE label='registered-payment')),'payment_pending','unknown payment cannot authorize cancellation');
-- Explicit re-request does not reset an in-flight/retry lease. Advance only the
-- synthetic private next-attempt clock using its existing owner for this fixture.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
UPDATE swiftpress_customer_exit.sessions SET next_attempt_at=clock_timestamp() WHERE state='requested';
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),jsonb_build_array(jsonb_build_object('payment_id',(SELECT id FROM exit311_payments WHERE label='registered-payment'),'state','noncollectible'))),true,'definitively rejected checkout cancels');
SELECT is((SELECT status::text FROM public.payments WHERE id=(SELECT id FROM exit311_payments WHERE label='registered-payment')),'expired','pending financial attempt expires without deleting history');
SELECT is((SELECT a.error_code FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=(SELECT id FROM exit311_ids WHERE label='registered-payment')),'canceled','cancellation retires queued analysis');
INSERT INTO exit311_payments SELECT i.label,(public.select_guest_payment(s.guest_session_id,repeat('a',64),s.id,
 CASE i.label WHEN 'guest-online' THEN 'gcash_online'::public.payment_method WHEN 'guest-cash' THEN 'cash'::public.payment_method ELSE 'gcash_counter'::public.payment_method END)->>'payment_id')::uuid
 FROM exit311_ids i JOIN public.order_submissions s ON s.id=i.id WHERE i.label LIKE 'guest-%';
SELECT is(public.open_customer_order_session(s.id,s.guest_session_id),'active','online-only Guest Pending shell is cancellable') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-online');
SELECT is(public.request_customer_order_cancellation(s.id,s.guest_session_id),'protected','Cash and counter GCash are submitted orders') FROM public.order_submissions s JOIN exit311_ids i ON i.id=s.id WHERE i.label IN ('guest-cash','guest-counter');
SELECT is(public.begin_customer_checkout(id,pg_temp.exit311_request(id)),'started','Guest checkout journals original request') FROM exit311_payments WHERE label='guest-online';
SELECT is(public.record_customer_checkout(id,'attached','cs_exit311'),true,'Guest handoff is protected during online payment') FROM exit311_payments WHERE label='guest-online';
SELECT lives_ok($$SELECT public.attach_guest_paymongo_checkout(s.guest_session_id,repeat('a',64),p.id,'cs_exit311','https://checkout.paymongo.com/cs_exit311') FROM public.payments p JOIN public.order_submissions s ON s.id=p.submission_id WHERE p.id=(SELECT id FROM exit311_payments WHERE label='guest-online')$$,'Guest provider identity attaches through existing authority');
SELECT is(public.request_customer_order_cancellation(s.id,s.guest_session_id),'accepted','unpaid Guest online shell accepts explicit cancel') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-online');

TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),jsonb_build_array(jsonb_build_object('payment_id',(SELECT id FROM exit311_payments WHERE label='guest-online'),'checkout_id','cs_exit311','state','noncollectible'))),true,'provider-expired unpaid Guest shell cancels');
SELECT ok((SELECT closed_at IS NOT NULL AND closure_actor IS NULL AND closure_approval_reference='customer-unsubmitted-cancellation' FROM public.orders WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')),'automatic closure preserves evidence without inventing a Human actor');
SELECT is((SELECT count(*) FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE o.submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')),0::bigint,'cancelled Guest shell never enters production queue');

DO $temp$ DECLARE ns name; BEGIN SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema(); EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns); END $temp$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.exit311_classify(p_path text) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$ SELECT swiftpress_file_retention.classify(p_path) $f$;
GRANT EXECUTE ON FUNCTION pg_temp.exit311_classify(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT is(pg_temp.exit311_classify((SELECT original_object_path FROM public.order_files WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')))->>'classification','expired_draft','Guest online cancellation reaches existing retention classification');
SELECT is(pg_temp.exit311_classify((SELECT original_object_path FROM public.order_files WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')))->>'deletion_ready','false','missing exact writer finality cannot authorize Guest storage deletion');
SELECT is(pg_temp.exit311_classify((SELECT original_object_path FROM public.order_files WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='registered-payment')))->>'classification','expired_draft','locked Registered cancellation reaches existing retention classification');
SELECT is(pg_temp.exit311_classify((SELECT original_object_path FROM public.order_files WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='registered-payment')))->>'deletion_ready','false','Registered cleanup retains exact writer proof requirement');
SELECT lives_ok($$SELECT public.confirm_paymongo_payment((SELECT id FROM exit311_payments WHERE label='guest-online'),'cs_exit311','pay_exit311late',10000,now(),'evt_exit311late',false)$$,'late signed receipt uses exceptional-payment accounting');
SELECT is((SELECT status::text FROM public.orders WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')),'pending','late payment never reopens production');
SELECT ok((SELECT closed_at IS NOT NULL FROM public.orders WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-online')),'late signed receipt leaves cancelled Guest order closed');

-- A signed paid callback can win BEFORE cancellation finalizes. Guest's existing
-- finalizer updates the order before its payment; the parent lock is authority.
INSERT INTO exit311_ids SELECT 'guest-paid-race',pg_temp.exit311_setup(true,5);
INSERT INTO exit311_payments SELECT 'guest-paid-race',(public.select_guest_payment(s.guest_session_id,repeat('a',64),s.id,'gcash_online')->>'payment_id')::uuid
 FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race');
SELECT is(public.open_customer_order_session(s.id,s.guest_session_id),'active','new Guest payment opens independently') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race');
SELECT is(public.begin_customer_checkout(id,pg_temp.exit311_request(id)),'started','second Guest request has independent payment journal') FROM exit311_payments WHERE label='guest-paid-race';
SELECT public.record_customer_checkout(id,'attached','cs_exit311paid') FROM exit311_payments WHERE label='guest-paid-race';
SELECT public.attach_guest_paymongo_checkout(s.guest_session_id,repeat('a',64),p.id,'cs_exit311paid','https://checkout.paymongo.com/cs_exit311paid')
 FROM public.payments p JOIN public.order_submissions s ON s.id=p.submission_id WHERE p.id=(SELECT id FROM exit311_payments WHERE label='guest-paid-race');
SELECT public.request_customer_order_cancellation(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race');
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT throws_ok($$SELECT public.confirm_paymongo_payment((SELECT id FROM exit311_payments WHERE label='guest-paid-race'),'cs_exit311paid','pay_exit311invalid',9999,now(),'evt_exit311invalid',false)$$,'55000',NULL,'invalid amount cannot defeat cancellation intent');
SELECT is(public.open_customer_order_session(s.id,s.guest_session_id),'closed','rejected callback leaves intent unchanged') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race');
SELECT lives_ok($$SELECT public.confirm_paymongo_payment((SELECT id FROM exit311_payments WHERE label='guest-paid-race'),'cs_exit311paid','pay_exit311paid',10000,now(),'evt_exit311paid',false)$$,'valid signed callback wins unresolved cancellation');
SELECT is((SELECT status::text FROM public.orders WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race')),'confirmed','paid race preserves production order');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),'[]'),false,'stale cancellation claim cannot reverse successful callback');
SELECT is(public.open_customer_order_session(s.id,s.guest_session_id),'protected','paid order retains existing tracking authority') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-paid-race');
SELECT is(public.customer_checkout_open((SELECT id FROM exit311_ids WHERE label='guest-paid-race')),true,'submitted paid order keeps balance-payment admission');
SELECT ok(NOT public.customer_order_cancelled((SELECT id FROM exit311_ids WHERE label='guest-paid-race')),'paid order never qualifies for draft cleanup');

-- Browser-facing calls cannot act as another customer or Guest session.
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311013"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_customer_order_cancellation((SELECT id FROM exit311_ids WHERE label='registered-payment'))$$,'42501',NULL,'Branch Admin cannot impersonate a customer');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT throws_ok($$SELECT public.request_customer_order_cancellation((SELECT id FROM exit311_ids WHERE label='guest-cash'),'00000000-0000-4000-8000-000000311999')$$,'42501',NULL,'a different Guest session cannot cancel another Guest order');

SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'active-multi',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'book_binding');
SELECT public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='active-multi'));
CREATE TEMP TABLE exit311_generation AS SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='active-multi'),'00000000-0000-4000-8000-000000311211',NULL,'join') AS value;
SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='active-multi'),'00000000-0000-4000-8000-000000311212',NULL,'join');
SELECT throws_ok($$SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='active-multi'),'00000000-0000-4000-8000-000000311211','00000000-0000-4000-8000-000000311999','renew')$$,'PT409',NULL,'stale tab generation cannot mutate current participant');
SELECT lives_ok($$SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='active-multi'),'00000000-0000-4000-8000-000000311211',(SELECT (value->>'generation')::uuid FROM exit311_generation),'close')$$,'tab close is only a hint and cannot cancel another device');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT is(public.claim_customer_order_cancellation('https://swiftpress.example.invalid'),NULL::jsonb,'other active devices and refresh grace prevent automatic cancellation');
SELECT is((SELECT status::text FROM public.order_submissions WHERE id=(SELECT id FROM exit311_ids WHERE label='active-multi')),'draft','active order remains usable');

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000311014','authenticated','authenticated','other311@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000311014','Other customer','customer',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311014"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'other-account',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'book_binding');
SELECT public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='other-account'));
SELECT throws_ok($$SELECT public.customer_order_participation((SELECT id FROM exit311_ids WHERE label='active-multi'),'00000000-0000-4000-8000-000000311211',NULL,'join')$$,'42501',NULL,'different account cannot join the original account draft');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'logout-second',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'photo_print');
SELECT public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='logout-second'));
SELECT is((public.cancel_registered_customer_drafts_for_logout(10)->>'accepted')::integer,2,'logout retains the approved account-wide cancellation rule');
SELECT is(public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='active-multi')),'closed','logout closes own active draft across devices');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311014"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='other-account')),'active','another account ordering session is unaffected by logout');
RESET ROLE;

-- Eligibility is service-neutral: actual public creation covers every currently
-- approved Registered service and all four approved Guest service choices.
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'service-'||code,public.create_registered_customer_submission((SELECT branch FROM backend311_branch),code) FROM public.public_service_catalog WHERE allows_registered_orders;
SELECT is(public.open_customer_order_session(id),'active','Registered '||label||' participates') FROM exit311_ids WHERE label LIKE 'service-%';
SELECT is(public.request_customer_order_cancellation(id),'accepted','Registered '||label||' cancels') FROM exit311_ids WHERE label LIKE 'service-%';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
CREATE TEMP TABLE exit311_guests(id uuid,service text);
INSERT INTO exit311_guests SELECT gen_random_uuid(),code FROM public.services WHERE is_active AND allows_walk_in_orders;
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
 SELECT id,(SELECT branch FROM backend311_branch),extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '1 hour' FROM exit311_guests;
INSERT INTO exit311_ids SELECT 'guest-service-'||service,public.create_guest_submission(id,repeat('a',64),service) FROM exit311_guests;
SELECT is(public.open_customer_order_session(s.id,s.guest_session_id),'active','Guest '||i.label||' participates') FROM exit311_ids i JOIN public.order_submissions s ON s.id=i.id WHERE i.label LIKE 'guest-service-%';
SELECT is(public.request_customer_order_cancellation(s.id,s.guest_session_id),'accepted','Guest '||i.label||' cancels') FROM exit311_ids i JOIN public.order_submissions s ON s.id=i.id WHERE i.label LIKE 'guest-service-%';

INSERT INTO exit311_ids SELECT 'guest-failed',pg_temp.exit311_setup(true,6);
INSERT INTO exit311_payments SELECT 'guest-failed',(public.select_guest_payment(s.guest_session_id,repeat('a',64),s.id,'gcash_online')->>'payment_id')::uuid FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-failed');
SELECT public.open_customer_order_session(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-failed');
SELECT public.begin_customer_checkout(id,pg_temp.exit311_request(id)) FROM exit311_payments WHERE label='guest-failed';
SELECT public.record_customer_checkout(id,'attached','cs_exit311failed') FROM exit311_payments WHERE label='guest-failed';
SELECT public.attach_guest_paymongo_checkout(s.guest_session_id,repeat('a',64),p.id,'cs_exit311failed','https://checkout.paymongo.com/cs_exit311failed') FROM public.payments p JOIN public.order_submissions s ON s.id=p.submission_id WHERE p.id=(SELECT id FROM exit311_payments WHERE label='guest-failed');
UPDATE public.payments SET status='failed',failed_at=clock_timestamp() WHERE id=(SELECT id FROM exit311_payments WHERE label='guest-failed');
SELECT is(public.request_customer_order_cancellation(s.id,s.guest_session_id),'accepted','failed online attempt still permits cancellation of the unpaid Guest shell') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='guest-failed');

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
UPDATE swiftpress_customer_exit.sessions SET next_attempt_at=clock_timestamp()+interval '1 hour' WHERE state='requested' AND submission_id<>(SELECT submission_id FROM public.payments WHERE provider_reference='cs_exit311failed');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.record_customer_checkout_recovery((SELECT (value->>'claim_id')::uuid FROM exit311_claim),(SELECT id FROM exit311_payments WHERE label='guest-failed'),'cs_exit311failed',NULL),true,'failed public attempt retains the same provider identity for reconciliation');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),jsonb_build_array(jsonb_build_object('payment_id',(SELECT id FROM exit311_payments WHERE label='guest-failed'),'checkout_id','cs_exit311failed','state','noncollectible'))),true,'failed online attempt cancels after provider noncollectibility is established');
SELECT ok((SELECT closed_at IS NOT NULL FROM public.orders WHERE submission_id=(SELECT id FROM exit311_ids WHERE label='guest-failed')),'failed unpaid Guest shell is closed cleanly');

SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000311010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO exit311_ids SELECT 'automatic',public.create_registered_customer_submission((SELECT branch FROM backend311_branch),'book_binding');
SELECT public.open_customer_order_session((SELECT id FROM exit311_ids WHERE label='automatic'));
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
UPDATE swiftpress_customer_exit.sessions SET disconnect_after=clock_timestamp()-interval '1 second' WHERE state='active' AND submission_id=(SELECT id FROM exit311_ids WHERE label='automatic');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is((SELECT value->>'submission_id' FROM exit311_claim),(SELECT id::text FROM exit311_ids WHERE label='automatic'),'confirmed disconnection without participants is claimed automatically');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),'[]'),true,'automatic abandonment cancels unpaid setup without needing browser delivery');

INSERT INTO exit311_ids SELECT 'provider-paid',pg_temp.exit311_setup(true,7);
INSERT INTO exit311_payments SELECT 'provider-paid',(public.select_guest_payment(s.guest_session_id,repeat('a',64),s.id,'gcash_online')->>'payment_id')::uuid FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='provider-paid');
SELECT public.open_customer_order_session(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='provider-paid');
SELECT public.request_customer_order_cancellation(s.id,s.guest_session_id) FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='provider-paid');
TRUNCATE exit311_claim;
INSERT INTO exit311_claim SELECT public.claim_customer_order_cancellation('https://swiftpress.example.invalid');
SELECT is(public.finish_customer_order_cancellation((SELECT (value->>'claim_id')::uuid FROM exit311_claim),jsonb_build_array(jsonb_build_object('payment_id',(SELECT id FROM exit311_payments WHERE label='provider-paid'),'state','paid'))),true,'provider-paid observation protects unresolved signed callback');
SELECT is(public.request_customer_order_cancellation(s.id,s.guest_session_id),'protected','paid provider observation must never report cancellation accepted') FROM public.order_submissions s WHERE s.id=(SELECT id FROM exit311_ids WHERE label='provider-paid');
SELECT is((SELECT status::text FROM public.payments WHERE id=(SELECT id FROM exit311_payments WHERE label='provider-paid')),'pending','provider read alone never confirms payment without signed callback');
SELECT * FROM finish();
ROLLBACK;
