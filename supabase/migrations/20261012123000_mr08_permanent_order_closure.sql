BEGIN;
CREATE TEMP TABLE mr08_memberships_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE POLICY mr08_closed_claim_staff_select ON public.claim_tokens FOR SELECT TO swiftpress_registered_order_owner
 USING(public.is_super_admin() AND EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.closed_at IS NOT NULL));
CREATE POLICY mr08_closed_claim_staff_update ON public.claim_tokens FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.is_super_admin() AND EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.closed_at IS NOT NULL))
 WITH CHECK(status='invalidated' AND encrypted_token IS NULL AND invalidation_reason='order_closed'
  AND public.is_super_admin() AND EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.closed_at IS NOT NULL));
CREATE POLICY mr08_closed_queue_staff_update ON public.queue_entries FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.is_super_admin()) WITH CHECK(public.is_super_admin());
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_mr08_guard_submission() RETURNS trigger
 LANGUAGE plpgsql SET search_path='pg_catalog' AS $f$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.payment_arrangement<>'full' THEN RAISE EXCEPTION 'Arrangement requires a locked quotation' USING ERRCODE='55000'; END IF;
 ELSE
  IF OLD.configuration_locked_at IS NOT NULL AND ROW(NEW.branch_id,NEW.customer_id,NEW.guest_session_id,NEW.service_code,NEW.order_type,
    NEW.quantity,NEW.paper_size,NEW.total_pages,NEW.total_amount,NEW.calculation_snapshot,NEW.configuration_locked_at)
    IS DISTINCT FROM ROW(OLD.branch_id,OLD.customer_id,OLD.guest_session_id,OLD.service_code,OLD.order_type,
    OLD.quantity,OLD.paper_size,OLD.total_pages,OLD.total_amount,OLD.calculation_snapshot,OLD.configuration_locked_at) THEN
   RAISE EXCEPTION 'SwiftPress locked quotation and production evidence are immutable' USING ERRCODE='55000'; END IF;
  IF NEW.payment_arrangement IS DISTINCT FROM OLD.payment_arrangement THEN
  IF CURRENT_USER<>'swiftpress_registered_order_owner' OR OLD.status<>'payment_pending'
   OR NEW.configuration_locked_at IS NULL OR NEW.order_type<>'registered'
   OR NEW.customer_id IS DISTINCT FROM public.current_profile_id() OR public.current_user_role()<>'customer'
   OR (to_jsonb(NEW)-'payment_arrangement'-'updated_at') IS DISTINCT FROM (to_jsonb(OLD)-'payment_arrangement'-'updated_at')
   OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=OLD.id AND status='successful')
   OR (NEW.payment_arrangement='installments' AND NOT public.swiftpress_bulk_eligible(NEW.order_type,NEW.service_code,NEW.quantity)) THEN
   RAISE EXCEPTION 'SwiftPress payment arrangement is protected' USING ERRCODE='55000'; END IF;
  PERFORM public.swiftpress_mr08_assert_attempts_terminal(OLD.id);
  END IF;
 END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.swiftpress_mr08_guard_order() RETURNS trigger
 LANGUAGE plpgsql SET search_path='pg_catalog' AS $f$
BEGIN
 IF TG_OP='DELETE' THEN
  IF OLD.closed_at IS NOT NULL THEN RAISE EXCEPTION 'SwiftPress closed order is permanent' USING ERRCODE='55000'; END IF;
  RETURN OLD;
 END IF;
 IF TG_OP='UPDATE' THEN
  IF ROW(NEW.order_reference,NEW.submission_id,NEW.branch_id,NEW.customer_id,NEW.guest_session_id,NEW.service_code,NEW.order_type,
    NEW.quantity,NEW.paper_size,NEW.total_pages,NEW.total_amount,NEW.pricing_snapshot,NEW.queue_lane)
   IS DISTINCT FROM ROW(OLD.order_reference,OLD.submission_id,OLD.branch_id,OLD.customer_id,OLD.guest_session_id,OLD.service_code,OLD.order_type,
    OLD.quantity,OLD.paper_size,OLD.total_pages,OLD.total_amount,OLD.pricing_snapshot,OLD.queue_lane) THEN
   RAISE EXCEPTION 'SwiftPress canonical order evidence is immutable' USING ERRCODE='55000'; END IF;
  IF OLD.closed_at IS NOT NULL AND (to_jsonb(NEW)-'updated_at') IS DISTINCT FROM (to_jsonb(OLD)-'updated_at') THEN
   RAISE EXCEPTION 'SwiftPress closed order is permanent' USING ERRCODE='55000'; END IF;
  IF ROW(NEW.closed_at,NEW.closure_actor,NEW.closure_approval_reference,NEW.physical_safe_stop_at,NEW.physical_safe_stop_actor)
   IS DISTINCT FROM ROW(OLD.closed_at,OLD.closure_actor,OLD.closure_approval_reference,OLD.physical_safe_stop_at,OLD.physical_safe_stop_actor) THEN
   IF CURRENT_USER<>'swiftpress_registered_order_owner' OR
     NOT(public.is_branch_admin_for(OLD.branch_id) OR public.is_super_admin())
     OR NEW.closed_at IS NULL OR NEW.closure_actor IS DISTINCT FROM public.current_profile_id()
     OR (to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'-'physical_safe_stop_at'-'physical_safe_stop_actor'-'updated_at')
       IS DISTINCT FROM (to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'-'physical_safe_stop_at'-'physical_safe_stop_actor'-'updated_at') THEN
    RAISE EXCEPTION 'SwiftPress closure requires protected administrator action' USING ERRCODE='42501'; END IF;
   PERFORM public.swiftpress_mr08_assert_attempts_terminal(OLD.submission_id);
  END IF;
  IF NEW.status='completed' AND OLD.status IS DISTINCT FROM NEW.status
   AND NOT public.swiftpress_order_financially_clear(OLD.id) THEN
   RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
 ELSIF NEW.closed_at IS NOT NULL THEN
  RAISE EXCEPTION 'New orders cannot start closed' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.swiftpress_mr08_guard_payment() RETURNS trigger
 LANGUAGE plpgsql SET search_path='pg_catalog' AS $f$
DECLARE s public.order_submissions%ROWTYPE; o public.orders%ROWTYPE;
BEGIN
 IF TG_OP='DELETE' THEN
  IF OLD.status='successful' OR OLD.provider='paymongo' THEN
   RAISE EXCEPTION 'SwiftPress financial evidence is permanent' USING ERRCODE='55000'; END IF;
  RETURN OLD;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=NEW.submission_id;
 IF s.id IS NULL THEN RAISE EXCEPTION 'SwiftPress financial scope unavailable' USING ERRCODE='55000'; END IF;
 IF TG_OP='UPDATE' AND OLD.status='successful' THEN
  IF (to_jsonb(NEW)-'metadata'-'updated_at') IS DISTINCT FROM (to_jsonb(OLD)-'metadata'-'updated_at')
    OR (NEW.metadata-'noncollectible_resolution_reference'-'noncollectible_resolved_by'-'noncollectible_resolved_at')
      IS DISTINCT FROM (OLD.metadata-'noncollectible_resolution_reference'-'noncollectible_resolved_by'-'noncollectible_resolved_at')
    OR (OLD.metadata ? 'noncollectible_resolution_reference' AND NEW.metadata IS DISTINCT FROM OLD.metadata) THEN
   RAISE EXCEPTION 'SwiftPress successful receipt is immutable' USING ERRCODE='55000'; END IF;
  RETURN NEW;
 END IF;
 IF NEW.exceptional_receipt THEN
  IF CURRENT_USER<>'swiftpress_registered_order_owner' OR NOT public.swiftpress_is_service_role_request()
    OR NEW.status<>'successful' OR NEW.provider IS DISTINCT FROM 'paymongo' OR NEW.method<>'gcash_online'
    OR NEW.metadata->>'provider_payment_id' IS NULL OR NEW.metadata->>'provider_event_id' IS NULL THEN
   RAISE EXCEPTION 'SwiftPress exceptional receipt requires verified provider evidence' USING ERRCODE='42501'; END IF;
  RETURN NEW;
 END IF;
 IF NEW.branch_id IS DISTINCT FROM s.branch_id OR
  (NEW.amount*100)::bigint IS DISTINCT FROM public.swiftpress_installment_centavos(s.total_amount,s.payment_arrangement,NEW.installment_kind)
  OR (NEW.installment_kind<>'full' AND (s.order_type<>'registered' OR
    NOT public.swiftpress_bulk_eligible(s.order_type,s.service_code,s.quantity))) THEN
  RAISE EXCEPTION 'SwiftPress receipt does not match its locked installment' USING ERRCODE='55000'; END IF;
 SELECT * INTO o FROM public.orders WHERE submission_id=s.id;
 IF o.closed_at IS NOT NULL THEN RAISE EXCEPTION 'SwiftPress closed order cannot collect' USING ERRCODE='55000'; END IF;
 IF NEW.order_id IS NOT NULL AND (o.id IS NULL OR NEW.order_id IS DISTINCT FROM o.id) THEN
  RAISE EXCEPTION 'SwiftPress receipt order scope is inconsistent' USING ERRCODE='55000'; END IF;
 IF NEW.installment_kind='balance' AND (o.id IS NULL OR NEW.order_id IS DISTINCT FROM o.id OR s.status<>'converted'
   OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND installment_kind='deposit' AND status='successful' AND NOT exceptional_receipt)) THEN
  RAISE EXCEPTION 'SwiftPress balance requires the canonical deposited order' USING ERRCODE='55000'; END IF;
 IF s.order_type='registered' AND NEW.installment_kind IN ('full','deposit') AND NEW.method<>'gcash_online' THEN
  RAISE EXCEPTION 'SwiftPress initial Registered payment requires online GCash' USING ERRCODE='55000'; END IF;
 IF NEW.status='successful' AND NEW.method='gcash_online' AND NOT public.swiftpress_is_service_role_request() THEN
  RAISE EXCEPTION 'SwiftPress online settlement requires the trusted gateway' USING ERRCODE='42501'; END IF;
 IF NEW.status='successful' AND NEW.installment_kind='balance' AND NEW.method IN ('cash','gcash_counter')
  AND (public.current_user_role() IS DISTINCT FROM 'branch_admin' OR NOT public.is_branch_admin_for(NEW.branch_id)
   OR NEW.metadata->>'collector_id' IS DISTINCT FROM public.current_profile_id()::text) THEN
  RAISE EXCEPTION 'SwiftPress counter receipt requires its assigned collector' USING ERRCODE='42501'; END IF;
 IF NEW.installment_kind='deposit' AND NEW.method<>'gcash_online' THEN
  RAISE EXCEPTION 'SwiftPress deposit requires online GCash' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.swiftpress_mr08_guard_claim_or_queue() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE o public.orders%ROWTYPE;
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=NEW.order_id FOR UPDATE;
 IF o.closed_at IS NOT NULL THEN
  IF TG_TABLE_NAME='claim_tokens' THEN
   IF NEW.status::text='active' THEN RAISE EXCEPTION 'SwiftPress closed order cannot claim or requeue' USING ERRCODE='55000'; END IF;
  ELSIF NEW.removed_at IS NULL THEN
   RAISE EXCEPTION 'SwiftPress closed order cannot claim or requeue' USING ERRCODE='55000'; END IF;
 END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.swiftpress_mr08_guard_release_record() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
BEGIN
 PERFORM 1 FROM public.orders WHERE id=NEW.order_id FOR UPDATE;
 IF NOT public.swiftpress_order_financially_clear(NEW.order_id) THEN
  RAISE EXCEPTION 'SwiftPress release requires a fully settled open order' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.close_mr08_order(p_order_id uuid,p_approval_reference text,p_confirm_physical_safe_stop boolean)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog' AS $f$
DECLARE o public.orders%ROWTYPE; row record; v_position integer:=0; n timestamptz:=clock_timestamp();
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR NOT(public.is_branch_admin_for(o.branch_id) OR public.is_super_admin()) THEN
  RAISE EXCEPTION 'SwiftPress closure requires an authorized active administrator' USING ERRCODE='42501'; END IF;
 -- Same lane lock as Start, before any submission/order row locks.
 PERFORM pg_advisory_xact_lock(hashtextextended(o.branch_id::text||':'||o.queue_lane::text,0));
 PERFORM 1 FROM public.order_submissions WHERE id=o.submission_id FOR UPDATE;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
 IF p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 500 THEN
  RAISE EXCEPTION 'Documented external approval reference is required' USING ERRCODE='22023'; END IF;
 IF o.closed_at IS NOT NULL THEN
  IF o.closure_approval_reference IS DISTINCT FROM btrim(p_approval_reference) THEN
   RAISE EXCEPTION 'SwiftPress closure evidence is immutable' USING ERRCODE='PT409'; END IF;
  RETURN jsonb_build_object('order_id',o.id,'closed_at',o.closed_at,'already_closed',true);
 END IF;
 IF o.status='completed' OR EXISTS(SELECT 1 FROM public.release_records WHERE order_id=o.id AND action_type='order_released') THEN
  RAISE EXCEPTION 'Released orders cannot be closed' USING ERRCODE='55000'; END IF;
 IF o.status='processing' AND p_confirm_physical_safe_stop IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'Physical production safe-stop confirmation is required' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_mr08_assert_attempts_terminal(o.submission_id);
 UPDATE public.orders SET closed_at=n,closure_actor=public.current_profile_id(),closure_approval_reference=btrim(p_approval_reference),
  physical_safe_stop_at=CASE WHEN status='processing' THEN n END,
  physical_safe_stop_actor=CASE WHEN status='processing' THEN public.current_profile_id() END WHERE id=o.id;
 UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=n,
  invalidation_reason='order_closed',invalidated_by=public.current_profile_id() WHERE order_id=o.id AND status='active';
 UPDATE public.queue_entries SET removed_at=n,removal_reason='order_closed' WHERE order_id=o.id AND removed_at IS NULL;
 FOR row IN SELECT id FROM public.queue_entries WHERE branch_id=o.branch_id AND queue_lane=o.queue_lane
   AND removed_at IS NULL ORDER BY queue_entries.position,id LOOP
  v_position:=v_position+1; UPDATE public.queue_entries SET position=v_position WHERE id=row.id;
 END LOOP;
 INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
 VALUES(o.id,o.status,o.status,'admin',public.current_profile_id(),
   'Permanently closed before external refund disbursement; approval: '||btrim(p_approval_reference),n);
 IF o.queue_lane='standard' THEN PERFORM public.swiftpress_recalculate_standard_estimates(o.branch_id); END IF;
 RETURN jsonb_build_object('order_id',o.id,'closed_at',n,'already_closed',false);
END $f$;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr08_guard_submission(),public.swiftpress_mr08_guard_order(),
 public.swiftpress_mr08_guard_payment(),public.swiftpress_mr08_guard_claim_or_queue(),public.swiftpress_mr08_guard_release_record() TO postgres;
RESET ROLE;
CREATE TRIGGER mr08_guard_submission BEFORE INSERT OR UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_submission();
CREATE TRIGGER mr08_guard_order BEFORE INSERT OR UPDATE OR DELETE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_order();
CREATE TRIGGER mr08_guard_payment BEFORE INSERT OR UPDATE OR DELETE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_payment();
CREATE TRIGGER mr08_guard_claim BEFORE INSERT OR UPDATE ON public.claim_tokens FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_claim_or_queue();
CREATE TRIGGER mr08_guard_queue BEFORE INSERT OR UPDATE ON public.queue_entries FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_claim_or_queue();
CREATE TRIGGER mr08_guard_release BEFORE INSERT ON public.release_records FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr08_guard_release_record();
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE ALL ON FUNCTION public.swiftpress_mr08_guard_submission(),public.swiftpress_mr08_guard_order(),
 public.swiftpress_mr08_guard_payment(),public.swiftpress_mr08_guard_claim_or_queue(),public.swiftpress_mr08_guard_release_record(),
 public.close_mr08_order(uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.close_mr08_order(uuid,text,boolean) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr08_guard_submission(),public.swiftpress_mr08_guard_order(),
 public.swiftpress_mr08_guard_payment(),public.swiftpress_mr08_guard_claim_or_queue(),public.swiftpress_mr08_guard_release_record() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF EXISTS((SELECT * FROM mr08_memberships_before EXCEPT SELECT * FROM pg_auth_members)
 UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr08_memberships_before)) THEN
 RAISE EXCEPTION 'MR-08 temporary authority leaked' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
