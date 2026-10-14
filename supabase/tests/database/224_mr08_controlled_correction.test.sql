BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_224_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_224_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_224_branches,capacity_224_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_224_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 224 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 224 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_224_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_224_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_224_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000224099';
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
    VALUES(v_order,'MR08-224-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 224 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_224_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000224099','authenticated','authenticated','customer@capacity-224.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000224099','Capacity 224 Customer','customer',true);
SELECT pg_temp.capacity_224_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_224_branches WHERE label='A');



SELECT pg_temp.capacity_224_branch('B');
-- Reuse the sole active Super Admin without changing any existing profile.
-- A synthetic fallback is created only in this rollback-only fixture when none exists.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT '00000000-0000-0000-0000-000000224098'::uuid,'authenticated','authenticated','super@mr08-224.invalid','',now(),'{}','{}',now(),now()
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
INSERT INTO public.profiles(id,full_name,role,is_active)
SELECT '00000000-0000-0000-0000-000000224098'::uuid,'MR08 synthetic Super Admin','super_admin',true
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);

SELECT pg_temp.capacity_224_order('A','close','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.capacity_224_order('A','legacy','book_binding','registered','standard','confirmed',NULL);
UPDATE public.orders SET closed_at=now()-interval '1 day',closure_actor=(SELECT admin_id FROM capacity_224_branches WHERE label='A'),closure_approval_reference='Historic-224' WHERE id=(SELECT order_id FROM capacity_224_orders WHERE label='legacy');
SELECT pg_temp.capacity_224_order('A','stop','book_binding','registered','standard','processing',2,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','done','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
UPDATE public.orders SET status='completed',completed_at=now() WHERE id=(SELECT order_id FROM capacity_224_orders WHERE label='done');
SELECT pg_temp.capacity_224_order('A','confirmed','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.capacity_224_order('A','processing','book_binding','registered','standard','processing',4,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','ready','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','cash','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','gcash','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','late','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','legacybalance','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_224_order('A','claimclose','book_binding','walk_in','standard','ready_for_claiming',NULL,now()-interval '1 minute');
CREATE TEMP TABLE correction_224_ids(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON correction_224_ids TO authenticated,service_role;
ALTER TABLE public.payments DISABLE TRIGGER USER;
UPDATE public.order_submissions SET quantity=10,payment_arrangement='installments',calculation_snapshot=jsonb_build_object('locked_total_amount',total_amount::text)
 WHERE id IN(SELECT submission_id FROM public.orders WHERE id IN(SELECT order_id FROM capacity_224_orders WHERE label IN('confirmed','processing','ready','cash','gcash','late','legacybalance')));
UPDATE public.orders SET quantity=10 WHERE id IN(SELECT order_id FROM capacity_224_orders WHERE label IN('confirmed','processing','ready','cash','gcash','late','legacybalance'));
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,paid_at,installment_kind,metadata)
 SELECT o.submission_id,o.id,o.branch_id,'gcash_online','successful',5,'paymongo','cs_224'||f.label,'deposit224:'||f.label,now(),'deposit',
 jsonb_build_object('provider_payment_id','pay_224'||f.label,'provider_event_id','evt_224'||f.label,'livemode',false,'verified_at',now())
 FROM capacity_224_orders f JOIN public.orders o ON o.id=f.order_id WHERE f.label IN('confirmed','processing','ready','cash','gcash','late','legacybalance');
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
 SELECT o.submission_id,o.id,o.branch_id,'cash','successful',10,'claimclose224',now() FROM public.orders o WHERE o.id=(SELECT order_id FROM capacity_224_orders WHERE label='claimclose');
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,installment_kind,metadata)
 SELECT o.submission_id,o.id,o.branch_id,'gcash_online','pending',5,'paymongo','cs_224oldBalance','oldbalance224','balance','{"provider_api_version":"v2","checkout_url":"https://checkout.paymongo.com/224oldBalance"}'
 FROM public.orders o WHERE o.id=(SELECT order_id FROM capacity_224_orders WHERE label='legacybalance');
INSERT INTO correction_224_ids SELECT 'old-balance',id FROM public.payments WHERE idempotency_key='oldbalance224';
ALTER TABLE public.claim_tokens DISABLE TRIGGER USER;
INSERT INTO public.claim_tokens(order_id,generation_number,token_hash,encrypted_token,token_fingerprint,generated_by)
 SELECT order_id,1,repeat('a',64),'Synthetic rollback-only encrypted token','synthetic224',(SELECT admin_id FROM capacity_224_branches WHERE label='A') FROM capacity_224_orders WHERE label='claimclose';
ALTER TABLE public.claim_tokens ENABLE TRIGGER USER;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
INSERT INTO correction_224_ids VALUES('cash-request',gen_random_uuid());
INSERT INTO correction_224_ids SELECT 'super-admin',id FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'41 application tables retained');
SELECT ok(NOT has_function_privilege('anon','public.close_mr08_order_with_reason(uuid,text,boolean)','EXECUTE'),'anonymous cannot close');
SELECT ok(NOT has_function_privilege('service_role','public.close_mr08_order_with_reason(uuid,text,boolean)','EXECUTE'),'gateway cannot impersonate closing staff');
SELECT ok(NOT has_table_privilege('authenticated','public.orders','UPDATE'),'browser has no broad order mutation');
INSERT INTO correction_224_ids SELECT f.label||'-submission',o.submission_id FROM capacity_224_orders f JOIN public.orders o ON o.id=f.order_id;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000224099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM correction_224_ids WHERE label='confirmed-submission')),'55000','SwiftPress balance is not collectible','Confirmed cannot initiate online balance');
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM correction_224_ids WHERE label='processing-submission')),'55000','SwiftPress balance is not collectible','Processing cannot initiate online balance');
SELECT lives_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM correction_224_ids WHERE label='ready-submission')),'provider-proven successful deposit satisfies the deployed finality contract for Ready balance initiation');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),'Abandoned'),'42501','SwiftPress closure requires an authorized active administrator','customer cannot close');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_224_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),'Abandoned'),'42501','SwiftPress closure requires an authorized active administrator','other branch cannot close');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',gen_random_uuid()),'42501','SwiftPress balance collection requires the assigned active Branch Admin','other branch cannot collect');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_224_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),' '),'22023','A business closure reason is required','empty reason fails');
SELECT throws_ok(format('SELECT public.close_mr08_order(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),'External substitute'),'55000','New closures require the independent closure reason contract','legacy RPC cannot open a new approval-based closure');
SELECT is((public.close_mr08_order((SELECT order_id FROM capacity_224_orders WHERE label='legacy'),'Historic-224',false)->>'already_closed')::boolean,true,'historic legacy closure retry preserved');
SELECT is(public.get_mr08_order_financial_state((SELECT order_id FROM capacity_224_orders WHERE label='legacy'))->>'closure_approval_reference','Historic-224','historic reference retained unchanged');

SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='stop'),'Abandoned'),'55000','Physical production safe-stop confirmation is required','Processing needs physical safe stop');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,true)',(SELECT order_id FROM capacity_224_orders WHERE label='done'),'Abandoned'),'55000','Released orders cannot be closed','Completed cannot close');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),'Customer abandoned order'),'Branch Admin independently closes without external approval');
SELECT is(public.get_mr08_order_financial_state((SELECT order_id FROM capacity_224_orders WHERE label='close'))->>'closure_reason','Customer abandoned order','reason is projected');
SELECT is(public.get_mr08_order_financial_state((SELECT order_id FROM capacity_224_orders WHERE label='close'))->>'closure_approval_reference',NULL::text,'no fake approval reference');
SELECT is(public.get_mr08_order_financial_state((SELECT order_id FROM capacity_224_orders WHERE label='close'))->>'contract_version','2','versioned financial projection');
SELECT is((public.close_mr08_order_with_reason((SELECT order_id FROM capacity_224_orders WHERE label='close'),'Customer abandoned order',false)->>'already_closed')::boolean,true,'same reason closure retry idempotent');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='close'),'Different reason'),'PT409','SwiftPress closure evidence is immutable','closure reason immutable');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,true)',(SELECT order_id FROM capacity_224_orders WHERE label='stop'),'Production safely stopped'),'safe-stop closure succeeds');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='claimclose'),'Customer abandoned collection'),'PT409','Only Confirmed or Processing orders can be cancelled; refresh the order','Ready walk-in cancellation is denied by the October 14 policy');
RESET ROLE;
SELECT is((SELECT closure_actor FROM public.orders WHERE id=(SELECT order_id FROM capacity_224_orders WHERE label='close')),(SELECT admin_id FROM capacity_224_branches WHERE label='A'),'assigned actor retained');
SELECT ok((SELECT closed_at IS NOT NULL FROM public.orders WHERE id=(SELECT order_id FROM capacity_224_orders WHERE label='close')),'closure timestamp retained');
SELECT ok((SELECT physical_safe_stop_at IS NOT NULL AND physical_safe_stop_actor=closure_actor FROM public.orders WHERE id=(SELECT order_id FROM capacity_224_orders WHERE label='stop')),'safe-stop actor and time retained');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM capacity_224_orders WHERE label='close') AND reason='Cancelled — Not Fulfilled; reason: Customer abandoned order'),1::bigint,'one auditable closure history event');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id IN(SELECT order_id FROM capacity_224_orders WHERE label IN('close','stop')) AND removed_at IS NULL),'closed queues removed');
SELECT ok((SELECT status='active' AND encrypted_token IS NOT NULL AND invalidated_at IS NULL FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM capacity_224_orders WHERE label='claimclose')),'denied Ready cancellation retains existing claim material');
SELECT throws_ok(format('UPDATE public.orders SET closure_reason=%L WHERE id=%L','Changed',(SELECT order_id FROM capacity_224_orders WHERE label='close')),'55000','SwiftPress closed order is permanent','closed row immutable');
-- Synthetic documented resolution is only a fixture for independent admission tests; Gate B has no exemption.
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_224_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
RESET ROLE;
INSERT INTO correction_224_ids SELECT f.label||'-deposit',p.id FROM capacity_224_orders f JOIN public.payments p ON p.order_id=f.order_id WHERE f.label IN('confirmed','processing','ready','cash','gcash','late','legacybalance') AND p.installment_kind='deposit';
SET LOCAL ROLE authenticated;
SELECT public.resolve_mr08_paymongo_attempt(id,'Synthetic rollback-only terminal evidence',true) FROM correction_224_ids WHERE label LIKE '%-deposit';
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='confirmed'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','Confirmed cannot collect counter balance');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='processing'),'gcash_counter',gen_random_uuid()),'55000','SwiftPress balance is not collectible','Processing cannot collect counter balance');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',(SELECT id FROM correction_224_ids WHERE label='cash-request')),'Ready Cash collection succeeds');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='gcash'),'gcash_counter',gen_random_uuid()),'Ready Counter GCash collection succeeds');
SELECT is((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_224_orders WHERE label='cash'))->>'remaining_centavos')::bigint,0::bigint,'exact remaining amount settled');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',(SELECT id FROM correction_224_ids WHERE label='cash-request')),'same counter request idempotent after settlement');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','new counter request cannot collect twice');

RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000224099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM correction_224_ids WHERE label='legacybalance-submission')),'55000','SwiftPress pending payment is inconsistent','unknown old balance initiation cannot be resumed as newly authorized');
SELECT throws_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM correction_224_ids WHERE label='old-balance'),'cs_224oldBalance','https://checkout.paymongo.com/224oldBalance'),'55000','Balance checkout requires Ready for Claiming authorization','old unattested initiation cannot attach');
INSERT INTO correction_224_ids SELECT 'balance',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM correction_224_ids WHERE label='ready-submission'))->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM correction_224_ids WHERE label='balance'),'cs_224balance','https://checkout.paymongo.com/224balance'),'Ready balance checkout attaches');
INSERT INTO correction_224_ids SELECT 'late-balance',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM correction_224_ids WHERE label='late-submission'))->>'payment_id')::uuid;
SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM correction_224_ids WHERE label='late-balance'),'cs_224lateBalance','https://checkout.paymongo.com/224lateBalance');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_224_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT public.resolve_mr08_paymongo_attempt((SELECT id FROM correction_224_ids WHERE label='late-balance'),'Synthetic late-session terminal fixture',true);
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='late'),'Cancelled after authorized checkout'),'PT409','Only Confirmed or Processing orders can be cancelled; refresh the order','Ready cancellation remains denied even after documented provider resolution');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000224099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT is((public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM correction_224_ids WHERE label='ready-submission'))->>'payment_id')::uuid,(SELECT id FROM correction_224_ids WHERE label='balance'),'matching authorized checkout reuses same attempt');
RESET ROLE;
SELECT is((SELECT metadata->>'balance_authorized_order_id' FROM public.payments WHERE id=(SELECT id FROM correction_224_ids WHERE label='balance')),(SELECT order_id::text FROM capacity_224_orders WHERE label='ready'),'canonical authorization bound to order');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM correction_224_ids WHERE label='balance'),'cs_224balance','pay_224balance','evt_224balance'),'authorized exact balance signed receipt finalizes');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM correction_224_ids WHERE label='balance'),'cs_224balance','pay_224balance','evt_224repeat'),'repeated balance identity idempotent');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM correction_224_ids WHERE label='late-balance'),'cs_224lateBalance','pay_224lateBalance','evt_224lateBalance'),'authentic late funds after documented session resolution are recorded');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM correction_224_ids WHERE label='balance'),'cs_224balance','pay_224distinct','evt_224distinct'),'distinct paid funds are accounted exceptionally');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM correction_224_ids WHERE label='old-balance'),'cs_224oldBalance','pay_224oldBalance','evt_224oldBalance'),'old unattested initiation preserves authentic receipt exceptionally');

RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE metadata->>'provider_payment_id'='pay_224balance'),1::bigint,'one actual provider balance receipt');
SELECT ok((SELECT exceptional_receipt AND amount=5 FROM public.payments WHERE metadata->>'provider_payment_id'='pay_224lateBalance'),'resolved-session late receipt does not settle quotation');
SELECT ok((SELECT exceptional_receipt AND amount=5 FROM public.payments WHERE metadata->>'provider_payment_id'='pay_224distinct'),'distinct receipt preserves gross funds without extra settlement');
SELECT ok((SELECT exceptional_receipt AND amount=5 FROM public.payments WHERE metadata->>'provider_payment_id'='pay_224oldBalance'),'unattested initiation cannot ordinarily settle balance');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_224_orders WHERE label='ready') AND status='successful'),15::numeric,'gross retains deposit balance and excess');

SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM correction_224_ids WHERE label='ready-submission')),1::bigint,'no duplicate canonical order');
SELECT is((SELECT count(*) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_224_orders WHERE label='cash') AND installment_kind='balance'),1::bigint,'one immutable counter receipt');
SELECT is((SELECT metadata->>'collector_id' FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_224_orders WHERE label='cash') AND installment_kind='balance'),(SELECT admin_id::text FROM capacity_224_branches WHERE label='A'),'counter collector retained');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole),'no temporary membership leaked');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'dedicated owner has no persistent CREATE');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.close_mr08_order_with_reason(uuid,text,boolean)'::regprocedure),'swiftpress_registered_order_owner','closure retains dedicated owner');
SELECT ok((SELECT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.close_mr08_order_with_reason(uuid,text,boolean)'::regprocedure),'new closure definer and fixed search path');

ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE id=(SELECT admin_id FROM capacity_224_branches WHERE label='A');
ALTER TABLE public.profiles ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_224_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='confirmed'),'Abandoned'),'42501','SwiftPress closure requires an authorized active administrator','inactive Branch Admin cannot close');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',gen_random_uuid()),'42501','SwiftPress balance collection requires the assigned active Branch Admin','inactive Branch Admin cannot collect');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM correction_224_ids WHERE label='super-admin'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_224_orders WHERE label='cash'),'cash',gen_random_uuid()),'42501','SwiftPress balance collection requires the assigned active Branch Admin','Super Admin cannot impersonate counter collector');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_224_orders WHERE label='confirmed'),'Business closure'),'already-authorized Super Admin retains direct closure');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
