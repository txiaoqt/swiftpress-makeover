-- MR-08: existing tables retain quotation, receipt and permanent closure evidence.
BEGIN;
CREATE TEMP TABLE mr08_authority_before ON COMMIT DROP AS SELECT * FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr08_schema_before ON COMMIT DROP AS SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public';
ALTER TABLE public.order_submissions ADD COLUMN payment_arrangement text NOT NULL DEFAULT 'full'
  CHECK(payment_arrangement IN ('full','installments'));
ALTER TABLE public.payments ADD COLUMN installment_kind text NOT NULL DEFAULT 'full'
  CHECK(installment_kind IN ('full','deposit','balance'));
ALTER TABLE public.payments ADD COLUMN exceptional_receipt boolean NOT NULL DEFAULT false;
ALTER TABLE public.orders ADD COLUMN closed_at timestamptz,
  ADD COLUMN closure_actor uuid REFERENCES public.profiles(id),
  ADD COLUMN closure_approval_reference text,
  ADD COLUMN physical_safe_stop_at timestamptz,
  ADD COLUMN physical_safe_stop_actor uuid REFERENCES public.profiles(id);
ALTER TABLE public.orders ADD CONSTRAINT orders_mr08_closure_evidence CHECK(
  (closed_at IS NULL AND closure_actor IS NULL AND closure_approval_reference IS NULL
    AND physical_safe_stop_at IS NULL AND physical_safe_stop_actor IS NULL)
  OR (closed_at IS NOT NULL AND closure_actor IS NOT NULL
    AND length(btrim(closure_approval_reference)) BETWEEN 1 AND 500
    AND status <> 'completed' AND (status <> 'processing'
      OR (physical_safe_stop_at IS NOT NULL AND physical_safe_stop_actor=closure_actor))));
DROP INDEX public.one_successful_payment_per_submission_idx;
DROP INDEX public.one_successful_payment_per_order_idx;
CREATE UNIQUE INDEX one_successful_payment_per_submission_idx ON public.payments(submission_id)
  WHERE status='successful' AND NOT exceptional_receipt AND installment_kind IN ('full','deposit');
CREATE UNIQUE INDEX one_successful_payment_per_order_idx ON public.payments(order_id)
  WHERE status='successful' AND NOT exceptional_receipt AND installment_kind IN ('full','deposit') AND order_id IS NOT NULL;
CREATE UNIQUE INDEX mr08_one_successful_balance_per_order ON public.payments(order_id)
  WHERE status='successful' AND NOT exceptional_receipt AND installment_kind='balance';
-- One actual provider payment has one receipt even across repeated signed events.
CREATE UNIQUE INDEX mr08_provider_payment_identity ON public.payments(provider,(metadata->>'provider_payment_id'))
  WHERE status='successful' AND provider='paymongo' AND metadata->>'provider_payment_id' IS NOT NULL;
CREATE INDEX mr08_submission_receipts ON public.payments(submission_id,created_at);

-- Owner policies remain confined to protected functions, active identities and existing scope.
CREATE POLICY mr08_submission_arrangement_update ON public.order_submissions FOR UPDATE
 TO swiftpress_registered_order_owner
 USING(order_type='registered' AND customer_id=public.current_profile_id()
   AND public.current_user_role()='customer' AND status='payment_pending' AND configuration_locked_at IS NOT NULL)
 WITH CHECK(order_type='registered' AND customer_id=public.current_profile_id()
   AND public.current_user_role()='customer' AND status='payment_pending' AND configuration_locked_at IS NOT NULL);
CREATE POLICY mr08_submission_financial_row_lock ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
 USING(configuration_locked_at IS NOT NULL AND (public.swiftpress_is_service_role_request() OR public.is_branch_admin_for(branch_id) OR public.is_super_admin()
  OR (order_type='registered' AND customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND status='converted')))
 WITH CHECK(configuration_locked_at IS NOT NULL AND (public.swiftpress_is_service_role_request() OR public.is_branch_admin_for(branch_id) OR public.is_super_admin()
  OR (order_type='registered' AND customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND status='converted')));
CREATE POLICY mr08_submission_staff_read ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
 USING(public.is_branch_admin_for(branch_id) OR public.is_super_admin());
CREATE POLICY mr08_counter_receipt_insert ON public.payments FOR INSERT TO swiftpress_registered_order_owner
 WITH CHECK(installment_kind='balance' AND NOT exceptional_receipt AND status='successful'
   AND method IN ('cash','gcash_counter') AND public.is_branch_admin_for(branch_id)
   AND EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.submission_id=payments.submission_id
     AND o.branch_id=payments.branch_id AND o.order_type='registered' AND o.closed_at IS NULL));
CREATE POLICY mr08_staff_receipt_resolution_update ON public.payments FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.is_branch_admin_for(branch_id) OR public.is_super_admin())
 WITH CHECK(public.is_branch_admin_for(branch_id) OR public.is_super_admin());
CREATE POLICY mr08_staff_receipt_read ON public.payments FOR SELECT TO swiftpress_registered_order_owner
 USING(public.is_branch_admin_for(branch_id) OR public.is_super_admin());
CREATE POLICY mr08_customer_order_financial_row_lock ON public.orders FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() OR (order_type='registered' AND customer_id=public.current_profile_id() AND public.current_user_role()='customer'))
 WITH CHECK(public.swiftpress_is_service_role_request() OR (order_type='registered' AND customer_id=public.current_profile_id() AND public.current_user_role()='customer'));
CREATE POLICY mr08_super_admin_closure_update ON public.orders FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.is_super_admin()) WITH CHECK(public.is_super_admin());

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_bulk_eligible(p_type public.order_type,p_service text,p_quantity integer)
 RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='pg_catalog' AS $f$
 SELECT COALESCE(p_type='registered' AND CASE p_service
  WHEN 'bw_print' THEN p_quantity>=200 WHEN 'colored_print' THEN p_quantity>=200
  WHEN 'book_binding' THEN p_quantity>=10 WHEN 'tarpaulin_printing' THEN p_quantity>=10 ELSE false END,false)
$f$;
CREATE FUNCTION public.swiftpress_installment_centavos(p_total numeric,p_arrangement text,p_kind text)
 RETURNS bigint LANGUAGE plpgsql IMMUTABLE SET search_path='pg_catalog' AS $f$
DECLARE t bigint;
BEGIN
 IF p_total IS NULL OR p_total<=0 OR p_total*100<>trunc(p_total*100)
  OR p_total*100>999999999999 OR p_arrangement IS NULL OR p_kind IS NULL THEN
  RAISE EXCEPTION 'SwiftPress locked amount is invalid' USING ERRCODE='22023'; END IF;
 t:=(p_total*100)::bigint;
 IF p_arrangement='full' AND p_kind='full' THEN RETURN t; END IF;
 IF p_arrangement='installments' AND t>=2 THEN
  IF p_kind='deposit' THEN RETURN (t+1)/2;
  ELSIF p_kind='balance' THEN RETURN t-(t+1)/2; END IF;
 END IF;
 RAISE EXCEPTION 'SwiftPress installment is invalid' USING ERRCODE='22023';
END $f$;
CREATE FUNCTION public.swiftpress_order_financially_clear(p_order_id uuid)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='pg_catalog' AS $f$
 SELECT COALESCE((SELECT o.closed_at IS NULL AND COALESCE((SELECT sum(p.amount)
  FROM public.payments p WHERE p.order_id=o.id AND p.status='successful' AND NOT p.exceptional_receipt),0)=o.total_amount
  FROM public.orders o WHERE o.id=p_order_id),false)
$f$;
CREATE FUNCTION public.swiftpress_mr08_lock_order_lane(p_order_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE o public.orders%ROWTYPE;
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id;
 IF o.id IS NULL THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE='55000'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(o.branch_id::text||':'||o.queue_lane::text,0));
END $f$;
CREATE FUNCTION public.swiftpress_mr08_assert_collectible(p_submission_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
BEGIN
 IF EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id AND closed_at IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id AND exceptional_receipt AND status='successful') THEN
  RAISE EXCEPTION 'SwiftPress further collection is blocked' USING ERRCODE='55000'; END IF;
END $f$;
CREATE FUNCTION public.swiftpress_mr08_assert_attempts_terminal(p_submission_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
BEGIN
 -- A latest Payment Intent or local expired/failed status proves nothing about earlier attempts.
 IF EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id AND provider='paymongo' AND NOT exceptional_receipt
   AND NOT (metadata ? 'noncollectible_resolution_reference' AND metadata ? 'noncollectible_resolved_by'
     AND metadata ? 'noncollectible_resolved_at')) THEN
  RAISE EXCEPTION 'All earlier PayMongo attempts require documented noncollectible resolution' USING ERRCODE='55000'; END IF;
END $f$;
CREATE FUNCTION public.get_mr08_payment_state(p_submission_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE s public.order_submissions%ROWTYPE; o public.orders%ROWTYPE; paid numeric; deposit_paid numeric; excess numeric;
BEGIN
 PERFORM public.swiftpress_mr08_contract_ready();
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id;
 IF NOT FOUND OR NOT ((s.order_type='registered' AND s.customer_id=public.current_profile_id()
  AND public.current_user_role()='customer') OR public.is_branch_admin_for(s.branch_id) OR public.is_super_admin()) THEN
  RAISE EXCEPTION 'SwiftPress financial state is unavailable' USING ERRCODE='42501'; END IF;
 IF s.configuration_locked_at IS NULL OR s.total_amount<=0 THEN
  RAISE EXCEPTION 'SwiftPress quotation is not locked' USING ERRCODE='55000'; END IF;
 SELECT * INTO o FROM public.orders WHERE submission_id=s.id;
 SELECT COALESCE(sum(amount) FILTER(WHERE NOT exceptional_receipt),0),
  COALESCE(sum(amount) FILTER(WHERE NOT exceptional_receipt AND installment_kind='deposit'),0),
  COALESCE(sum(amount) FILTER(WHERE exceptional_receipt),0)
 INTO paid,deposit_paid,excess FROM public.payments WHERE submission_id=s.id AND status='successful';
 RETURN jsonb_build_object('contract_version',1,'submission_id',s.id,'order_id',o.id,
  'order_status',o.status,'closed_at',o.closed_at,'closure_approval_reference',o.closure_approval_reference,
  'bulk_eligible',public.swiftpress_bulk_eligible(s.order_type,s.service_code,s.quantity),
  'arrangement',s.payment_arrangement,'total_centavos',(s.total_amount*100)::bigint,
  'deposit_centavos',CASE WHEN s.payment_arrangement='installments'
    THEN public.swiftpress_installment_centavos(s.total_amount,s.payment_arrangement,'deposit') ELSE 0 END,
  'deposit_paid_centavos',(deposit_paid*100)::bigint,'paid_centavos',(paid*100)::bigint,
  'remaining_centavos',greatest(((s.total_amount-paid)*100)::bigint,0),
  'excess_centavos',(excess*100)::bigint,'settled',paid=s.total_amount,
  'balance_due',COALESCE(s.payment_arrangement='installments' AND o.status='ready_for_claiming' AND o.closed_at IS NULL AND paid<s.total_amount,false),
  'collection_blocked',o.closed_at IS NOT NULL OR excess>0 OR paid>=s.total_amount,
  'arrangement_locked',EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND status='successful'),
  'unsafe_attempts',EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND provider='paymongo' AND NOT exceptional_receipt
    AND NOT (metadata ? 'noncollectible_resolution_reference' AND metadata ? 'noncollectible_resolved_by' AND metadata ? 'noncollectible_resolved_at')),
  'attempts',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',p.id,'checkout_session_id',p.provider_reference,
    'status',p.status,'resolved',p.metadata ? 'noncollectible_resolution_reference') ORDER BY p.created_at,p.id)
    FROM public.payments p WHERE p.submission_id=s.id AND p.provider='paymongo' AND NOT p.exceptional_receipt),'[]'::jsonb),
  'receipts',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',p.id,'kind',p.installment_kind,
   'method',p.method,'amount_centavos',(p.amount*100)::bigint,'paid_at',p.paid_at,
   'collector_id',p.metadata->>'collector_id','provider_payment_id',p.metadata->>'provider_payment_id',
   'event_id',p.metadata->>'provider_event_id','exceptional',p.exceptional_receipt) ORDER BY p.paid_at,p.id)
   FROM public.payments p WHERE p.submission_id=s.id AND p.status='successful'),'[]'::jsonb));
END $f$;
CREATE FUNCTION public.select_mr08_payment_arrangement(p_submission_id uuid,p_arrangement text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE s public.order_submissions%ROWTYPE;
BEGIN
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND OR s.customer_id IS DISTINCT FROM public.current_profile_id()
  OR public.current_user_role() IS DISTINCT FROM 'customer' OR s.order_type<>'registered'
  OR s.status<>'payment_pending' OR s.configuration_locked_at IS NULL THEN
  RAISE EXCEPTION 'SwiftPress arrangement is unavailable' USING ERRCODE='42501'; END IF;
 IF p_arrangement IS NULL OR p_arrangement NOT IN ('full','installments') OR
  (p_arrangement='installments' AND NOT public.swiftpress_bulk_eligible(s.order_type,s.service_code,s.quantity)) THEN
  RAISE EXCEPTION 'SwiftPress arrangement is ineligible' USING ERRCODE='22023'; END IF;
 PERFORM public.swiftpress_mr08_assert_collectible(s.id);
 IF p_arrangement IS DISTINCT FROM s.payment_arrangement THEN
  IF EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND status='successful') THEN
   RAISE EXCEPTION 'SwiftPress paid arrangement is immutable' USING ERRCODE='55000'; END IF;
  PERFORM public.swiftpress_mr08_assert_attempts_terminal(s.id);
  PERFORM public.swiftpress_installment_centavos(s.total_amount,p_arrangement,
    CASE WHEN p_arrangement='installments' THEN 'deposit' ELSE 'full' END);
  UPDATE public.order_submissions SET payment_arrangement=p_arrangement WHERE id=s.id;
 END IF;
 RETURN public.get_mr08_payment_state(s.id);
END $f$;
CREATE FUNCTION public.resolve_mr08_paymongo_attempt(p_payment_id uuid,p_resolution_reference text,p_all_attempts_noncollectible boolean)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE p public.payments%ROWTYPE; s_id uuid;
BEGIN
 SELECT submission_id INTO s_id FROM public.payments WHERE id=p_payment_id;
 PERFORM 1 FROM public.order_submissions WHERE id=s_id FOR UPDATE;
 SELECT * INTO p FROM public.payments WHERE id=p_payment_id FOR UPDATE;
 IF NOT FOUND OR p.provider IS DISTINCT FROM 'paymongo' OR p.exceptional_receipt OR
  NOT (public.is_branch_admin_for(p.branch_id) OR public.is_super_admin()) THEN
  RAISE EXCEPTION 'SwiftPress provider resolution is unavailable' USING ERRCODE='42501'; END IF;
 IF p.provider_reference IS NULL THEN
  RAISE EXCEPTION 'An unattached or in-flight checkout remains uncertain and cannot be certified terminal' USING ERRCODE='55000'; END IF;
 IF p_all_attempts_noncollectible IS DISTINCT FROM true OR p_resolution_reference IS NULL
  OR length(btrim(p_resolution_reference)) NOT BETWEEN 1 AND 500 THEN
  RAISE EXCEPTION 'Documented proof that every attempt cannot collect is required' USING ERRCODE='22023'; END IF;
 IF p.metadata ? 'noncollectible_resolution_reference' THEN
  IF p.metadata->>'noncollectible_resolution_reference' IS DISTINCT FROM btrim(p_resolution_reference) THEN
   RAISE EXCEPTION 'SwiftPress provider resolution evidence is immutable' USING ERRCODE='PT409'; END IF;
 ELSE
  UPDATE public.payments SET metadata=metadata||jsonb_build_object(
   'noncollectible_resolution_reference',btrim(p_resolution_reference),
   'noncollectible_resolved_by',public.current_profile_id(),'noncollectible_resolved_at',clock_timestamp()) WHERE id=p.id;
 END IF;
 RETURN jsonb_build_object('payment_id',p.id,'resolved',true);
END $f$;
CREATE FUNCTION public.collect_mr08_counter_balance(p_order_id uuid,p_method public.payment_method,p_request_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE o public.orders%ROWTYPE; s public.order_submissions%ROWTYPE; p public.payments%ROWTYPE; k text; a numeric;
BEGIN
 SELECT submission_id INTO s.id FROM public.orders WHERE id=p_order_id;
 PERFORM 1 FROM public.order_submissions WHERE id=s.id FOR UPDATE;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
 IF NOT FOUND OR public.current_user_role() IS DISTINCT FROM 'branch_admin' OR NOT public.is_branch_admin_for(o.branch_id) THEN
  RAISE EXCEPTION 'SwiftPress balance collection requires the assigned active Branch Admin' USING ERRCODE='42501'; END IF;
 IF p_request_id IS NULL OR p_method IS NULL OR p_method NOT IN ('cash','gcash_counter') THEN
  RAISE EXCEPTION 'SwiftPress counter collection is invalid' USING ERRCODE='22023'; END IF;
 k:='mr08-counter:'||o.id::text||':'||p_request_id::text;
 SELECT * INTO p FROM public.payments WHERE idempotency_key=k;
 IF FOUND THEN
  IF p.method IS DISTINCT FROM p_method OR p.metadata->>'collector_id' IS DISTINCT FROM public.current_profile_id()::text THEN
   RAISE EXCEPTION 'SwiftPress counter request differs from its receipt' USING ERRCODE='PT409'; END IF;
  RETURN public.get_mr08_payment_state(o.submission_id);
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=o.submission_id;
 PERFORM public.swiftpress_mr08_assert_collectible(s.id);
 PERFORM public.swiftpress_mr08_assert_attempts_terminal(s.id);
 IF s.payment_arrangement<>'installments' OR o.order_type<>'registered' OR o.status='completed'
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND installment_kind='balance' AND status='successful')
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND installment_kind='deposit' AND status='successful' AND NOT exceptional_receipt) THEN
  RAISE EXCEPTION 'SwiftPress balance is not collectible' USING ERRCODE='55000'; END IF;
 a:=public.swiftpress_installment_centavos(o.total_amount,s.payment_arrangement,'balance')/100.0;
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at,installment_kind,metadata)
  VALUES(s.id,o.id,o.branch_id,p_method,'successful',a,k,clock_timestamp(),'balance',
   jsonb_build_object('collector_id',public.current_profile_id(),'collection_channel','branch_counter'));
 RETURN public.get_mr08_payment_state(s.id);
END $f$;

-- The same provider attempt can yield more than one actual receipt. This internal path
-- stores independently collected excess without replaying any order/queue/stock effects.
CREATE FUNCTION public.swiftpress_mr08_record_excess(p_attempt_id uuid,p_checkout text,p_provider_payment text,
 p_amount bigint,p_paid_at timestamptz,p_event text,p_live boolean)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE a public.payments%ROWTYPE; r public.payments%ROWTYPE; oid uuid;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted payment gateway required' USING ERRCODE='42501'; END IF;
 SELECT * INTO a FROM public.payments WHERE id=p_attempt_id FOR UPDATE;
 IF NOT FOUND OR a.provider IS DISTINCT FROM 'paymongo' OR a.method<>'gcash_online'
  OR a.provider_reference IS DISTINCT FROM p_checkout OR p_provider_payment IS NULL
  OR p_provider_payment !~ '^pay_[A-Za-z0-9]+$' OR p_amount IS NULL OR p_amount<=0 OR p_paid_at IS NULL
  OR p_event IS NULL OR btrim(p_event)='' OR p_live IS NULL THEN
  RAISE EXCEPTION 'SwiftPress provider receipt is invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.payments WHERE provider='paymongo' AND status='successful'
  AND metadata->>'provider_payment_id'=p_provider_payment;
 IF FOUND THEN
  IF r.submission_id IS DISTINCT FROM a.submission_id OR (r.amount*100)::bigint IS DISTINCT FROM p_amount THEN
   RAISE EXCEPTION 'SwiftPress provider identity conflicts with its receipt' USING ERRCODE='55000'; END IF;
  RETURN jsonb_build_object('payment_id',r.id,'order_id',r.order_id,'status','successful','already_finalized',true);
 END IF;
 SELECT id INTO oid FROM public.orders WHERE submission_id=a.submission_id;
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,
  idempotency_key,paid_at,installment_kind,exceptional_receipt,metadata)
 VALUES(a.submission_id,oid,a.branch_id,'gcash_online','successful',p_amount/100.0,'paymongo',
  'mr08-provider-receipt:'||p_provider_payment,p_paid_at,a.installment_kind,true,
  jsonb_build_object('origin_attempt_id',a.id,'checkout_session_id',p_checkout,'provider_payment_id',p_provider_payment,
   'provider_event_id',p_event,'livemode',p_live,'verified_at',clock_timestamp(),'discrepancy','distinct_or_unexpected_collection'))
 RETURNING * INTO r;
 RETURN jsonb_build_object('payment_id',r.id,'order_id',oid,'status','successful','exceptional_receipt',true,'already_finalized',false);
END $f$;

CREATE FUNCTION public.get_mr08_order_financial_state(p_order_id uuid)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE s uuid;
BEGIN
 SELECT submission_id INTO s FROM public.orders WHERE id=p_order_id;
 IF s IS NULL THEN RAISE EXCEPTION 'SwiftPress order financial state unavailable' USING ERRCODE='42501'; END IF;
 RETURN public.get_mr08_payment_state(s);
END $f$;
CREATE FUNCTION public.get_mr08_super_admin_order_financial_state(p_order_reference text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE s uuid;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 SELECT submission_id INTO s FROM public.orders WHERE order_reference=btrim(p_order_reference);
 IF s IS NULL THEN RAISE EXCEPTION 'Order reference unavailable' USING ERRCODE='P0002'; END IF;
 RETURN public.get_mr08_payment_state(s);
END $f$;
-- No browser has access to these helpers; grants follow ownership while SET ROLE is active.
REVOKE ALL ON FUNCTION public.swiftpress_bulk_eligible(public.order_type,text,integer),
 public.swiftpress_installment_centavos(numeric,text,text),public.swiftpress_order_financially_clear(uuid),
 public.swiftpress_mr08_lock_order_lane(uuid),public.swiftpress_mr08_assert_collectible(uuid),public.swiftpress_mr08_assert_attempts_terminal(uuid),
 public.swiftpress_mr08_record_excess(uuid,text,text,bigint,timestamptz,text,boolean)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_mr08_payment_state(uuid),public.select_mr08_payment_arrangement(uuid,text),
 public.get_mr08_order_financial_state(uuid),public.get_mr08_super_admin_order_financial_state(text),
 public.resolve_mr08_paymongo_attempt(uuid,text,boolean),public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_mr08_payment_state(uuid),public.select_mr08_payment_arrangement(uuid,text),
 public.get_mr08_order_financial_state(uuid),public.get_mr08_super_admin_order_financial_state(text),
 public.resolve_mr08_paymongo_attempt(uuid,text,boolean),public.collect_mr08_counter_balance(uuid,public.payment_method,uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM mr08_authority_before EXCEPT SELECT * FROM pg_catalog.pg_auth_members)
 UNION ALL(SELECT * FROM pg_catalog.pg_auth_members EXCEPT SELECT * FROM mr08_authority_before)) OR
 (SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public') IS DISTINCT FROM (SELECT nspacl FROM mr08_schema_before) THEN
 RAISE EXCEPTION 'MR-08 temporary owner authority leaked' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
