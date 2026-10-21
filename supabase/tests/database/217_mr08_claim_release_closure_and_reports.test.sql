BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_217_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_217_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_217_branches,capacity_217_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_217_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 217 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 217 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_217_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_217_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_217_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000217099';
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
    VALUES(v_order,'MR08-217-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 217 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_217_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000217099','authenticated','authenticated','customer@capacity-217.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000217099','Capacity 217 Customer','customer',true);
SELECT pg_temp.capacity_217_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_217_branches WHERE label='A');



CREATE TEMP TABLE finance_217_ids(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON finance_217_ids TO authenticated,service_role;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 SELECT '00000000-0000-0000-0000-000000217010',branch_id,'00000000-0000-0000-0000-000000217099',
 'book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
 '{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()
 FROM capacity_217_branches WHERE label='A';
SELECT pg_temp.capacity_217_branch('B');
-- Reuse the sole active Super Admin without changing any existing profile.
-- A synthetic fallback is created only in this rollback-only fixture when none exists.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT '00000000-0000-0000-0000-000000217098'::uuid,'authenticated','authenticated','super@mr08-217.invalid','',now(),'{}','{}',now(),now()
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
INSERT INTO public.profiles(id,full_name,role,is_active)
SELECT '00000000-0000-0000-0000-000000217098'::uuid,'MR08 synthetic Super Admin','super_admin',true
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
CREATE TEMP TABLE finance_217_super_admin AS SELECT id FROM public.profiles WHERE role='super_admin' AND is_active;
GRANT SELECT ON finance_217_super_admin TO authenticated;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
SELECT '00000000-0000-0000-0000-000000217011',branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at
FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000217010';
-- Use the committed canonical physical paper rule, without adding a competing rule.
CREATE TEMP TABLE finance_217_paper AS
SELECT i.id AS item_id,r.id AS rule_id,i.base_unit,r.consumption_basis,r.quantity_per_unit
FROM public.inventory_items i JOIN public.inventory_usage_rules r ON r.inventory_item_id=i.id
WHERE i.code='a4_bond_paper' AND i.is_active AND r.service_code='book_binding' AND r.is_active
 AND r.paper_size='a4' AND r.coverage_tier_id IS NULL AND r.photo_option_id IS NULL
 AND r.photo_material IS NULL AND r.finishing_code IS NULL
 AND r.tarpaulin_material_id IS NULL AND r.tarpaulin_addon_code IS NULL;
DO $paper$ BEGIN
 IF (SELECT count(*) FROM finance_217_paper)<>1 OR EXISTS(
  SELECT 1 FROM finance_217_paper WHERE base_unit<>'sheet'
   OR consumption_basis<>'per_printed_page' OR quantity_per_unit<>1) THEN
  RAISE EXCEPTION 'Unexpected canonical Book Binding A4 paper fixture contract' USING ERRCODE='55000';
 END IF;
END $paper$;
-- Explicit synthetic opening, confined to this rollback-only branch and ledger.
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT b.branch_id,p.item_id,1000,0 FROM capacity_217_branches b CROSS JOIN finance_217_paper p WHERE b.label='A';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
SELECT b.branch_id,p.item_id,'system_adjustment',1000,0,1000,NULL,
 '217-synthetic-paper-opening:'||b.branch_id::text,'Test 217 synthetic canonical paper opening',
 jsonb_build_object('test',217,'operation','synthetic_stock_opening')
FROM capacity_217_branches b CROSS JOIN finance_217_paper p WHERE b.label='A';
-- Preserve the existing disposable claim key; create a rollback-only synthetic fallback only if absent.
DO $seed$ BEGIN IF NOT EXISTS(SELECT 1 FROM vault.secrets WHERE name='swiftpress_claim_token_encryption_key') THEN PERFORM vault.create_secret(repeat('mr08-synthetic-',4),'swiftpress_claim_token_encryption_key'); END IF; END $seed$;
CREATE TEMP TABLE finance_217_pin(token text); GRANT SELECT,INSERT ON finance_217_pin TO authenticated;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;


GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(NOT public.swiftpress_bulk_eligible('registered','bw_print',199) AND public.swiftpress_bulk_eligible('registered','bw_print',200),'B&W threshold uses configured copies');
SELECT ok(NOT public.swiftpress_bulk_eligible('registered','colored_print',199) AND public.swiftpress_bulk_eligible('registered','colored_print',200),'Colored threshold inclusive');
SELECT ok(NOT public.swiftpress_bulk_eligible('registered','book_binding',9) AND public.swiftpress_bulk_eligible('registered','book_binding',10),'Book Binding threshold inclusive');
SELECT ok(NOT public.swiftpress_bulk_eligible('registered','tarpaulin_printing',9) AND public.swiftpress_bulk_eligible('registered','tarpaulin_printing',10),'Tarpaulin threshold inclusive');
SELECT ok(NOT public.swiftpress_bulk_eligible('registered','photo_print',200) AND NOT public.swiftpress_bulk_eligible('walk_in','bw_print',200),'Photo and Guest excluded');
SELECT is(public.swiftpress_installment_centavos(1000,'installments','deposit'),50000::bigint,'even deposit exact');
SELECT is(public.swiftpress_installment_centavos(1000.01,'installments','balance'),50000::bigint,'odd split has exact remainder');
SELECT throws_ok($$SELECT public.swiftpress_installment_centavos(0.01,'installments','deposit')$$,'22023','SwiftPress installment is invalid','one-cent quotation cannot yield two positive installments');
SELECT throws_ok($$SELECT public.swiftpress_installment_centavos(1.001,'installments','deposit')$$,'22023','SwiftPress locked amount is invalid','unrepresentable centavos rejected');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000217099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_mr08_payment_state('00000000-0000-0000-0000-000000217010')->>'arrangement','full','eligible bulk still defaults to full payment');
SELECT is((public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000217010','installments')->>'deposit_centavos')::bigint,50001::bigint,'customer commits exact odd split');
INSERT INTO finance_217_ids SELECT 'deposit',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000217010')->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='deposit'),'cs_MR08release','https://checkout.paymongo.com/MR08release'),'online deposit prepared');
SELECT throws_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_217_ids WHERE label='deposit'),'cs_MR08release','pay_MR08release','evt_MR08release'),'42501',NULL,'customer cannot confirm provider payment');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
INSERT INTO finance_217_ids SELECT 'order',(public.confirm_paymongo_payment((SELECT id FROM finance_217_ids WHERE label='deposit'),'cs_MR08release','pay_MR08release',50001,now(),'evt_MR08release',false)->>'order_id')::uuid;
RESET ROLE;
CREATE TEMP TABLE finance_217_reference AS SELECT order_reference FROM public.orders WHERE id=(SELECT id FROM finance_217_ids WHERE label='order'); GRANT SELECT ON finance_217_reference TO authenticated;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='B'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='order'),'gcash_counter','00000000-0000-0000-0000-000000217021'),'42501','SwiftPress balance collection requires the assigned active Branch Admin','wrong branch denied');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM finance_217_super_admin),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='order'),'cash','00000000-0000-0000-0000-000000217021'),'42501','SwiftPress balance collection requires the assigned active Branch Admin','Super Admin cannot counter-confirm');
SELECT lives_ok(format('SELECT public.get_mr08_super_admin_order_financial_state(%L)',(SELECT order_reference FROM finance_217_reference)),'active Super Admin can monitor the exact canonical order reference');
SELECT throws_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_217_ids WHERE label='deposit'),'cs_MR08release','pay_MR08release','evt_MR08release'),'42501',NULL,'Super Admin cannot confirm online evidence');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_book_binding_order(%L)',(SELECT id FROM finance_217_ids WHERE label='order')),'production starts after only deposit');
SELECT lives_ok(format('SELECT public.mark_book_binding_order_ready(%L)',(SELECT id FROM finance_217_ids WHERE label='order')),'Ready permitted with outstanding balance');
SELECT is((public.get_mr08_order_financial_state((SELECT id FROM finance_217_ids WHERE label='order'))->>'balance_due')::boolean,true,'balance due at Ready milestone');
RESET ROLE;
INSERT INTO finance_217_pin SELECT extensions.pgp_sym_decrypt(decode(encrypted_token,'base64'),(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='swiftpress_claim_token_encryption_key')) FROM public.claim_tokens WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order') AND status='active';
CREATE TEMP TABLE finance_217_notifications AS SELECT count(*) AS n FROM public.notifications WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000217099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.get_registered_customer_claim_token(%L)',(SELECT id FROM finance_217_ids WHERE label='order')),'P0002','SwiftPress claim token is unavailable','underpaid Ready claim remains hidden');
SELECT throws_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000217010','full')$$,'42501','SwiftPress arrangement is unavailable','deposit arrangement cannot revert to full');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT is((public.match_branch_admin_claim_credential((SELECT token FROM finance_217_pin),(SELECT id FROM finance_217_ids WHERE label='order'))->>'matched')::boolean,false,'matching cannot bypass outstanding balance');
SELECT throws_ok(format('SELECT public.release_%s_order(%L,%L,%L)',service,(SELECT id FROM finance_217_ids WHERE label='order'),(SELECT token FROM finance_217_pin),'pin_entry'),'55000','SwiftPress release requires a fully settled open order',service||' release enforces settlement before any physical effect') FROM unnest(ARRAY['bw_print','colored_print','book_binding','photo_print','tarpaulin']) service;
SELECT is((public.get_mr08_order_financial_state((SELECT id FROM finance_217_ids WHERE label='order'))->>'unsafe_attempts')::boolean,false,'verified initial deposit is terminal without manual resolution');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000217099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
INSERT INTO finance_217_ids SELECT 'balance',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000217010')->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='balance'),'cs_MR08balance','https://checkout.paymongo.com/MR08balance'),'online full balance uses separate attempt and same canonical order');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='order'),'gcash_counter','00000000-0000-0000-0000-000000217021'),'pending online balance permits legitimate counter GCash collection');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50000,now(),%L,false)',(SELECT id FROM finance_217_ids WHERE label='balance'),'cs_MR08balance','pay_MR08balance','evt_MR08balance'),'late genuine online balance is preserved after counter settlement');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_217_ids WHERE label='deposit'),'cs_MR08release','pay_MR08extra','evt_MR08extra'),'distinct excess evidence retained after legitimate settlement');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000217010'),1::bigint,'online balance does not duplicate canonical order');
SELECT is((SELECT count(*) FROM public.payments WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order') AND status='successful' AND installment_kind='balance' AND NOT exceptional_receipt),1::bigint,'one legitimate counter balance remains after late provider confirmations');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order') AND status='successful' AND NOT exceptional_receipt),1000.01::numeric,'legitimate settlement equals the immutable locked amount');
SELECT ok((SELECT exceptional_receipt AND status='successful' FROM public.payments WHERE metadata->>'provider_payment_id'='pay_MR08balance'),'genuine late provider balance is retained as an exceptional receipt');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order') AND status='successful'),2000.02::numeric,'gross retains deposit, counter balance and both distinct provider receipts');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order')),(SELECT n FROM finance_217_notifications),'balance and excess do not duplicate lifecycle notifications');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000217099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.get_registered_customer_claim_token(%L)',(SELECT id FROM finance_217_ids WHERE label='order')),'full settlement exposes normal credential despite excess');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT is((public.match_branch_admin_claim_credential((SELECT token FROM finance_217_pin),(SELECT id FROM finance_217_ids WHERE label='order'))->>'matched')::boolean,true,'fully settled open order matches claim despite excess');
SELECT is((public.get_branch_admin_reports((now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)->'kpis'->>'average_order_value')::numeric,1000.01::numeric,'average order value uses one full quotation, not receipt average');
SELECT is((public.get_branch_admin_reports((now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)->'kpis'->>'successful_payment_count')::bigint,2::bigint,'operating report counts only the deposit and legitimate counter balance');
SELECT is((public.get_branch_admin_reports((now() AT TIME ZONE 'Asia/Manila')::date,(now() AT TIME ZONE 'Asia/Manila')::date)->'financial_reconciliation'->'totals'->>'gross_payment_count')::bigint,4::bigint,'gross report still preserves all four independently real receipts');
SELECT lives_ok(format('SELECT public.release_book_binding_order(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='order'),(SELECT token FROM finance_217_pin),'pin_entry'),'fully settled Book Binding physically releases even with unresolved excess');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT id FROM finance_217_ids WHERE label='order')),'completed','legitimate release completes once');
SELECT ok((SELECT count(*)=1 AND bool_and(inventory_item_id=(SELECT item_id FROM finance_217_paper) AND transaction_type='automatic_deduction' AND quantity_before=1000 AND quantity_delta=-200 AND quantity_after=800 AND metadata->>'usage_rule_id'=(SELECT rule_id::text FROM finance_217_paper) AND release_record_id IS NOT NULL) FROM public.inventory_transactions WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='order')),'one canonical paper ledger deduction records 1000 minus 200 equals 800');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=(SELECT branch_id FROM capacity_217_branches WHERE label='A') AND inventory_item_id=(SELECT item_id FROM finance_217_paper)),800::numeric,'release deducts pages times configured copies without financial duplication');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000217099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000217011','installments')$$,'second independent installment order prepared for closure safety');
INSERT INTO finance_217_ids SELECT 'stop-deposit',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000217011')->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='stop-deposit'),'cs_MR08stop','https://checkout.paymongo.com/MR08stop'),'second deposit checkout attached');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
INSERT INTO finance_217_ids SELECT 'stop-order',(public.confirm_paymongo_payment((SELECT id FROM finance_217_ids WHERE label='stop-deposit'),'cs_MR08stop','pay_MR08stop',50001,now(),'evt_MR08stop',false)->>'order_id')::uuid;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_book_binding_order(%L)',(SELECT id FROM finance_217_ids WHERE label='stop-order')),'second deposited order starts normally');
SELECT throws_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT id FROM finance_217_ids WHERE label='stop-order'),'Customer cancelled before production could be completed.'),'55000','Physical production safe-stop confirmation is required','Processing closure requires physical safe-stop');
SELECT is((public.get_mr08_order_financial_state((SELECT id FROM finance_217_ids WHERE label='stop-order'))->>'unsafe_attempts')::boolean,false,'qualifying verified deposit is already terminal for closure');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id IN('00000000-0000-0000-0000-000000217010','00000000-0000-0000-0000-000000217011') AND (metadata ? 'noncollectible_resolution_reference' OR metadata ? 'noncollectible_resolved_by' OR metadata ? 'noncollectible_resolved_at')),'no fabricated noncollectibility evidence was recorded for either verified deposit');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM finance_217_super_admin),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,true)',(SELECT id FROM finance_217_ids WHERE label='stop-order'),'Customer cancelled before production could be completed.'),'active Super Admin can permanently close physically stopped order');
RESET ROLE;
SELECT ok((SELECT physical_safe_stop_actor=(SELECT id FROM finance_217_super_admin) AND closure_actor=(SELECT id FROM finance_217_super_admin) FROM public.orders WHERE id=(SELECT id FROM finance_217_ids WHERE label='stop-order')),'closure and safe-stop actors preserve the actual authorized Super Admin');
SELECT ok((SELECT physical_safe_stop_at IS NOT NULL AND closed_at IS NOT NULL AND physical_safe_stop_at=closed_at AND status='processing' AND closure_reason='Customer cancelled before production could be completed.' AND closure_approval_reference IS NULL FROM public.orders WHERE id=(SELECT id FROM finance_217_ids WHERE label='stop-order')),'business closure reason, safe-stop time and actual Processing history retained');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_217_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_processing_capacity()->>'in_use')::integer,0,'closed Processing order frees its operational slot');
SELECT throws_ok(format('SELECT public.mark_book_binding_order_ready(%L)',(SELECT id FROM finance_217_ids WHERE label='stop-order')),'55000','SwiftPress closed order is permanent','closed processing order can never become Ready');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_217_ids WHERE label='stop-order'),'cash','00000000-0000-0000-0000-000000217022'),'55000','SwiftPress further collection is blocked','closed order cannot collect old balance');
SELECT lives_ok(format('SELECT public.get_branch_admin_order_detail(%L)',(SELECT id FROM finance_217_ids WHERE label='stop-order')),'closed historical order detail remains available');
RESET ROLE;
SELECT throws_ok($$UPDATE public.orders SET closed_at=NULL WHERE id=(SELECT id FROM finance_217_ids WHERE label='stop-order')$$,'55000','SwiftPress closed order is permanent','closure cannot be undone');
SELECT throws_ok($$DELETE FROM public.orders WHERE id=(SELECT id FROM finance_217_ids WHERE label='stop-order')$$,'55000','SwiftPress closed order is permanent','closure history cannot be erased');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='stop-order')),0::bigint,'closing stopped production fabricates no stock consumption or reversal');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_217_ids WHERE label='stop-deposit'),'cs_MR08stop','pay_MR08lateClosed','evt_MR08lateClosed'),'genuine late money remains traceable after closure');
RESET ROLE;
SELECT ok((SELECT count(*)=2 AND count(*) FILTER(WHERE NOT exceptional_receipt AND metadata->>'provider_payment_id'='pay_MR08stop')=1 AND count(*) FILTER(WHERE exceptional_receipt AND metadata->>'provider_payment_id'='pay_MR08lateClosed')=1 FROM public.payments WHERE order_id=(SELECT id FROM finance_217_ids WHERE label='stop-order') AND status='successful'),'late closed-order event preserves original deposit and distinct genuine exceptional receipt');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_order_financially_clear(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.collect_mr08_counter_balance(uuid,payment_method,uuid)','EXECUTE'),'internal settlement helper and counter gateway grants remain narrow');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'MR-08 retains 41 application tables');
SELECT * FROM finish(); ROLLBACK;
