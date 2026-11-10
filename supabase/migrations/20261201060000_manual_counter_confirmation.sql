-- PROVISIONAL / UNAPPLIED. Full counter receipt, order and Standard admission
-- share one transaction. Uses existing payment/order guards and ETC authority.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE mr09_pay_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_pay_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $g$ BEGIN IF current_user<>'postgres' OR to_regprocedure('public.get_manual_cost_summary(uuid,text)') IS NULL
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_registered_order_owner') AND has_schema_privilege(oid,'public','CREATE'))
 OR EXISTS(SELECT 1 FROM mr09_pay_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole) AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Manual payment predecessor/authority differs' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_function_owner,swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_registered_order_owner;
GRANT REFERENCES(id) ON public.orders,public.payments TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_branch_is_open(uuid,timestamptz) TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
GRANT USAGE ON SCHEMA swiftpress_manual TO swiftpress_registered_order_owner;
CREATE TABLE swiftpress_manual.receipts(
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),branch_id uuid NOT NULL,
 request_id uuid NOT NULL,method public.payment_method NOT NULL CHECK(method IN ('cash','gcash_counter')),
 quote_fingerprint text NOT NULL CHECK(quote_fingerprint~'^[0-9a-f]{64}$'),
 order_id uuid NOT NULL UNIQUE REFERENCES public.orders(id),payment_id uuid NOT NULL UNIQUE REFERENCES public.payments(id),
 collector_id uuid NOT NULL,confirmed_at timestamptz NOT NULL,
 UNIQUE(branch_id,request_id)
);
ALTER TABLE swiftpress_manual.receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_manual.receipts FORCE ROW LEVEL SECURITY;
CREATE POLICY protected_receipt ON swiftpress_manual.receipts TO swiftpress_registered_order_owner USING(public.is_branch_admin_for(branch_id) IS TRUE) WITH CHECK(public.is_branch_admin_for(branch_id) IS TRUE);
GRANT SELECT,INSERT ON swiftpress_manual.receipts TO swiftpress_registered_order_owner;
CREATE TRIGGER immutable_receipt BEFORE UPDATE OR DELETE ON swiftpress_manual.receipts FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.immutable_terminal();
RESET ROLE;
CREATE POLICY mr09_order_authority ON public.orders FOR ALL TO swiftpress_registered_order_owner
 USING(origin='staff_initiated' AND public.is_branch_admin_for(branch_id) IS TRUE)
 WITH CHECK(origin='staff_initiated' AND customer_id IS NULL AND guest_session_id IS NULL AND public.is_branch_admin_for(branch_id) IS TRUE);
CREATE POLICY mr09_payment_authority ON public.payments FOR ALL TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=payments.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)))
 WITH CHECK(method IN ('cash','gcash_counter') AND installment_kind='full' AND provider IS NULL AND EXISTS(
  SELECT 1 FROM public.order_submissions s WHERE s.id=payments.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_file_order_link ON public.order_files FOR UPDATE TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_queue_admission ON public.queue_entries FOR INSERT TO swiftpress_registered_order_owner
 WITH CHECK(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=queue_entries.order_id AND o.origin='staff_initiated' AND o.branch_id=queue_entries.branch_id AND public.is_branch_admin_for(o.branch_id) IS TRUE));
CREATE POLICY mr09_history_admission ON public.order_status_history FOR INSERT TO swiftpress_registered_order_owner
 WITH CHECK(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_status_history.order_id AND o.origin='staff_initiated' AND public.is_branch_admin_for(o.branch_id) IS TRUE));
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.get_manual_payment_review(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s public.order_submissions%ROWTYPE;r swiftpress_manual.receipts%ROWTYPE;
BEGIN
 IF public.swiftpress_manual_actor_for(p_submission_id,public.current_branch_id()) IS NOT TRUE THEN RAISE EXCEPTION 'Manual payment authority required' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id;
 SELECT * INTO r FROM swiftpress_manual.receipts WHERE submission_id=s.id;
 IF FOUND THEN RETURN jsonb_build_object('state','confirmed','submission_id',s.id,'order_id',r.order_id,'payment_id',r.payment_id); END IF;
 IF s.status<>'payment_pending' OR s.configuration_locked_at IS NULL OR s.payment_arrangement<>'full' THEN RAISE EXCEPTION 'Locked Manual quotation required' USING ERRCODE='55000'; END IF;
 RETURN jsonb_build_object('state','awaiting_payment','submission_id',s.id,'amount',s.total_amount::text,
  'quote_fingerprint',encode(sha256(convert_to(s.calculation_snapshot::text,'UTF8')),'hex'),
  -- No approved shop-owned QR asset exists in the reviewed source.
  -- GCash stays unavailable until the Human supplies/approves the actual asset.
  'gcash',NULL);
END $f$;
CREATE FUNCTION public.confirm_manual_counter_order(p_submission_id uuid,p_request_id uuid,p_method public.payment_method,
 p_verified boolean,p_quote_fingerprint text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='3s' SET statement_timeout='60s' AS $f$
DECLARE b uuid:=public.current_branch_id();a uuid:=public.current_profile_id();s public.order_submissions%ROWTYPE;
 r swiftpress_manual.receipts%ROWTYPE;o uuid:=gen_random_uuid();p uuid:=gen_random_uuid();n timestamptz;pos integer;snapshot jsonb;service_name text;
BEGIN
 IF public.swiftpress_manual_actor_for(p_submission_id,b) IS NOT TRUE THEN RAISE EXCEPTION 'Manual payment authority required' USING ERRCODE='42501'; END IF;
 IF p_request_id IS NULL OR p_method IS NULL OR p_method NOT IN ('cash','gcash_counter') OR p_verified IS NOT TRUE
  OR p_quote_fingerprint IS NULL OR p_quote_fingerprint!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'Explicit full counter-payment verification required' USING ERRCODE='22023'; END IF;
 -- Canonical lock order: lane, submission, order, payment, queue/history.
 PERFORM pg_advisory_xact_lock(hashtextextended(b::text||':standard',0));
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 SELECT * INTO r FROM swiftpress_manual.receipts WHERE submission_id=s.id;
 IF FOUND THEN
  IF (r.request_id,r.method,r.quote_fingerprint) IS DISTINCT FROM (p_request_id,p_method,p_quote_fingerprint) THEN
   RAISE EXCEPTION 'Confirmed Manual receipt meaning is immutable; recover existing outcome' USING ERRCODE='PT409'; END IF;
  RETURN jsonb_build_object('order_id',r.order_id,'payment_id',r.payment_id,'already_confirmed',true);
 END IF;
 IF s.status<>'payment_pending' OR s.configuration_locked_at IS NULL OR s.payment_arrangement<>'full' OR s.total_amount<=0
  OR s.calculation_snapshot->>'locked_total_amount' IS NULL OR (s.calculation_snapshot->>'locked_total_amount')::numeric IS DISTINCT FROM s.total_amount
  OR encode(sha256(convert_to(s.calculation_snapshot::text,'UTF8')),'hex') IS DISTINCT FROM p_quote_fingerprint
  OR public.swiftpress_branch_is_open(b,clock_timestamp()) IS NOT TRUE
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id) OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
  OR (SELECT sum(line_amount) FROM public.submission_cost_items WHERE submission_id=s.id) IS DISTINCT FROM s.total_amount THEN
  RAISE EXCEPTION 'Manual locked transaction is no longer eligible' USING ERRCODE='PT409'; END IF;
 -- No client input can activate an unapproved QR payment path.
 IF p_method='gcash_counter' THEN
  RAISE EXCEPTION 'Approved shop-owned GCash QR asset unavailable' USING ERRCODE='55000';
 END IF;
 SELECT display_name INTO service_name FROM public.services WHERE code=s.service_code AND is_active IS TRUE AND allows_walk_in_orders IS TRUE;
 IF service_name IS NULL OR NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND deleted_at IS NULL)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND deleted_at IS NULL AND (order_id IS NOT NULL OR validation_status<>'valid')) THEN
  RAISE EXCEPTION 'Manual production evidence unavailable' USING ERRCODE='55000'; END IF;
 n:=clock_timestamp();snapshot:=s.calculation_snapshot||jsonb_build_object('cost_items',(SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM public.submission_cost_items c WHERE c.submission_id=s.id));
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,
  quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot)
 VALUES(o,'ORD-'||to_char(n,'YYYY')||'-'||upper(substr(replace(o::text,'-',''),1,8)),s.id,b,NULL,NULL,s.service_code,'walk_in','pending','standard',
  s.quantity,s.paper_size,s.total_pages,s.total_amount,s.uses_provisional_configuration,'Walk-in Customer',service_name,snapshot);
 INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,installment_kind,metadata)
 VALUES(p,s.id,o,b,p_method,'pending',s.total_amount,'manual-counter:'||p_request_id::text,'full',jsonb_build_object(
  'collector_id',a,'manual_request_id',p_request_id,'verification','staff_attested_full_counter_receipt'));
 UPDATE public.payments SET status='successful',paid_at=n WHERE id=p;
 UPDATE public.order_files SET order_id=o WHERE submission_id=s.id AND deleted_at IS NULL AND order_id IS NULL;
 UPDATE public.orders SET status='confirmed',confirmed_at=n WHERE id=o;
 SELECT coalesce(max(position),0)+1 INTO pos FROM public.queue_entries WHERE branch_id=b AND queue_lane='standard' AND removed_at IS NULL;
 INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES(o,b,'standard',pos,n);
 INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
 VALUES(o,NULL,'pending','admin',a,'Staff initiated Manual order',n),(o,'pending','confirmed','admin',a,'Staff verified full counter payment',n);
 UPDATE public.order_submissions SET status='converted' WHERE id=s.id;
 INSERT INTO swiftpress_manual.receipts(submission_id,branch_id,request_id,method,quote_fingerprint,order_id,payment_id,collector_id,confirmed_at)
 VALUES(s.id,b,p_request_id,p_method,p_quote_fingerprint,o,p,a,n);
 PERFORM public.swiftpress_recalculate_standard_estimates(b);
 RETURN jsonb_build_object('order_id',o,'payment_id',p,'already_confirmed',false);
END $f$;
REVOKE ALL ON FUNCTION public.get_manual_payment_review(uuid),public.confirm_manual_counter_order(uuid,uuid,public.payment_method,boolean,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_manual_payment_review(uuid),public.confirm_manual_counter_order(uuid,uuid,public.payment_method,boolean,text) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE ALL ON TABLE swiftpress_manual.receipts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_manual FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_registered_order_owner;
REVOKE swiftpress_function_owner,swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $v$ BEGIN IF EXISTS((SELECT * FROM mr09_pay_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_pay_members))
 OR EXISTS(SELECT nspacl FROM mr09_pay_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') THEN RAISE EXCEPTION 'Manual payment authority restoration failed' USING ERRCODE='55000'; END IF; END $v$;
NOTIFY pgrst,'reload schema';
COMMIT;
