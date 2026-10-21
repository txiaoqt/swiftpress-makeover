BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_229_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_229_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_229_branches,capacity_229_orders TO authenticated,anon,service_role;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_229_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 229 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 229 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_229_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_229_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_229_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-4000-8000-000000229099';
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
    VALUES(v_order,'MR08-229-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 229 Customer',p_service,'{}',now()-interval '1 hour',
      CASE WHEN p_status<>'pending' THEN now()-interval '59 minutes' END,p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_229_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000229099','authenticated','authenticated','customer@capacity-229.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000229099','Capacity 229 Customer','customer',true);
SELECT pg_temp.capacity_229_branch('A');
SELECT pg_temp.capacity_229_branch('B');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id IN(SELECT branch_id FROM capacity_229_branches);
SELECT pg_temp.capacity_229_order('A','cancel','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.capacity_229_order('A','stop','book_binding','registered','standard','processing',2,now()-interval '1 minute');
SELECT pg_temp.capacity_229_order('A','open','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.capacity_229_order('A','walk','book_binding','walk_in','standard','confirmed',4);
SELECT pg_temp.capacity_229_order('A','unsafe','book_binding','registered','standard','confirmed',5);
SELECT pg_temp.capacity_229_order('A','ready','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_229_order('A','pending','book_binding','walk_in','standard','pending',NULL);
SELECT pg_temp.capacity_229_order('A','done','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
UPDATE public.orders SET status='completed',completed_at=now() WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='done');
SELECT pg_temp.capacity_229_order('A','legacy','book_binding','registered','standard','confirmed',NULL);
UPDATE public.orders SET closed_at='2026-10-12T16:00:00Z',closure_actor=(SELECT admin_id FROM capacity_229_branches WHERE label='A'),closure_approval_reference='Historic-229'
WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='legacy');
SELECT pg_temp.capacity_229_order('B','super','book_binding','registered','standard','confirmed',1);
CREATE TEMP TABLE ids229(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON ids229 TO authenticated,service_role;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT '00000000-0000-0000-0000-000000229098'::uuid,'authenticated','authenticated','super@229.invalid','',now(),'{}','{}',now(),now()
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
INSERT INTO public.profiles(id,full_name,role,is_active)
SELECT '00000000-0000-0000-0000-000000229098'::uuid,'MR08 229 Synthetic Super Admin','super_admin',true
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
INSERT INTO ids229 SELECT 'super-admin',id FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
INSERT INTO ids229 SELECT f.label||'-submission',o.submission_id FROM capacity_229_orders f JOIN public.orders o ON o.id=f.order_id;
INSERT INTO ids229 SELECT 'submission-only',gen_random_uuid();
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
SELECT id,(SELECT branch_id FROM capacity_229_branches WHERE label='A'),'00000000-0000-4000-8000-000000229099','colored_print','registered','payment_pending','a4',10,1,33,33,'{"locked_total_amount":"33.00"}',now()
FROM ids229 WHERE label='submission-only';
-- Synthetic deposited quotations use correct half amounts; applied snapshots stay untouched.
UPDATE public.orders SET quantity=10,total_amount=CASE WHEN order_reference='MR08-229-stop' THEN 14 WHEN order_reference='MR08-229-super' THEN 22 WHEN order_reference='MR08-229-legacy' THEN 18 ELSE total_amount END
WHERE id IN(SELECT order_id FROM capacity_229_orders WHERE label IN('cancel','stop','super','legacy'));
UPDATE public.order_submissions s SET quantity=10,payment_arrangement='installments',total_amount=o.total_amount,subtotal_amount=o.total_amount,calculation_snapshot=jsonb_build_object('locked_total_amount',o.total_amount::text)
FROM public.orders o WHERE s.id=o.submission_id AND o.id IN(SELECT order_id FROM capacity_229_orders WHERE label IN('cancel','stop','super','legacy'));
ALTER TABLE public.payments DISABLE TRIGGER USER;
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
SELECT o.submission_id,o.id,o.branch_id,'cash','successful',v.amount,'receipt229:'||f.label,v.paid::timestamptz
FROM capacity_229_orders f JOIN public.orders o ON o.id=f.order_id
JOIN (VALUES ('cancel',5::numeric,'2026-10-13T15:59:59Z'),('stop',7,'2026-10-13T16:00:00Z'),('open',10,'2026-10-13T16:00:00Z'),('legacy',9,'2026-10-13T15:59:59Z'),('super',11,'2026-10-13T16:00:00Z')) v(label,amount,paid) ON f.label=v.label;
-- A NULL order_id with an existing unique order is resolved through its submission.
UPDATE public.payments SET installment_kind='deposit' WHERE idempotency_key IN('receipt229:cancel','receipt229:stop','receipt229:legacy','receipt229:super');
UPDATE public.payments SET order_id=NULL WHERE idempotency_key='receipt229:open';
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,idempotency_key,paid_at,exceptional_receipt,metadata)
SELECT o.submission_id,o.id,o.branch_id,'gcash_online','successful',2,'paymongo','receipt229:open-extra','2026-10-13T16:00:00Z',true,
'{"provider_payment_id":"pay_229open","provider_event_id":"evt_229open","checkout_session_id":"cs_229open","livemode":false}' FROM public.orders o WHERE o.id=(SELECT order_id FROM capacity_229_orders WHERE label='open');
INSERT INTO public.payments(submission_id,branch_id,method,status,amount,provider,idempotency_key,paid_at,exceptional_receipt,metadata)
SELECT id,(SELECT branch_id FROM capacity_229_branches WHERE label='A'),'gcash_online','successful',33.01,'paymongo','receipt229:submission-only','2026-10-14T16:00:00Z',true,
'{"provider_payment_id":"pay_229wrong","provider_event_id":"evt_229wrong","checkout_session_id":"cs_229wrong","origin_attempt_id":"00000000-0000-0000-0000-000000229777","livemode":false}' FROM ids229 WHERE label='submission-only';
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,idempotency_key,paid_at,exceptional_receipt,metadata)
SELECT submission_id,id,branch_id,'gcash_online','successful',1,'paymongo','receipt229:cancelled-extra','2026-10-13T16:00:00Z',true,
'{"provider_payment_id":"pay_229closed","provider_event_id":"evt_229closed","checkout_session_id":"cs_229closed","livemode":false}' FROM public.orders WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='legacy');
-- Deliberately corrupt synthetic association: retain in gross, never choose a substitute order.
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
SELECT (SELECT id FROM ids229 WHERE label='pending-submission'),(SELECT order_id FROM capacity_229_orders WHERE label='ready'),(SELECT branch_id FROM capacity_229_branches WHERE label='A'),'gcash_counter','successful',12,'receipt229:integrity','2026-10-13T16:00:00Z';
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,metadata)
SELECT submission_id,id,branch_id,'gcash_online','pending',10,'paymongo','cs_229unsafe','attempt229:unsafe','{"provider_api_version":"v2","checkout_url":"https://checkout.paymongo.com/229unsafe"}' FROM public.orders WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='unsafe');
CREATE TEMP TABLE receipt_before229 AS SELECT id,to_jsonb(p) evidence FROM public.payments p WHERE idempotency_key LIKE 'receipt229:%';
CREATE TEMP TABLE protected_before229 AS SELECT oid,to_jsonb(p) evidence FROM pg_proc p WHERE oid IN('public.swiftpress_mr08_record_excess(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure,'public.swiftpress_start_next_standard_order(uuid,text)'::regprocedure);
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
CREATE TEMP TABLE reports229(label text PRIMARY KEY,data jsonb NOT NULL);
GRANT SELECT,INSERT ON reports229 TO authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_229_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='pending'),'reason'),'PT409','Only Confirmed or Processing orders can be cancelled; refresh the order','Pending cancellation denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='ready'),'reason'),'PT409','Only Confirmed or Processing orders can be cancelled; refresh the order','Ready cancellation denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='done'),'reason'),'55000','Released orders cannot be closed','Completed cancellation denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='stop'),'reason'),'55000','Physical production safe-stop confirmation is required','Processing requires safe stop');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='cancel'),' '),'22023','A business closure reason is required','empty reason denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='cancel'),repeat('x',501)),'22023','A business closure reason is required','overlong reason denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='super'),'reason'),'42501','SwiftPress closure requires an authorized active administrator','wrong branch denied');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='unsafe'),'reason'),'55000',NULL,'unresolved provider attempt still blocks cancellation');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='cancel'),'  Customer demand  '),'Confirmed Branch Admin cancellation succeeds');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,true)',(SELECT order_id FROM capacity_229_orders WHERE label='stop'),'Physical production stopped'),'Processing safe-stop cancellation succeeds');
SELECT is((public.close_mr08_order_with_reason((SELECT order_id FROM capacity_229_orders WHERE label='cancel'),'Customer demand',false)->>'already_closed')::boolean,true,'same-reason retry remains idempotent');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='cancel'),'other'),'PT409','SwiftPress closure evidence is immutable','conflicting retry rejected');
SELECT is((public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->>'total_count')::bigint,3::bigint,'active Confirmed count excludes new and legacy cancellations');
SELECT is((public.get_branch_admin_orders('processing',NULL,NULL,NULL,1)->>'total_count')::bigint,0::bigint,'cancelled Processing excluded from workload list');
SELECT is((public.get_branch_admin_orders('closed',NULL,NULL,NULL,1)->>'total_count')::bigint,3::bigint,'cancelled history includes original Confirmed and Processing statuses');
SELECT is(jsonb_array_length(public.get_branch_admin_orders('closed',NULL,NULL,NULL,2)->'items'),0,'cancelled pagination is bounded');
SELECT is((public.get_branch_admin_orders('closed','book_binding','registered','MR08-229-cancel',1)->>'total_count')::bigint,1::bigint,'closed search/service/type count agrees');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_admin_orders('closed',NULL,NULL,NULL,1)->'items') row WHERE row->'queue_position'<>'null'::jsonb),'cancelled history has no synthetic queue position');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_admin_orders('confirmed',NULL,NULL,NULL,1)->'items') row WHERE (row->>'queue_position')::integer<1 OR row->>'closed_at' IS NOT NULL),'open confirmed projections keep strict positions');
SELECT is(public.get_branch_admin_orders('closed',NULL,NULL,NULL,1)->'items'->2->>'id',(SELECT order_id::text FROM capacity_229_orders WHERE label='legacy'),'history sorts by cancellation descending');
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,0,'cancellation releases Processing capacity');
SELECT is(public.get_branch_standard_queue_schedule()->'items'->0->>'order_id',(SELECT order_id::text FROM capacity_229_orders WHERE label='walk'),'existing Walk-in effective fairness still controls first position');
SELECT lives_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT order_id FROM capacity_229_orders WHERE label='cancel')),'authorized cancelled detail remains readable');
INSERT INTO reports229 VALUES('branch',public.get_branch_admin_reports('2026-01-01','2027-01-01'));
INSERT INTO reports229 VALUES('day13',public.get_branch_admin_reports('2026-10-13','2026-10-13'));
INSERT INTO reports229 VALUES('day14',public.get_branch_admin_reports('2026-10-14','2026-10-14'));
INSERT INTO reports229 VALUES('day15',public.get_branch_admin_reports('2026-10-15','2026-10-15'));
RESET ROLE;
SELECT ok((SELECT status='confirmed' AND closure_reason='Customer demand' AND closure_actor=(SELECT admin_id FROM capacity_229_branches WHERE label='A') AND closed_at IS NOT NULL FROM public.orders WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='cancel')),'original status and trimmed actor/time/reason evidence preserved');
SELECT ok((SELECT status='processing' AND physical_safe_stop_at=closed_at AND physical_safe_stop_actor=closure_actor FROM public.orders WHERE id=(SELECT order_id FROM capacity_229_orders WHERE label='stop')),'safe-stop evidence preserved');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id IN(SELECT order_id FROM capacity_229_orders WHERE label IN('cancel','stop')) AND removed_at IS NULL),'cancelled active queue members removed');
SELECT throws_ok(format('UPDATE public.orders SET closed_at=NULL WHERE id=%L',(SELECT order_id FROM capacity_229_orders WHERE label='cancel')),'55000','SwiftPress closed order is permanent','cancelled record cannot reopen');
SELECT throws_ok(format('UPDATE public.orders SET closure_reason=%L WHERE id=%L','rewrite',(SELECT order_id FROM capacity_229_orders WHERE label='cancel')),'55000','SwiftPress closed order is permanent','reason cannot mutate');
SELECT ok(NOT EXISTS(SELECT 1 FROM receipt_before229 b JOIN public.payments p USING(id) WHERE b.evidence IS DISTINCT FROM to_jsonb(p)),'all original receipt bytes survive cancellations');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM ids229 WHERE label='submission-only')),0::bigint,'Test 220 semantics: no fabricated order');
SELECT ok((SELECT status='successful' AND exceptional_receipt AND amount=33.01 AND order_id IS NULL AND metadata->>'provider_payment_id'='pay_229wrong' FROM public.payments WHERE idempotency_key='receipt229:submission-only'),'Test 220 genuine receipt and provider identity remain intact');
SELECT is((SELECT data->>'reporting_contract_version' FROM reports229 WHERE label='branch'),'2','explicit reporting contract version');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'operating_collections')::numeric FROM reports229 WHERE label='branch'),10::numeric,'only open nonexceptional receipt is operating');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'cancelled_order_receipts')::numeric FROM reports229 WHERE label='branch'),22::numeric,'cancelled deposits, legacy and exceptional receipts reclassified');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'other_verified_receipts')::numeric FROM reports229 WHERE label='branch'),47.01::numeric,'open exceptional, submission-only and integrity receipts classified as other');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_verified_receipts')::numeric FROM reports229 WHERE label='branch'),79.01::numeric,'gross keeps every successful receipt exactly once');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_payment_count')::bigint FROM reports229 WHERE label='branch'),8::bigint,'gross receipt count excludes pending attempt');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'submission_only_exceptional')::numeric FROM reports229 WHERE label='branch'),33.01::numeric,'submission-only wrong amount belongs exclusively to reconciliation');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'integrity_exception')::numeric FROM reports229 WHERE label='branch'),12::numeric,'invalid nonexceptional association is never treated as ordinary revenue');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'integrity_exception_count')::bigint FROM reports229 WHERE label='branch'),1::bigint,'invalid association requires explicit investigation');
SELECT is((SELECT (data->'kpis'->>'collected_revenue')::numeric FROM reports229 WHERE label='branch'),10::numeric,'Branch KPI is operating only');
SELECT is((SELECT (data->'kpis'->>'successful_payment_count')::bigint FROM reports229 WHERE label='branch'),1::bigint,'ordinary payment count excludes cancelled and other');
SELECT is((SELECT (data->'revenue_payments'->'by_payment_method'->>'cash')::numeric FROM reports229 WHERE label='branch'),10::numeric,'method breakdown is operating only');
SELECT is((SELECT (data->'revenue_payments'->'by_order_type'->>'registered')::numeric FROM reports229 WHERE label='branch'),10::numeric,'NULL order_id with canonical submission is allocated once');
SELECT is((SELECT (data->'kpis'->>'average_order_value')::numeric FROM reports229 WHERE label='branch'),10::numeric,'operational average ignores cancelled quotes');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_verified_receipts')::numeric FROM reports229 WHERE label='day13'),14::numeric,'Manila pre-midnight receipts remain October 13');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_verified_receipts')::numeric FROM reports229 WHERE label='day14'),32::numeric,'Manila midnight receipts belong October 14');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'operating_collections')::numeric FROM reports229 WHERE label='day15'),0::numeric,'isolated submission-only fixture has no operating collections');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'cancelled_order_receipts')::numeric FROM reports229 WHERE label='day15'),0::numeric,'isolated submission-only fixture has no cancelled receipts');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'other_verified_receipts')::numeric FROM reports229 WHERE label='day15'),33.01::numeric,'isolated submission-only receipt is Other Verified Receipts');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_verified_receipts')::numeric FROM reports229 WHERE label='day15'),33.01::numeric,'isolated submission-only gross reconciles exactly');
SELECT is((SELECT (data->'financial_reconciliation'->>'currently_cancelled_orders')::bigint FROM reports229 WHERE label='branch'),3::bigint,'current cancelled count distinct from period activity');
SELECT is((SELECT (data->'financial_reconciliation'->>'cancellations_in_period')::bigint FROM reports229 WHERE label='branch'),3::bigint,'period cancellations use closed_at');
SELECT is((SELECT sum((row->>'collected_revenue')::numeric) FROM reports229,jsonb_array_elements(data->'daily_sales') row WHERE label='branch'),10::numeric,'daily operating trend matches KPI');
SELECT is((SELECT sum((row->>'collected_revenue')::numeric) FROM reports229,jsonb_array_elements(data->'service_performance') row WHERE label='branch'),10::numeric,'service operating totals match');
SELECT ok(NOT EXISTS(SELECT 1 FROM reports229,jsonb_array_elements(data->'financial_reconciliation'->'partitions') row WHERE label='branch' AND (row->>'operating_collections')::numeric+(row->>'cancelled_order_receipts')::numeric+(row->>'other_verified_receipts')::numeric<>(row->>'gross_verified_receipts')::numeric),'every date/method/service/type/customer partition reconciles');
SELECT ok(EXISTS(SELECT 1 FROM reports229,jsonb_array_elements(data->'financial_reconciliation'->'partitions') row WHERE label='branch' AND row->>'service_code' IS NULL AND row->>'order_type' IS NULL AND (row->>'integrity_exception')::numeric=12),'invalid association dimensions remain explicitly unallocated');
SELECT ok(EXISTS(SELECT 1 FROM reports229,jsonb_array_elements(data->'financial_reconciliation'->'partitions') row WHERE label='branch' AND row->>'service_code'='colored_print' AND row->>'order_type'='registered' AND (row->>'submission_only_exceptional')::numeric=33.01),'submission metadata supplies trusted service/type without order fabrication');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM ids229 WHERE label='super-admin'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='super'),'Super Admin cancellation'),'Super Admin same Confirmed cancellation policy');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='ready'),'reason'),'PT409','Only Confirmed or Processing orders can be cancelled; refresh the order','Super Admin Ready cancellation denied');
INSERT INTO reports229 VALUES('super',public.get_super_admin_reports((SELECT branch_id FROM capacity_229_branches WHERE label='A'),'2026-01-01','2027-01-01'));
INSERT INTO reports229 VALUES('global',public.get_super_admin_reports(NULL,'2026-01-01','2027-01-01'));
RESET ROLE;
SELECT is((SELECT data->'financial_reconciliation' FROM reports229 WHERE label='super'),(SELECT data->'financial_reconciliation' FROM reports229 WHERE label='branch'),'Branch and selected-branch Super Admin classification identical');
SELECT is((SELECT (data->'kpis'->>'collected_revenue')::numeric FROM reports229 WHERE label='super'),10::numeric,'Super Admin selected branch operating KPI matches');
SELECT is((SELECT sum((row->>'gross_verified_receipts')::numeric) FROM reports229,jsonb_array_elements(data->'financial_reconciliation'->'partitions') row WHERE label='global' AND row->>'branch_id'=(SELECT branch_id::text FROM capacity_229_branches WHERE label='B')),11::numeric,'global scope includes other branch receipts');
SELECT is((SELECT sum((row->>'cancelled_order_receipts')::numeric) FROM reports229,jsonb_array_elements(data->'financial_reconciliation'->'partitions') row WHERE label='global' AND row->>'branch_id'=(SELECT branch_id::text FROM capacity_229_branches WHERE label='B')),11::numeric,'global cancelled category retains other branch identity');
SELECT is((SELECT sum((row->>'collected_revenue')::numeric) FROM reports229,jsonb_array_elements(data->'customer_activity'->'registered_customers') row WHERE label='super'),10::numeric,'customer operating totals do not inflate');
SELECT is((SELECT sum((row->>'collected_revenue')::numeric) FROM reports229,jsonb_array_elements(data->'branch_performance') row WHERE label='super'),10::numeric,'branch performance uses same classification');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000229099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='open'),'reason'),'42501','SwiftPress closure requires an authorized active administrator','customer cannot cancel administrative order');
SELECT throws_ok('SELECT * FROM public.vw_mr08_verified_receipts','42501',NULL,'ordinary authenticated user cannot read internal receipts');
SELECT throws_ok('SELECT public.swiftpress_mr08_receipt_reconciliation(NULL,current_date,current_date)','42501',NULL,'ordinary user cannot bypass report authorization');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"anon"}',true); SET LOCAL ROLE anon;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='open'),'reason'),'42501',NULL,'anonymous cannot cancel');
SELECT throws_ok('SELECT * FROM public.vw_mr08_verified_receipts','42501',NULL,'anonymous cannot read receipts');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='open'),'reason'),'42501',NULL,'service role cannot cancel');
SELECT throws_ok('SELECT * FROM public.vw_mr08_verified_receipts','42501',NULL,'service role cannot read reporting view');
RESET ROLE;
-- Inactive assignment is tested with production protections enabled for the action.
UPDATE public.profiles SET is_active=false WHERE id=(SELECT admin_id FROM capacity_229_branches WHERE label='A');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_229_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_229_orders WHERE label='open'),'reason'),'42501','SwiftPress closure requires an authorized active administrator','inactive administrator cannot cancel');
SELECT throws_ok('SELECT public.get_branch_admin_reports(current_date,current_date)','42501',NULL,'inactive administrator cannot report');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM protected_before229 b JOIN pg_proc p USING(oid) WHERE b.evidence IS DISTINCT FROM to_jsonb(p)),'provider excess and queue start contracts remain byte-identical');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NULL
 AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 WHEN EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relnamespace='public'::regnamespace AND relkind='r')
 AND EXISTS(SELECT FROM pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relnamespace='public'::regnamespace AND relkind='r') THEN 43
 ELSE -1 END)::bigint,'base-table contract unchanged');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') AND NOT has_schema_privilege('swiftpress_super_admin_reporting_owner','public','CREATE'),'temporary schema authority cleaned up');
-- BEGIN AR-01 FOCUSED CUSTOMER-SERVED REGRESSION
RESET ROLE;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
SELECT pg_temp.capacity_229_branch('served-cancelled');
SELECT pg_temp.capacity_229_branch('served-mixed');
SELECT pg_temp.capacity_229_branch('served-second');
SELECT pg_temp.capacity_229_order('served-cancelled','served-cancelled-registered','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-cancelled','served-cancelled-walk','book_binding','walk_in','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-mixed','served-retained-registered','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-mixed','served-repeat-registered','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-mixed','served-mixed-cancelled-registered','book_binding','registered','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-mixed','served-retained-walk','book_binding','walk_in','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-mixed','served-mixed-cancelled-walk','book_binding','walk_in','standard','confirmed',NULL);
SELECT pg_temp.capacity_229_order('served-second','served-second-registered','book_binding','registered','standard','confirmed',NULL);
-- Fixed, isolated Manila calendar boundary; quotation/payment/lifecycle fixtures are rollback-only.
UPDATE public.orders SET created_at='2001-01-01T16:00:00Z',confirmed_at='2001-01-01T16:00:00Z',
 closed_at=CASE WHEN order_reference LIKE '%cancelled%' THEN '2001-01-01T17:00:00Z'::timestamptz END,
 closure_actor=CASE WHEN order_reference LIKE '%cancelled%' THEN (SELECT admin_id FROM capacity_229_branches b WHERE b.branch_id=orders.branch_id) END,
 closure_reason=CASE WHEN order_reference LIKE '%cancelled%' THEN 'AR-01 synthetic unfulfilled cancellation' END
WHERE id IN(SELECT order_id FROM capacity_229_orders WHERE label LIKE 'served-%');
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
SELECT submission_id,id,branch_id,'cash','successful',total_amount,'ar01-payment:'||order_reference,'2001-01-01T16:00:00Z'
FROM public.orders WHERE id IN(SELECT order_id FROM capacity_229_orders WHERE label IN('served-cancelled-registered','served-retained-registered'));
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT '00000000-0000-4000-8000-000000229097'::uuid,'authenticated','authenticated','super@ar01.invalid','',now(),'{}','{}',now(),now()
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
INSERT INTO public.profiles(id,full_name,role,is_active)
SELECT '00000000-0000-4000-8000-000000229097'::uuid,'AR-01 Synthetic Super Admin','super_admin',true
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
CREATE TEMP TABLE served_ar01_super AS SELECT id FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
CREATE TEMP TABLE served_ar01_reports(label text PRIMARY KEY,data jsonb NOT NULL);
GRANT SELECT ON served_ar01_super TO authenticated;
GRANT SELECT,INSERT ON served_ar01_reports TO authenticated;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_229_branches WHERE label='served-cancelled'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO served_ar01_reports VALUES('branch-cancelled',public.get_branch_admin_reports('2001-01-02','2001-01-02'));
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_229_branches WHERE label='served-mixed'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO served_ar01_reports VALUES('branch-mixed',public.get_branch_admin_reports('2001-01-02','2001-01-02'));
INSERT INTO served_ar01_reports VALUES('previous-day',public.get_branch_admin_reports('2001-01-01','2001-01-01'));
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM served_ar01_super),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO served_ar01_reports VALUES('super-cancelled',public.get_super_admin_reports((SELECT branch_id FROM capacity_229_branches WHERE label='served-cancelled'),'2001-01-02','2001-01-02'));
INSERT INTO served_ar01_reports VALUES('super-mixed',public.get_super_admin_reports((SELECT branch_id FROM capacity_229_branches WHERE label='served-mixed'),'2001-01-02','2001-01-02'));
INSERT INTO served_ar01_reports VALUES('super-second',public.get_super_admin_reports((SELECT branch_id FROM capacity_229_branches WHERE label='served-second'),'2001-01-02','2001-01-02'));
INSERT INTO served_ar01_reports VALUES('super-global',public.get_super_admin_reports(NULL,'2001-01-02','2001-01-02'));
RESET ROLE;
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),0::bigint,'AR-01 cancelled-only branch serves zero customers');
SELECT is((SELECT (data->'customer_activity'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),0::bigint,'AR-01 customer summary also excludes cancelled-only intake');
SELECT is((SELECT (data->'kpis'->>'orders_received')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),2::bigint,'AR-01 cancelled Registered and Walk-in intake retained');
SELECT is((SELECT (data->'kpis'->>'registered_orders')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),1::bigint,'AR-01 Registered intake preserved');
SELECT is((SELECT (data->'kpis'->>'walk_in_orders')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),1::bigint,'AR-01 Walk-in intake preserved');
SELECT is((SELECT (data->'kpis'->>'unique_registered_customers')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),1::bigint,'AR-01 historical distinct Registered activity retained');
SELECT is((SELECT (data->'customer_activity'->>'walk_in_customer_visits')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),1::bigint,'AR-01 historical Walk-in visits retained independently of served');
SELECT is((SELECT (data->'financial_reconciliation'->>'cancellations_in_period')::bigint FROM served_ar01_reports WHERE label='branch-cancelled'),2::bigint,'AR-01 cancelled orders remain separately identifiable');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'cancelled_order_receipts')::numeric FROM served_ar01_reports WHERE label='branch-cancelled'),10::numeric,'AR-01 cancelled receipt classification preserved');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'operating_collections')::numeric FROM served_ar01_reports WHERE label='branch-cancelled'),0::numeric,'AR-01 cancelled-only receipt remains excluded from operating');
SELECT is((SELECT (data->'financial_reconciliation'->'totals'->>'gross_verified_receipts')::numeric FROM served_ar01_reports WHERE label='branch-cancelled'),10::numeric,'AR-01 genuine cancelled receipt stays in gross');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='branch-mixed'),2::bigint,'AR-01 retained Registered distinct customer plus retained Walk-in visit still counted');
SELECT is((SELECT (data->'kpis'->>'orders_received')::bigint FROM served_ar01_reports WHERE label='branch-mixed'),5::bigint,'AR-01 mixed historical intake preserved');
SELECT is((SELECT (data->'customer_activity'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='branch-mixed'),2::bigint,'AR-01 mixed customer summary agrees with KPI');
SELECT is((SELECT (data->'kpis'->>'collected_revenue')::numeric FROM served_ar01_reports WHERE label='branch-mixed'),10::numeric,'AR-01 retained operating receipt remains unchanged');
SELECT is((SELECT data->'financial_reconciliation' FROM served_ar01_reports WHERE label='branch-cancelled'),(SELECT data->'financial_reconciliation' FROM served_ar01_reports WHERE label='super-cancelled'),'AR-01 cancelled Branch/Super financial categories agree');
SELECT is((SELECT data->'financial_reconciliation' FROM served_ar01_reports WHERE label='branch-mixed'),(SELECT data->'financial_reconciliation' FROM served_ar01_reports WHERE label='super-mixed'),'AR-01 mixed Branch/Super financial categories agree');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='super-cancelled'),0::bigint,'AR-01 selected Super Admin cancelled-only served agrees');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='super-mixed'),2::bigint,'AR-01 selected Super Admin mixed served agrees');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='super-second'),1::bigint,'AR-01 another branch retains the same Registered identity');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='super-global'),2::bigint,'AR-01 global distinct customer is counted once across two retained branches');
SELECT is((SELECT (data->'customer_activity'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='super-global'),2::bigint,'AR-01 global customer summary uses scoped identity distinctness');
SELECT is((SELECT sum((data->'kpis'->>'total_customers_served')::bigint)::bigint FROM served_ar01_reports WHERE label IN('super-mixed','super-second')),3::bigint,'AR-01 global served is deliberately not the sum of branch distinct customers');
SELECT is((SELECT sum((r->>'orders_received')::bigint)::bigint FROM served_ar01_reports,jsonb_array_elements(data->'customer_activity'->'registered_customers') r WHERE label='super-cancelled'),1::bigint,'AR-01 cancelled customer historical activity row remains readable');
SELECT is((SELECT (data->'kpis'->>'total_customers_served')::bigint FROM served_ar01_reports WHERE label='previous-day'),0::bigint,'AR-01 Manila midnight intake is excluded from the previous calendar day');
-- END AR-01 FOCUSED CUSTOMER-SERVED REGRESSION

SELECT * FROM finish();
ROLLBACK;
