-- October 13 approved local correction. Gate B attempt-finality rules are unchanged.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE correction_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE correction_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE correction_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.swiftpress_mr08_guard_order()'::regprocedure,'public.get_mr08_payment_state(uuid)'::regprocedure);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
ALTER TABLE public.orders ADD COLUMN closure_reason text;
ALTER TABLE public.orders DROP CONSTRAINT orders_mr08_closure_evidence;
ALTER TABLE public.orders ADD CONSTRAINT orders_mr08_closure_evidence CHECK (
 (closed_at IS NULL AND closure_actor IS NULL AND closure_approval_reference IS NULL AND closure_reason IS NULL
  AND physical_safe_stop_at IS NULL AND physical_safe_stop_actor IS NULL)
 OR (closed_at IS NOT NULL AND closure_actor IS NOT NULL AND status <> 'completed'
  AND ((closure_reason IS NOT NULL AND length(btrim(closure_reason)) BETWEEN 1 AND 500 AND closure_approval_reference IS NULL)
   OR (closure_reason IS NULL AND closure_approval_reference IS NOT NULL AND length(btrim(closure_approval_reference)) BETWEEN 1 AND 500))
  AND (status <> 'processing' OR (physical_safe_stop_at IS NOT NULL AND physical_safe_stop_actor IS NOT NULL AND physical_safe_stop_actor=closure_actor))));
GRANT SELECT(closure_reason), UPDATE(closure_reason) ON public.orders TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_guard_order()'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$NEW.closure_approval_reference,NEW.physical_safe_stop_at$old$,'')))/length($old$NEW.closure_approval_reference,NEW.physical_safe_stop_at$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.swiftpress_mr08_guard_order()' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$NEW.closure_approval_reference,NEW.physical_safe_stop_at$old$,$new$NEW.closure_approval_reference,NEW.closure_reason,NEW.physical_safe_stop_at$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_guard_order()'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$OLD.closure_approval_reference,OLD.physical_safe_stop_at$old$,'')))/length($old$OLD.closure_approval_reference,OLD.physical_safe_stop_at$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.swiftpress_mr08_guard_order()' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$OLD.closure_approval_reference,OLD.physical_safe_stop_at$old$,$new$OLD.closure_approval_reference,OLD.closure_reason,OLD.physical_safe_stop_at$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_guard_order()'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$,'')))/length($old$to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.swiftpress_mr08_guard_order()' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$,$new$to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'-'closure_reason'$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_guard_order()'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$,'')))/length($old$to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.swiftpress_mr08_guard_order()' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'$old$,$new$to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'-'closure_reason'$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.get_mr08_payment_state(uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$'contract_version',1$old$,'')))/length($old$'contract_version',1$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.get_mr08_payment_state(uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$'contract_version',1$old$,$new$'contract_version',2$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.get_mr08_payment_state(uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$'closure_approval_reference',o.closure_approval_reference,$old$,'')))/length($old$'closure_approval_reference',o.closure_approval_reference,$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.get_mr08_payment_state(uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$'closure_approval_reference',o.closure_approval_reference,$old$,$new$'closure_approval_reference',o.closure_approval_reference,'closure_reason',o.closure_reason,$new$);
 EXECUTE d;
END $patch$;
CREATE FUNCTION public.close_mr08_order_with_reason(p_order_id uuid,p_reason text,p_confirm_physical_safe_stop boolean)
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
 IF p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 500 THEN
  RAISE EXCEPTION 'A business closure reason is required' USING ERRCODE='22023'; END IF;
 IF o.closed_at IS NOT NULL THEN
  IF o.closure_reason IS DISTINCT FROM btrim(p_reason) THEN
   RAISE EXCEPTION 'SwiftPress closure evidence is immutable' USING ERRCODE='PT409'; END IF;
  RETURN jsonb_build_object('order_id',o.id,'closed_at',o.closed_at,'already_closed',true);
 END IF;
 IF o.status='completed' OR EXISTS(SELECT 1 FROM public.release_records WHERE order_id=o.id AND action_type='order_released') THEN
  RAISE EXCEPTION 'Released orders cannot be closed' USING ERRCODE='55000'; END IF;
 IF o.status='processing' AND p_confirm_physical_safe_stop IS DISTINCT FROM true THEN
  RAISE EXCEPTION 'Physical production safe-stop confirmation is required' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_mr08_assert_attempts_terminal(o.submission_id);
 UPDATE public.orders SET closed_at=n,closure_actor=public.current_profile_id(),closure_reason=btrim(p_reason),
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
   'Permanently closed by administrator judgment; reason: '||btrim(p_reason),n);
 IF o.queue_lane='standard' THEN PERFORM public.swiftpress_recalculate_standard_estimates(o.branch_id); END IF;
 RETURN jsonb_build_object('order_id',o.id,'closed_at',n,'already_closed',false);
END $f$;
REVOKE ALL ON FUNCTION public.close_mr08_order_with_reason(uuid,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.close_mr08_order_with_reason(uuid,text,boolean) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM correction_members EXCEPT SELECT * FROM pg_auth_members)
 UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM correction_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM correction_schema)
 OR EXISTS(SELECT 1 FROM correction_functions b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
 RAISE EXCEPTION 'Correction changed protected function metadata or leaked temporary authority' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
