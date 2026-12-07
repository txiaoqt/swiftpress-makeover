-- Human-approved customer exit policy. Additive, local candidate only.
-- Application first; database second. No new public application table.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE customer_exit_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE customer_exit_metadata ON COMMIT DROP AS SELECT p.oid,to_jsonb(p)-'prosrc' AS value FROM pg_proc p;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM pg_auth_members WHERE
  roleid IN ('swiftpress_registered_order_owner'::regrole,'swiftpress_function_owner'::regrole,'swiftpress_file_analysis_owner'::regrole) AND member='postgres'::regrole AND grantor='postgres'::regrole)
  OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') OR has_schema_privilege('swiftpress_function_owner','public','CREATE') OR has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') THEN
  RAISE EXCEPTION 'Customer cancellation installation authority differs' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
CREATE SCHEMA swiftpress_customer_exit AUTHORIZATION swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE ALL ON SCHEMA swiftpress_customer_exit FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT REFERENCES(id) ON public.order_submissions,public.payments TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_customer_exit REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
CREATE TABLE swiftpress_customer_exit.sessions (
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),
 disconnect_after timestamptz NOT NULL,
 state text NOT NULL DEFAULT 'active' CHECK(state IN ('active','requested','reconciling','cancelled','paid')),
 cause text CHECK(cause IN ('leave','logout','disconnected')),
 requested_at timestamptz, cancelled_at timestamptz,
 payment_handoff_until timestamptz,
 claim_id uuid, claim_until timestamptz,
 next_attempt_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts>=0),
 CHECK((requested_at IS NULL)=(cause IS NULL)),
 CHECK((state='cancelled')=(cancelled_at IS NOT NULL))
);
CREATE INDEX customer_exit_due ON swiftpress_customer_exit.sessions(next_attempt_at,submission_id)
 WHERE state IN ('requested','reconciling');
CREATE INDEX customer_exit_disconnected ON swiftpress_customer_exit.sessions(disconnect_after,submission_id) WHERE state='active';
CREATE TABLE swiftpress_customer_exit.participants (
 submission_id uuid NOT NULL REFERENCES swiftpress_customer_exit.sessions(submission_id),
 participant_id uuid NOT NULL,generation uuid NOT NULL DEFAULT gen_random_uuid(),
 expires_at timestamptz NOT NULL,close_hint_at timestamptz,
 PRIMARY KEY(submission_id,participant_id)
);
CREATE INDEX customer_exit_participant_deadline ON swiftpress_customer_exit.participants(submission_id,expires_at);
CREATE TABLE swiftpress_customer_exit.checkouts (
 payment_id uuid PRIMARY KEY REFERENCES public.payments(id),
 submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 request jsonb NOT NULL CHECK(jsonb_typeof(request)='object'),
 state text NOT NULL CHECK(state IN ('dispatched','unknown','attached','rejected','noncollectible','paid')),
 checkout_id text CHECK(checkout_id IS NULL OR checkout_id~'^cs_[A-Za-z0-9]+$'),
 dispatch_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 recovery_before timestamptz DEFAULT clock_timestamp()+interval '23 hours',
 uncertain boolean NOT NULL DEFAULT false,
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX customer_exit_checkout_submission ON swiftpress_customer_exit.checkouts(submission_id,payment_id);
ALTER TABLE swiftpress_customer_exit.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_customer_exit.sessions FORCE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_customer_exit.participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_customer_exit.participants FORCE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_customer_exit.checkouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_customer_exit.checkouts FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_customer_exit.sessions TO swiftpress_registered_order_owner USING(true) WITH CHECK(true);
CREATE POLICY owner_only ON swiftpress_customer_exit.participants TO swiftpress_registered_order_owner USING(true) WITH CHECK(true);
CREATE POLICY owner_only ON swiftpress_customer_exit.checkouts TO swiftpress_registered_order_owner USING(true) WITH CHECK(true);
REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_customer_exit FROM PUBLIC,anon,authenticated,service_role;

-- A counter payment selection is a submitted Guest order. Only the unfinished
-- online-only Pending Guest shell may enter customer-draft cancellation.
CREATE FUNCTION swiftpress_customer_exit.eligible(p_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_id
  AND s.origin IS DISTINCT FROM 'staff_initiated'
  AND ((s.order_type='registered' AND s.customer_id IS NOT NULL AND s.guest_session_id IS NULL AND s.status IN ('draft','payment_pending'))
   OR (s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status IN ('draft','payment_pending','converted')))
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id AND p.status='successful')
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id AND NOT
   (s.order_type='walk_in' AND o.status='pending' AND o.confirmed_at IS NULL AND o.closed_at IS NULL
    AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id AND p.method='gcash_online' AND p.provider='paymongo' AND p.status IN ('pending','failed','expired'))
    AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id AND p.method<>'gcash_online' AND p.status IN ('pending','successful'))
    AND NOT EXISTS(SELECT 1 FROM public.queue_entries q WHERE q.order_id=o.id))))
$f$;
CREATE FUNCTION swiftpress_customer_exit.authorize(p_id uuid,p_guest uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_id AND
  ((p_guest IS NULL AND s.order_type='registered' AND s.customer_id=public.current_profile_id()
     AND public.current_user_role()='customer')
   OR (p_guest IS NOT NULL AND public.swiftpress_is_service_role_request() AND s.order_type='walk_in'
    AND s.customer_id IS NULL AND s.guest_session_id=p_guest AND EXISTS
     (SELECT 1 FROM public.guest_sessions g WHERE g.id=p_guest AND g.status IN ('open','anchored') AND g.sanitized_at IS NULL)))) THEN
  RAISE EXCEPTION 'Customer ordering session unavailable' USING ERRCODE='42501';
 END IF;
END $f$;
CREATE FUNCTION public.open_customer_order_session(p_submission_id uuid,p_guest_session_id uuid DEFAULT NULL) RETURNS text
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 PERFORM swiftpress_customer_exit.authorize(p_submission_id,p_guest_session_id);
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state='paid') THEN RETURN 'protected'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state<>'active') THEN RETURN 'closed'; END IF;
 IF NOT swiftpress_customer_exit.eligible(p_submission_id) THEN RETURN 'protected'; END IF;
 PERFORM public.refresh_customer_draft_compatibility(p_submission_id,NULL);
 INSERT INTO swiftpress_customer_exit.sessions(submission_id,disconnect_after)
 VALUES(p_submission_id,clock_timestamp()+interval '15 minutes') ON CONFLICT DO NOTHING;
 UPDATE swiftpress_customer_exit.sessions SET disconnect_after=greatest(disconnect_after,public.legacy_customer_order_active(p_submission_id)) WHERE submission_id=p_submission_id;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id
  AND disconnect_after<=clock_timestamp() AND coalesce(payment_handoff_until,'-infinity')<=clock_timestamp()) THEN RETURN 'closed'; END IF;
 RETURN 'active';
END $f$;
CREATE FUNCTION public.customer_order_participation(p_submission_id uuid,p_participant_id uuid,p_generation uuid DEFAULT NULL,
 p_action text DEFAULT 'join',p_guest_session_id uuid DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE generation uuid; now_at timestamptz:=clock_timestamp();
BEGIN
 IF p_participant_id IS NULL OR p_action IS NULL OR p_action NOT IN ('join','renew','close')
  OR (p_action<>'join' AND p_generation IS NULL) THEN RAISE EXCEPTION 'Invalid participation' USING ERRCODE='22023'; END IF;
 PERFORM swiftpress_customer_exit.authorize(p_submission_id,p_guest_session_id);
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF NOT swiftpress_customer_exit.eligible(p_submission_id) OR NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions
   WHERE submission_id=p_submission_id AND state='active' AND
    (disconnect_after>now_at OR payment_handoff_until>now_at)) THEN
  RAISE EXCEPTION 'Ordering session closed' USING ERRCODE='55000'; END IF;
 PERFORM public.refresh_customer_draft_compatibility(p_submission_id,p_participant_id);
 IF p_action='join' THEN
  INSERT INTO swiftpress_customer_exit.participants(submission_id,participant_id,expires_at)
  VALUES(p_submission_id,p_participant_id,now_at+interval '15 minutes') ON CONFLICT(submission_id,participant_id)
   DO UPDATE SET expires_at=EXCLUDED.expires_at WHERE participants.expires_at>now_at;
  SELECT p.generation INTO generation FROM swiftpress_customer_exit.participants p
   WHERE submission_id=p_submission_id AND participant_id=p_participant_id AND expires_at>now_at;
 ELSE
  UPDATE swiftpress_customer_exit.participants p SET expires_at=now_at+interval '15 minutes',
   close_hint_at=CASE WHEN p_action='close' THEN now_at ELSE NULL END
  WHERE submission_id=p_submission_id AND participant_id=p_participant_id AND p.generation=p_generation
   AND expires_at>now_at RETURNING p.generation INTO generation;
 END IF;
 IF generation IS NULL THEN RAISE EXCEPTION 'Stale participant' USING ERRCODE='PT409'; END IF;
 UPDATE swiftpress_customer_exit.sessions SET disconnect_after=(SELECT max(expires_at) FROM swiftpress_customer_exit.participants
  WHERE submission_id=p_submission_id) WHERE submission_id=p_submission_id;
 RETURN jsonb_build_object('protocol',1,'generation',generation);
END $f$;
CREATE FUNCTION public.request_customer_order_cancellation(p_submission_id uuid,p_guest_session_id uuid DEFAULT NULL) RETURNS text
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 PERFORM swiftpress_customer_exit.authorize(p_submission_id,p_guest_session_id);
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state='cancelled') THEN RETURN 'already_canceled'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state='paid') THEN RETURN 'protected'; END IF;
 IF NOT swiftpress_customer_exit.eligible(p_submission_id) THEN RETURN 'protected'; END IF;
 INSERT INTO swiftpress_customer_exit.sessions(submission_id,disconnect_after,state,cause,requested_at)
 VALUES(p_submission_id,clock_timestamp(),'requested','leave',clock_timestamp())
 ON CONFLICT(submission_id) DO UPDATE SET state='requested',cause=coalesce(sessions.cause,'leave'),
  requested_at=coalesce(sessions.requested_at,EXCLUDED.requested_at),next_attempt_at=clock_timestamp()
 WHERE sessions.state='active';
 RETURN 'accepted';
END $f$;

-- Trusted server journals the complete original checkout request BEFORE dispatch.
-- No browser can supply a payment finality observation or checkout payload.
CREATE FUNCTION public.customer_checkout_open(p_submission_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted checkout gateway required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 RETURN EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id AND status<>'pending' AND closed_at IS NULL)
 OR NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state<>'active');
END $f$;
CREATE FUNCTION public.begin_customer_checkout(p_payment_id uuid,p_request jsonb) RETURNS text
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE payment public.payments%ROWTYPE; previous record;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted checkout gateway required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
 SELECT * INTO payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
 IF NOT FOUND OR payment.status<>'pending' OR payment.provider IS DISTINCT FROM 'paymongo' OR payment.method<>'gcash_online'
  OR jsonb_typeof(p_request) IS DISTINCT FROM 'object' OR octet_length(p_request::text)>8000
  OR p_request->>'paymentId' IS DISTINCT FROM payment.id::text
  OR p_request->>'submissionId' IS DISTINCT FROM payment.submission_id::text
  OR p_request->>'idempotencyKey' IS DISTINCT FROM payment.idempotency_key
  OR p_request->>'amountCentavos' IS DISTINCT FROM ((payment.amount*100)::bigint)::text
  OR p_request->>'successUrl' !~ '^https?://' OR p_request->>'cancelUrl' !~ '^https?://'
  OR nullif(btrim(p_request->>'serviceDisplayName'),'') IS NULL THEN
  RAISE EXCEPTION 'Invalid checkout request identity' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT 1 FROM public.orders WHERE submission_id=payment.submission_id AND status<>'pending' AND closed_at IS NULL) THEN RETURN 'legacy'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=payment.submission_id AND state<>'active') THEN RETURN 'closed'; END IF;
 IF NOT swiftpress_customer_exit.eligible(payment.submission_id) THEN RETURN 'legacy'; END IF;
 SELECT * INTO previous FROM swiftpress_customer_exit.checkouts WHERE payment_id=p_payment_id;
 IF FOUND AND previous.request IS DISTINCT FROM p_request THEN RAISE EXCEPTION 'Checkout request changed' USING ERRCODE='PT409'; END IF;
 IF FOUND AND (previous.state IN ('paid','noncollectible') OR previous.recovery_before IS NULL OR previous.recovery_before<=clock_timestamp()) THEN RETURN 'closed'; END IF;
 INSERT INTO swiftpress_customer_exit.checkouts(payment_id,submission_id,request,state)
 VALUES(payment.id,payment.submission_id,p_request,'dispatched') ON CONFLICT(payment_id) DO UPDATE
 SET state='dispatched',uncertain=checkouts.uncertain OR checkouts.state IN ('dispatched','unknown'),updated_at=clock_timestamp();
 RETURN 'started';
END $f$;
CREATE FUNCTION public.record_customer_checkout(p_payment_id uuid,p_state text,p_checkout_id text DEFAULT NULL) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE payment public.payments%ROWTYPE;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted checkout gateway required' USING ERRCODE='42501'; END IF;
 IF p_state IS NULL OR p_state NOT IN ('attached','unknown','rejected') OR
  (p_state='attached' AND (p_checkout_id IS NULL OR p_checkout_id!~'^cs_[A-Za-z0-9]+$')) THEN
  RAISE EXCEPTION 'Invalid checkout observation' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
 SELECT * INTO payment FROM public.payments WHERE id=p_payment_id;
 UPDATE swiftpress_customer_exit.checkouts SET state=CASE WHEN p_state='rejected' AND uncertain THEN 'unknown' ELSE p_state END,
  checkout_id=coalesce(checkout_id,p_checkout_id),uncertain=uncertain OR p_state='unknown',updated_at=clock_timestamp()
 WHERE payment_id=p_payment_id AND state NOT IN ('paid','noncollectible')
  AND (p_checkout_id IS NULL OR checkout_id IS NULL OR checkout_id=p_checkout_id);
 IF NOT FOUND THEN RETURN false; END IF;
 IF p_state='attached' THEN
  UPDATE swiftpress_customer_exit.sessions SET payment_handoff_until=clock_timestamp()+interval '4 hours'
  WHERE submission_id=payment.submission_id AND state='active';
 END IF;
 RETURN NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=payment.submission_id AND state<>'active');
END $f$;

CREATE FUNCTION public.claim_customer_order_cancellation(p_site_url text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE work record; payment record; request_value jsonb; payments_value jsonb:='[]'::jsonb; service_name text; base_path text;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted cancellation worker required' USING ERRCODE='42501'; END IF;
 IF p_site_url IS NULL OR p_site_url!~'^https?://[^/[:space:]]+$' OR length(p_site_url)>500 THEN
  RAISE EXCEPTION 'Invalid site origin' USING ERRCODE='22023'; END IF;
 SELECT x.* INTO work FROM swiftpress_customer_exit.sessions x WHERE
  ((x.state IN ('requested','reconciling') AND x.next_attempt_at<=clock_timestamp()) OR
   (x.state='active' AND x.disconnect_after<=clock_timestamp()
    AND coalesce(x.payment_handoff_until,'-infinity')<=clock_timestamp()
    AND NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.participants a WHERE a.submission_id=x.submission_id AND a.expires_at>clock_timestamp())))
  AND (x.claim_until IS NULL OR x.claim_until<=clock_timestamp())
 ORDER BY x.next_attempt_at,x.submission_id LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 -- Match all payment handlers: parent first, then private state/payment rows.
 PERFORM 1 FROM public.order_submissions WHERE id=work.submission_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO work FROM swiftpress_customer_exit.sessions WHERE submission_id=work.submission_id FOR UPDATE;
 IF work.state NOT IN ('active','requested','reconciling') OR work.claim_until>clock_timestamp() THEN RETURN NULL; END IF;
 IF work.state='active' AND (work.disconnect_after>clock_timestamp() OR work.payment_handoff_until>clock_timestamp()
  OR EXISTS(SELECT 1 FROM swiftpress_customer_exit.participants WHERE submission_id=work.submission_id AND expires_at>clock_timestamp())) THEN RETURN NULL; END IF;
 IF work.state='active' AND public.legacy_customer_order_active(work.submission_id)>clock_timestamp() THEN
  UPDATE swiftpress_customer_exit.sessions SET disconnect_after=public.legacy_customer_order_active(work.submission_id) WHERE submission_id=work.submission_id; RETURN NULL;
 END IF;
 IF NOT swiftpress_customer_exit.eligible(work.submission_id) THEN
  UPDATE swiftpress_customer_exit.sessions SET state='paid',claim_id=NULL,claim_until=NULL WHERE submission_id=work.submission_id;
  RETURN NULL;
 END IF;
 IF (SELECT count(*) FROM public.payments WHERE submission_id=work.submission_id)>10 THEN
  UPDATE swiftpress_customer_exit.sessions SET next_attempt_at=clock_timestamp()+interval '1 hour' WHERE submission_id=work.submission_id;
  RETURN NULL;
 END IF;
 UPDATE swiftpress_customer_exit.sessions SET state='reconciling',requested_at=coalesce(requested_at,clock_timestamp()),
  cause=coalesce(cause,'disconnected'),claim_id=gen_random_uuid(),claim_until=clock_timestamp()+interval '45 seconds',
  attempts=attempts+1 WHERE submission_id=work.submission_id RETURNING * INTO work;
 FOR payment IN SELECT p.* FROM public.payments p WHERE p.submission_id=work.submission_id ORDER BY p.id FOR UPDATE LOOP
  IF payment.provider IS DISTINCT FROM 'paymongo' OR payment.method<>'gcash_online' THEN
   payments_value:=payments_value||jsonb_build_array(jsonb_build_object('payment_id',payment.id,'state','non_provider'));
   CONTINUE;
  END IF;
  SELECT c.request INTO request_value FROM swiftpress_customer_exit.checkouts c WHERE c.payment_id=payment.id;
  IF NOT FOUND THEN
   SELECT display_name INTO service_name FROM public.services WHERE code=(SELECT service_code FROM public.order_submissions WHERE id=work.submission_id);
   IF EXISTS(SELECT 1 FROM public.order_submissions WHERE id=work.submission_id AND order_type='walk_in') THEN
    base_path:='/guest/order/draft/'||work.submission_id::text||'/payment';
    request_value:=jsonb_build_object('successUrl',p_site_url||base_path||'?returned=success','cancelUrl',p_site_url||base_path||'?payment=cancelled');
   ELSE
    request_value:=jsonb_build_object('successUrl',p_site_url||'/order/payment-return/'||work.submission_id::text||'?returned=success',
      'cancelUrl',p_site_url||'/order/draft/'||work.submission_id::text||'/review?payment=cancelled');
   END IF;
   request_value:=request_value||jsonb_build_object('amountCentavos',(payment.amount*100)::bigint,'paymentId',payment.id,
    'submissionId',work.submission_id,'idempotencyKey',payment.idempotency_key,'serviceDisplayName',service_name);
   -- Legacy lost-response recovery uses the original idempotency key. A provider
   -- mismatch/rejection is uncertainty, never manufactured noncollectibility.
   INSERT INTO swiftpress_customer_exit.checkouts(payment_id,submission_id,request,state,checkout_id,uncertain,recovery_before)
   VALUES(payment.id,work.submission_id,request_value,'unknown',payment.provider_reference,true,NULL);
  END IF;
  payments_value:=payments_value||(SELECT jsonb_build_array(jsonb_build_object('payment_id',c.payment_id,
   'state',c.state,'checkout_id',coalesce(c.checkout_id,payment.provider_reference),'request',c.request,'uncertain',c.uncertain,'recovery_before',c.recovery_before))
   FROM swiftpress_customer_exit.checkouts c WHERE c.payment_id=payment.id);
 END LOOP;
 RETURN jsonb_build_object('protocol',1,'submission_id',work.submission_id,'claim_id',work.claim_id,'payments',payments_value);
END $f$;
CREATE FUNCTION public.record_customer_checkout_recovery(p_claim uuid,p_payment_id uuid,p_checkout_id text,p_checkout_url text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE sid uuid;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted cancellation worker required' USING ERRCODE='42501'; END IF;
 SELECT submission_id INTO sid FROM public.payments WHERE id=p_payment_id;
 PERFORM 1 FROM public.order_submissions WHERE id=sid FOR UPDATE;
 IF p_checkout_id IS NULL OR p_checkout_id!~'^cs_[A-Za-z0-9]+$' OR (p_checkout_url IS NOT NULL AND p_checkout_url!~'^https://checkout[.]paymongo[.]com/')
  OR NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=sid AND state='reconciling' AND claim_id=p_claim AND claim_until>clock_timestamp())
  THEN RETURN false; END IF;
 UPDATE swiftpress_customer_exit.checkouts SET checkout_id=p_checkout_id,state='attached',updated_at=clock_timestamp()
 WHERE payment_id=p_payment_id AND (checkout_id IS NULL OR checkout_id=p_checkout_id) AND state NOT IN ('paid','noncollectible');
 IF NOT FOUND THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.payments WHERE id=p_payment_id AND status IN ('failed','expired') AND provider_reference=p_checkout_id) THEN RETURN true; END IF;
 UPDATE public.payments SET provider_reference=p_checkout_id,metadata=CASE WHEN p_checkout_url IS NULL THEN metadata ELSE metadata||jsonb_build_object('checkout_url',p_checkout_url) END
 WHERE id=p_payment_id AND status='pending' AND (provider_reference IS NULL OR provider_reference=p_checkout_id);
 RETURN FOUND;
END $f$;
CREATE FUNCTION public.finish_customer_order_cancellation(p_claim uuid,p_observations jsonb) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE work record; observation jsonb; payment record; result_state text; all_terminal boolean:=true;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted cancellation worker required' USING ERRCODE='42501'; END IF;
 IF p_observations IS NULL OR jsonb_typeof(p_observations)<>'array' OR jsonb_array_length(p_observations)>10 OR octet_length(p_observations::text)>10000 THEN
  RAISE EXCEPTION 'Invalid provider observations' USING ERRCODE='22023'; END IF;
 SELECT submission_id INTO work FROM swiftpress_customer_exit.sessions WHERE claim_id=p_claim;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=work.submission_id FOR UPDATE;
 SELECT * INTO work FROM swiftpress_customer_exit.sessions WHERE submission_id=work.submission_id FOR UPDATE;
 IF work.state<>'reconciling' OR work.claim_id IS DISTINCT FROM p_claim OR work.claim_until<=clock_timestamp() THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.payments WHERE submission_id=work.submission_id AND status='successful') OR
  EXISTS(SELECT 1 FROM jsonb_array_elements(p_observations) x WHERE x->>'state'='paid') THEN
  UPDATE swiftpress_customer_exit.sessions SET state='paid',claim_id=NULL,claim_until=NULL WHERE submission_id=work.submission_id;
  RETURN true;
 END IF;
 IF NOT swiftpress_customer_exit.eligible(work.submission_id) THEN RETURN false; END IF;
 FOR payment IN SELECT p.* FROM public.payments p WHERE p.submission_id=work.submission_id ORDER BY p.id FOR UPDATE LOOP
  SELECT x INTO observation FROM jsonb_array_elements(p_observations) x WHERE x->>'payment_id'=payment.id::text;
  result_state:=observation->>'state';
  IF NOT FOUND OR result_state IS DISTINCT FROM 'noncollectible' OR
   (SELECT count(*) FROM jsonb_array_elements(p_observations) x WHERE x->>'payment_id'=payment.id::text)<>1 THEN all_terminal:=false; CONTINUE; END IF;
  IF payment.provider='paymongo' THEN
   IF NOT EXISTS(SELECT 1 FROM swiftpress_customer_exit.checkouts c WHERE c.payment_id=payment.id AND
    ((c.state='rejected' AND NOT c.uncertain AND c.checkout_id IS NULL AND payment.provider_reference IS NULL)
     OR (c.checkout_id IS NOT NULL AND observation->>'checkout_id'=c.checkout_id AND payment.provider_reference=c.checkout_id))) THEN
    all_terminal:=false; CONTINUE;
   END IF;
  ELSE all_terminal:=false;
  END IF;
 END LOOP;
 IF NOT all_terminal THEN
  UPDATE swiftpress_customer_exit.sessions SET state='requested',claim_id=NULL,claim_until=NULL,
   next_attempt_at=clock_timestamp()+make_interval(secs=>least(3600,60*(1<<least(attempts,5)))) WHERE submission_id=work.submission_id;
  RETURN true;
 END IF;
 -- Submission lock makes this mutually exclusive with every signed paid callback.
 -- Permanent payment evidence is retained; only uncollected attempts expire.
 UPDATE swiftpress_customer_exit.checkouts SET state='noncollectible',updated_at=clock_timestamp()
 WHERE submission_id=work.submission_id;
 UPDATE public.payments SET status='expired',expires_at=least(coalesce(expires_at,clock_timestamp()),clock_timestamp()) WHERE submission_id=work.submission_id AND status='pending';
 -- Final mutation/retention fencing is added below, after protected guard installation.
 UPDATE swiftpress_customer_exit.sessions SET state='cancelled',cancelled_at=clock_timestamp(),claim_id=NULL,claim_until=NULL
 WHERE submission_id=work.submission_id;
 UPDATE public.orders SET closed_at=clock_timestamp(),closure_approval_reference='customer-unsubmitted-cancellation'
 WHERE submission_id=work.submission_id AND order_type='walk_in' AND status='pending' AND closed_at IS NULL;
 UPDATE public.order_submissions SET status='expired' WHERE id=work.submission_id;
 PERFORM public.retire_customer_cancelled_analyses(work.submission_id);
 RETURN true;
END $f$;

CREATE FUNCTION swiftpress_customer_exit.cleanup_due(p_id uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT x.cancelled_at FROM swiftpress_customer_exit.sessions x JOIN public.order_submissions s ON s.id=x.submission_id
 WHERE x.submission_id=p_id AND x.state='cancelled' AND s.status='expired'
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=p_id AND p.status='successful')
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=p_id AND NOT
   (o.order_type='walk_in' AND o.status='pending' AND o.confirmed_at IS NULL AND o.closed_at IS NOT NULL
    AND o.closure_approval_reference='customer-unsubmitted-cancellation'))
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=p_id AND NOT
   (p.provider='paymongo' AND p.method='gcash_online' AND p.status IN ('failed','expired') AND EXISTS
    (SELECT 1 FROM swiftpress_customer_exit.checkouts c WHERE c.payment_id=p.id AND c.state='noncollectible')))
$f$;
CREATE FUNCTION public.customer_order_cancelled(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_customer_exit.cleanup_due(p_submission_id) IS NOT NULL
$f$;
CREATE FUNCTION public.customer_order_lifecycle_managed(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id)
$f$;
CREATE FUNCTION public.customer_order_cancellation_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE
  (x.state IN ('requested','reconciling') AND x.next_attempt_at<=statement_timestamp() AND
    (x.claim_until IS NULL OR x.claim_until<=statement_timestamp())) OR
  (x.state='active' AND x.disconnect_after<=statement_timestamp() AND coalesce(x.payment_handoff_until,'-infinity')<=statement_timestamp()))
$f$;
RESET ROLE;
CREATE POLICY customer_exit_submission_visibility ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() AND
  (EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=order_submissions.id)
   OR (origin='customer_initiated' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft'
    AND EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.id=guest_session_id AND g.status IN ('open','anchored') AND g.sanitized_at IS NULL))));
CREATE POLICY customer_exit_submission_close ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() AND
  (EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=order_submissions.id)
   OR (origin='customer_initiated' AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND status='draft'
    AND EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.id=guest_session_id AND g.status IN ('open','anchored') AND g.sanitized_at IS NULL))))
 WITH CHECK(status='expired' AND public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=order_submissions.id AND x.state='cancelled'));
CREATE POLICY customer_exit_payment_close ON public.payments FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=payments.submission_id AND x.state IN ('reconciling','cancelled')))
 WITH CHECK(public.swiftpress_is_service_role_request() AND status IN ('pending','expired','failed') AND EXISTS
  (SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=payments.submission_id AND x.state IN ('reconciling','cancelled')));
CREATE POLICY customer_exit_guest_order_close ON public.orders FOR UPDATE TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() AND order_type='walk_in' AND status='pending' AND confirmed_at IS NULL AND EXISTS
  (SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=orders.submission_id AND x.state='cancelled'))
 WITH CHECK(public.swiftpress_is_service_role_request() AND order_type='walk_in' AND status='pending' AND confirmed_at IS NULL
  AND closed_at IS NOT NULL AND closure_approval_reference='customer-unsubmitted-cancellation' AND EXISTS
   (SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=orders.submission_id AND x.state='cancelled'));

SET LOCAL ROLE swiftpress_registered_order_owner;
-- Reject obsolete writers/admissions after durable cancellation intent. Service
-- reconciliation may only preserve checkout identity or expire uncollected work.
CREATE FUNCTION public.guard_customer_order_exit() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE sid uuid; exit_state text; current_value jsonb:=to_jsonb(NEW); previous_value jsonb;
BEGIN
 IF TG_OP='UPDATE' THEN previous_value:=to_jsonb(OLD); END IF;
 IF TG_TABLE_NAME='order_submissions' THEN sid:=NEW.id;
 ELSIF TG_TABLE_NAME='file_analyses' THEN SELECT submission_id INTO sid FROM public.order_files WHERE id=NEW.file_id;
 ELSIF TG_TABLE_NAME='file_page_analyses' THEN SELECT f.submission_id INTO sid FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=NEW.file_analysis_id;
 ELSE sid:=NEW.submission_id; END IF;
 SELECT state INTO exit_state FROM swiftpress_customer_exit.sessions WHERE submission_id=sid;
 IF NOT FOUND THEN RETURN NEW; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=sid FOR UPDATE;
 SELECT state INTO exit_state FROM swiftpress_customer_exit.sessions WHERE submission_id=sid;
 IF exit_state IN ('active','paid') THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='payments' AND current_value->>'status'='successful' AND current_value->>'exceptional_receipt'='true'
  AND public.swiftpress_is_service_role_request() THEN RETURN NEW; END IF;
 IF TG_OP='UPDATE' THEN
  IF TG_TABLE_NAME='order_files' AND exit_state='cancelled' AND public.swiftpress_is_service_role_request() AND
   current_value-ARRAY['deleted_at','deletion_reason','cleanup_claimed_at','cleanup_claim_id','retention_delete_at','updated_at']
    =previous_value-ARRAY['deleted_at','deletion_reason','cleanup_claimed_at','cleanup_claim_id','retention_delete_at','updated_at'] THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME='order_submissions' AND current_value->>'status'='expired' AND
   current_value-ARRAY['status','updated_at']=previous_value-ARRAY['status','updated_at'] THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME='payments' AND public.swiftpress_is_service_role_request() AND current_value->>'status' IN ('pending','expired','failed')
   AND previous_value->>'status'<>'successful' AND current_value-ARRAY['status','expires_at','provider_reference','metadata','updated_at']
    =previous_value-ARRAY['status','expires_at','provider_reference','metadata','updated_at'] THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME='orders' AND public.swiftpress_is_service_role_request() AND exit_state='cancelled' AND previous_value->>'order_type'='walk_in'
   AND previous_value->>'status'='pending' AND previous_value->>'confirmed_at' IS NULL AND previous_value->>'closed_at' IS NULL AND current_value->>'closed_at' IS NOT NULL
   AND current_value->>'closure_approval_reference'='customer-unsubmitted-cancellation' AND
   current_value-ARRAY['closed_at','closure_approval_reference','updated_at']=previous_value-ARRAY['closed_at','closure_approval_reference','updated_at'] THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME='file_analyses' AND previous_value->>'status' IN ('queued','processing') AND current_value->>'status'='failed' AND current_value->>'error_code'='canceled'
   AND current_value->>'total_pages' IS NULL AND current_value->'summary'='{}'::jsonb AND current_value->>'worker_id' IS NULL AND current_value->>'lease_expires_at' IS NULL AND
   current_value-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at']
    =previous_value-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at'] THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME='writes' AND (current_value->>'writer_phase'=previous_value->>'writer_phase'
    OR current_value->>'writer_phase' IN ('storage_accepted','no_write')) THEN RETURN NEW; END IF;
 END IF;
 RAISE EXCEPTION 'Customer ordering session has ended' USING ERRCODE='55000';
END $f$;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.guard_customer_order_exit() TO postgres,swiftpress_function_owner;
RESET ROLE;
-- Install on exact existing commercial/writer boundaries, not unrelated modules.
CREATE TRIGGER customer_exit_submission BEFORE UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE TRIGGER customer_exit_order BEFORE INSERT OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE TRIGGER customer_exit_payment BEFORE INSERT OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE TRIGGER customer_exit_file BEFORE INSERT OR UPDATE ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE TRIGGER customer_exit_analysis BEFORE INSERT OR UPDATE ON public.file_analyses FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE TRIGGER customer_exit_page BEFORE INSERT OR UPDATE ON public.file_page_analyses FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();


RESET ROLE;

-- Retain every existing closure case. The sole additive shape is an automated
-- cancellation of an unpaid Guest online Pending shell. No Human is invented.
DO $closure_shape$
DECLARE original text;
BEGIN
 SELECT pg_get_constraintdef(oid) INTO original FROM pg_constraint
  WHERE conrelid='public.orders'::regclass AND conname='orders_mr08_closure_evidence';
 IF original IS NULL OR position('closure_actor IS NOT NULL' IN original)=0 THEN
  RAISE EXCEPTION 'Closure evidence predecessor differs' USING ERRCODE='55000'; END IF;
 EXECUTE 'ALTER TABLE public.orders DROP CONSTRAINT orders_mr08_closure_evidence';
 EXECUTE 'ALTER TABLE public.orders ADD CONSTRAINT orders_mr08_closure_evidence CHECK ('||
  substring(original FROM 8 FOR length(original)-8)||$new$
  OR (closed_at IS NOT NULL AND closure_actor IS NULL AND closure_reason IS NULL
   AND closure_approval_reference='customer-unsubmitted-cancellation'
   AND order_type='walk_in' AND origin='customer_initiated' AND customer_id IS NULL AND guest_session_id IS NOT NULL
   AND status='pending' AND confirmed_at IS NULL AND physical_safe_stop_at IS NULL AND physical_safe_stop_actor IS NULL))$new$;
END $closure_shape$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.customer_order_exit_closing(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions x WHERE x.submission_id=p_submission_id AND x.state='cancelled')
 AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=p_submission_id AND
  (p.status='successful' OR p.method<>'gcash_online' OR p.status='pending'))
$f$;
CREATE FUNCTION public.customer_order_accepts_exit(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_customer_exit.eligible(p_submission_id) AND NOT EXISTS
  (SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_submission_id AND state<>'active')
$f$;
RESET ROLE;
-- Narrowly scope the original owner's customer/session visibility to this policy.
GRANT SELECT(id,status,sanitized_at) ON public.guest_sessions TO swiftpress_registered_order_owner;
CREATE POLICY customer_exit_guest_visibility ON public.guest_sessions FOR SELECT TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request());
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE TRIGGER customer_exit_write BEFORE INSERT OR UPDATE ON swiftpress_abandoned_drafts.writes FOR EACH ROW EXECUTE FUNCTION public.guard_customer_order_exit();
CREATE FUNCTION public.refresh_customer_draft_compatibility(p_submission_id uuid,p_participant_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 IF EXISTS(SELECT 1 FROM public.order_submissions WHERE id=p_submission_id AND order_type='registered'
   AND customer_id=public.current_profile_id() AND status='draft' AND configuration_locked_at IS NULL) THEN
  IF p_participant_id IS NULL THEN
   IF public.open_registered_draft_session(p_submission_id)<>'active' THEN RAISE EXCEPTION 'Ordering session closed' USING ERRCODE='55000'; END IF;
  ELSE PERFORM public.registered_draft_participation(p_submission_id,p_participant_id,NULL,'join'); END IF;
 END IF;
END $f$;
CREATE OR REPLACE FUNCTION public.cancel_registered_customer_drafts_for_logout(p_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE customer uuid:=swiftpress_abandoned_drafts.require_customer(); item record; accepted integer:=0; remaining boolean;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid logout batch' USING ERRCODE='22023'; END IF;
 FOR item IN SELECT s.id FROM public.order_submissions s WHERE s.customer_id=customer AND s.order_type='registered'
  AND public.customer_order_accepts_exit(s.id) ORDER BY s.id LIMIT p_limit FOR UPDATE OF s LOOP
  IF public.request_customer_order_cancellation(item.id) IN ('accepted','already_canceled') THEN accepted:=accepted+1; END IF;
 END LOOP;
 SELECT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.customer_id=customer AND s.order_type='registered'
  AND public.customer_order_accepts_exit(s.id)) INTO remaining;
 RETURN jsonb_build_object('protocol',1,'accepted',accepted,'already_canceled',0,'protected',0,'remaining',remaining);
END $f$;
CREATE OR REPLACE FUNCTION public.cancel_registered_draft_for_exit(p_submission_id uuid)
 RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 RETURN public.request_customer_order_cancellation(p_submission_id);
END $f$;
RESET ROLE;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.swiftpress_mr08_guard_order()'::regprocedure),chr(13),''))<>'4c7d7122eb6cf2a95db6b39acb4793b7' THEN RAISE EXCEPTION 'Customer exit predecessor differs: public.swiftpress_mr08_guard_order()' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr08_guard_order()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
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
  IF NEW.closure_approval_reference='customer-unsubmitted-cancellation' AND OLD.closed_at IS NULL THEN
   IF CURRENT_USER<>'swiftpress_registered_order_owner' OR NOT public.swiftpress_is_service_role_request()
    OR OLD.order_type<>'walk_in' OR OLD.status<>'pending' OR OLD.confirmed_at IS NOT NULL OR NEW.closed_at IS NULL
    OR NEW.closure_actor IS NOT NULL OR NEW.closure_reason IS NOT NULL
    OR NOT public.customer_order_exit_closing(OLD.submission_id)
    OR (to_jsonb(NEW)-ARRAY['closed_at','closure_approval_reference','updated_at'])
     IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['closed_at','closure_approval_reference','updated_at']) THEN
    RAISE EXCEPTION 'Customer cancellation closure is protected' USING ERRCODE='42501'; END IF;
   RETURN NEW;
  END IF;
  IF ROW(NEW.closed_at,NEW.closure_actor,NEW.closure_approval_reference,NEW.closure_reason,NEW.physical_safe_stop_at,NEW.physical_safe_stop_actor)
   IS DISTINCT FROM ROW(OLD.closed_at,OLD.closure_actor,OLD.closure_approval_reference,OLD.closure_reason,OLD.physical_safe_stop_at,OLD.physical_safe_stop_actor) THEN
   IF CURRENT_USER<>'swiftpress_registered_order_owner' OR
     NOT(public.is_branch_admin_for(OLD.branch_id) OR public.is_super_admin())
     OR NEW.closed_at IS NULL OR NEW.closure_actor IS DISTINCT FROM public.current_profile_id()
     OR (to_jsonb(NEW)-'closed_at'-'closure_actor'-'closure_approval_reference'-'closure_reason'-'physical_safe_stop_at'-'physical_safe_stop_actor'-'updated_at')
       IS DISTINCT FROM (to_jsonb(OLD)-'closed_at'-'closure_actor'-'closure_approval_reference'-'closure_reason'-'physical_safe_stop_at'-'physical_safe_stop_actor'-'updated_at') THEN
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
END $function$
;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.swiftpress_mr08_attempt_is_terminal(public.payments)'::regprocedure),chr(13),''))<>'a24bdf74e995499f7cfee62ad5a52565' THEN RAISE EXCEPTION 'Customer exit predecessor differs: public.swiftpress_mr08_attempt_is_terminal(public.payments)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr08_attempt_is_terminal(p payments)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM swiftpress_customer_exit.checkouts c JOIN swiftpress_customer_exit.sessions x ON x.submission_id=c.submission_id
  WHERE c.payment_id=p.id AND c.submission_id=p.submission_id AND c.state='noncollectible'
   AND x.state IN ('reconciling','cancelled') AND p.status IN ('failed','expired') AND NOT p.exceptional_receipt)
 OR COALESCE(
 (p.metadata ? 'noncollectible_resolution_reference' AND p.metadata ? 'noncollectible_resolved_by' AND p.metadata ? 'noncollectible_resolved_at')
 OR (p.status='successful' AND NOT p.exceptional_receipt AND p.provider='paymongo' AND p.method='gcash_online'
  AND p.paid_at IS NOT NULL AND p.provider_reference ~ '^cs_[A-Za-z0-9]+$'
  AND p.metadata->>'provider_payment_id' ~ '^pay_[A-Za-z0-9]+$'
  AND jsonb_typeof(p.metadata->'livemode')='boolean'
  AND jsonb_typeof(p.metadata->'provider_event_id')='string' AND length(btrim(p.metadata->>'provider_event_id'))>0
  AND jsonb_typeof(p.metadata->'verified_at')='string' AND length(btrim(p.metadata->>'verified_at'))>0
  AND EXISTS(SELECT 1 FROM public.orders o JOIN public.order_submissions s ON s.id=o.submission_id
   WHERE o.id=p.order_id AND o.submission_id=p.submission_id AND o.branch_id=p.branch_id AND s.branch_id=p.branch_id
    AND s.total_amount=o.total_amount AND s.configuration_locked_at IS NOT NULL AND s.status='converted'
    AND CASE WHEN (s.payment_arrangement='full' AND p.installment_kind='full') OR
      (s.payment_arrangement='installments' AND p.installment_kind IN('deposit','balance')) THEN
      (p.amount*100)::bigint=public.swiftpress_installment_centavos(s.total_amount,s.payment_arrangement,p.installment_kind)
      ELSE false END)),false)
$function$
;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.abandon(uuid,text)'::regprocedure),chr(13),''))<>'4ae9e5488dc98c91ea9f9e4a4f3ba9ac' THEN RAISE EXCEPTION 'Customer exit predecessor differs: swiftpress_abandoned_drafts.abandon(uuid,text)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.abandon(p_submission uuid, p_cause text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_row record;
BEGIN
 IF public.customer_order_lifecycle_managed(p_submission) THEN RETURN false; END IF;
 IF p_cause IS NULL OR p_cause NOT IN ('logout','disconnected','leave') THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid abandonment cause';
 END IF;
 IF p_cause='disconnected' THEN
  IF NOT swiftpress_abandoned_drafts.lifecycle_enabled() THEN RETURN false; END IF;
  SELECT id,customer_id,order_type,status,configuration_locked_at INTO v_row
   FROM public.order_submissions WHERE id=p_submission FOR UPDATE SKIP LOCKED;
 ELSE
  SELECT id,customer_id,order_type,status,configuration_locked_at INTO v_row
   FROM public.order_submissions WHERE id=p_submission FOR UPDATE;
 END IF;
 IF NOT FOUND OR v_row.order_type<>'registered' OR v_row.status<>'draft'
  OR v_row.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=p_submission AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission) THEN RETURN false; END IF;
 IF p_cause='disconnected' THEN
  IF NOT swiftpress_abandoned_drafts.lifecycle_enabled() THEN RETURN false; END IF;
  -- Recheck under the submission lock: the discovery snapshot may predate a
  -- heartbeat/join from another legitimate tab.
  PERFORM 1 FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=p_submission AND abandoned_at IS NULL AND automatic_armed
    AND disconnect_after<=clock_timestamp() FOR UPDATE;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
   WHERE submission_id=p_submission AND expires_at>clock_timestamp()) THEN RETURN false; END IF;
 END IF;
 INSERT INTO swiftpress_abandoned_drafts.sessions(submission_id,customer_id,disconnect_after,abandoned_at,cause)
 VALUES(p_submission,v_row.customer_id,clock_timestamp(),clock_timestamp(),p_cause)
 ON CONFLICT(submission_id) DO UPDATE SET abandoned_at=EXCLUDED.abandoned_at,cause=EXCLUDED.cause
 WHERE swiftpress_abandoned_drafts.sessions.abandoned_at IS NULL;
 UPDATE public.order_submissions SET status='expired' WHERE id=p_submission;
 RETURN true;
END $function$
;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.abandoned_draft_schedule_ready()'::regprocedure),chr(13),''))<>'9064bb2e631e1757f1b908d8df11000c' THEN RAISE EXCEPTION 'Customer exit predecessor differs: public.abandoned_draft_schedule_ready()' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$SELECT (
 SELECT swiftpress_abandoned_draft_discovery.legacy_schedule_ready() OR EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c WHERE c.singleton AND c.lifecycle_enabled AND c.schedule_enabled
   AND c.eligibility_enabled AND c.deletion_enabled AND c.identity_mapping_ready AND c.writer_boundary_enabled AND c.writer_model_accepted
   AND (EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.eventual_policy AND q.state='review'
    AND q.blocked_reason IN ('eventual_pending','eventual_retry_pending','operational_complete','operational_review','eventual_identity_or_protection_review','executor_finality_unknown')
    AND q.next_attempt_at<=statement_timestamp())
    OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts a JOIN swiftpress_abandoned_drafts.executions e ON e.id=a.execution_id
     WHERE a.finished_at IS NULL AND e.lease_until<=statement_timestamp())))
) OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled)
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND schedule_enabled
   AND public.customer_order_cancellation_ready())$function$
;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_file_retention.classify(text)'::regprocedure),chr(13),''))<>'71dbf56f808c2e8bfd340dcac4e93377' THEN RAISE EXCEPTION 'Customer exit predecessor differs: swiftpress_file_retention.classify(text)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_file_retention.classify(p_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid; oid uuid; s record; o record; deadline timestamptz; kind text; reason text;
 owners integer; w record; removed_photo record; revision_order uuid; expected_path text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_path IS NULL OR length(p_path)>1024 OR p_path~'[[:cntrl:]\\]' THEN
  RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','invalid_namespace'); END IF;
 IF p_path~'^tarpaulin-revisions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](pdf|png|jpg|jpeg)$' THEN
  revision_order:=split_part(p_path,'/',2)::uuid;
  SELECT submission_id INTO sid FROM public.orders WHERE id=revision_order AND service_code='tarpaulin_printing';
 END IF;
 SELECT count(DISTINCT x.submission_id),min(x.submission_id::text)::uuid INTO owners,oid FROM (
  SELECT submission_id FROM public.order_files WHERE
   (original_bucket='order-files' AND original_object_path=p_path) OR
   (preview_bucket='order-files' AND preview_object_path=p_path) OR
   (tarpaulin_layout_revision_bucket='order-files' AND tarpaulin_layout_revision_object_path=p_path)
  UNION SELECT submission_id FROM swiftpress_abandoned_drafts.writes WHERE bucket='order-files' AND object_path=p_path
  UNION SELECT sid WHERE sid IS NOT NULL) x;
 IF owners<>1 THEN RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','unknown_or_shared_owner'); END IF;
 sid:=oid;
 SELECT id,branch_id,customer_id,guest_session_id,order_type,origin,status,created_at,service_code INTO s FROM public.order_submissions WHERE id=sid;
 SELECT id,status,completed_at,created_at,pricing_snapshot INTO o FROM public.orders WHERE submission_id=sid;
 -- Explicit Photo retirement is independent of the active replacement. Only
 -- genuine current-model, closed exact-version writer evidence admits cleanup.
 IF s.service_code='photo_print' AND o.id IS NULL AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid) THEN
  SELECT f.id,f.file_sequence,f.deleted_at INTO removed_photo FROM public.order_files f WHERE f.submission_id=sid AND f.original_bucket='order-files' AND f.original_object_path=p_path AND f.order_id IS NULL AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND f.cleanup_claimed_at IS NULL AND f.cleanup_claim_id IS NULL;
  IF FOUND THEN
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.logical_file_id IS DISTINCT FROM removed_photo.id OR w.logical_file_sequence IS DISTINCT FROM removed_photo.file_sequence
    OR w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at OR nullif(btrim(w.finality_reference),'') IS NULL
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL OR public.has_unresolved_draft_writes(sid,removed_photo.id) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','writer_finality_missing');
   END IF;
   expected_path:=CASE WHEN s.order_type='registered' AND w.writer='registered_direct' THEN 'registered/'||s.customer_id::text ELSE CASE WHEN s.order_type='walk_in' AND w.writer='guest_signed' THEN 'walk-in/'||s.guest_session_id::text END END||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
   IF expected_path IS DISTINCT FROM p_path OR EXISTS(SELECT 1 FROM public.order_files f WHERE f.id<>removed_photo.id AND (f.original_object_path=p_path OR f.preview_object_path=p_path OR f.tarpaulin_layout_revision_object_path=p_path))
    OR NOT EXISTS(SELECT 1 FROM storage.objects x WHERE x.bucket_id='order-files' AND x.name=p_path AND x.id=w.storage_object_id AND x.version=w.storage_version) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','identity_or_shared_reference_review');
   END IF;
   RETURN jsonb_build_object('classification','photo_removed_due','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',true,'reason',NULL);
  END IF;
 END IF;
 IF swiftpress_customer_exit.cleanup_due(sid) IS NOT NULL THEN
  kind:='expired_draft'; deadline:=swiftpress_customer_exit.cleanup_due(sid);
 ELSIF o.id IS NOT NULL THEN
  IF o.status IN ('pending','confirmed','processing','ready_for_claiming') THEN kind:='protected_order';
  ELSIF o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at) AND o.completed_at>=o.created_at THEN
   deadline:=o.completed_at+interval '1 hour';
   kind:=CASE WHEN deadline>statement_timestamp() THEN 'completed_retained' ELSE 'completed_due' END;
  ELSE kind:='review'; reason:='order_lifecycle'; END IF;
 ELSE
  deadline:=s.created_at+interval '24 hours';
  kind:=CASE WHEN deadline>statement_timestamp() THEN 'active_draft' ELSE 'expired_draft' END;
  IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)) THEN
   kind:='payment_review'; reason:='payment_finality_or_recovery';
  END IF;
 END IF;

 IF kind IN ('completed_due','expired_draft') AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
  WHERE submission_id=sid AND expires_at>statement_timestamp() AND NOT public.customer_order_cancelled(sid)) THEN
  kind:='review'; reason:='active_participant';
 END IF;
 IF kind='completed_due' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND (p.status='pending' OR p.exceptional_receipt OR (p.status<>'successful'
   AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)))) THEN
  kind:='payment_review'; reason:='payment_finality_or_recovery';
 END IF;
 IF kind IN ('completed_due','expired_draft') THEN
  IF o.id IS NULL AND s.status<>'expired' THEN reason:='expiration_pending';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND f.order_id IS NOT NULL AND f.order_id IS DISTINCT FROM o.id) THEN reason:='conflicting_order_reference';
  ELSIF revision_order IS NOT NULL AND revision_order IS DISTINCT FROM o.id THEN reason:='revision_order_mismatch';
  ELSIF swiftpress_customer_exit.cleanup_due(sid) IS NULL AND EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=sid AND validation_status='pending') THEN reason:='validation_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=sid AND a.status IN ('queued','processing')) THEN reason:='analysis_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND public.has_unresolved_draft_writes(sid,f.id)) THEN reason:='writer_finality_missing';

  ELSIF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=sid) OR
    EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=sid) THEN reason:='existing_cleanup_authority';
  ELSIF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes x WHERE x.submission_id=sid AND
    (x.state NOT IN ('resolved','retired') OR x.admission_closed_at IS NULL OR x.finality_verified_at IS NULL
     OR x.finality_verified_at<x.admission_closed_at OR nullif(btrim(x.finality_reference),'') IS NULL
     OR (x.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(x.attempt_id)))) THEN reason:='writer_unresolved';
  ELSIF revision_order IS NOT NULL THEN
   IF s.service_code IS DISTINCT FROM 'tarpaulin_printing'
    OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.order_id=o.id
      AND f.submission_id=sid AND f.deleted_at IS NULL
      AND swiftpress_file_retention.tarpaulin_revision_safe_after(
        o.status::text,o.completed_at,f.tarpaulin_layout_revision_approved_at,
        f.tarpaulin_layout_revision_version,statement_timestamp()))
   THEN reason:='revision_upload_window_or_approval_unproven'; END IF;
  ELSE
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   -- Only qualified exclusive per-attempt namespaces carry deletion proof.
   -- Historical signed revision URLs do not yet have such a producer.
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL THEN reason:='writer_finality_missing';
   ELSE
    IF w.writer='registered_direct' AND s.order_type='registered' AND s.customer_id IS NOT NULL THEN
     expected_path:='registered/'||s.customer_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='guest_signed' AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL THEN
     expected_path:='walk-in/'||s.guest_session_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='manual_managed' AND s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NULL THEN
     expected_path:='manual/'||s.branch_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
     expected_path:='validation-previews/registered/'||sid::text||'/'||w.logical_file_id::text||'/'||w.attempt_id::text||'.pdf';
    END IF;
    IF expected_path IS DISTINCT FROM p_path THEN reason:='namespace_or_writer_model_unsupported'; END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('classification',kind,'submission_id',sid,'order_id',o.id,'due_at',deadline,
  'deletion_ready',kind IN ('completed_due','expired_draft') AND reason IS NULL,'reason',reason);
END $function$
;

RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT USAGE ON SCHEMA swiftpress_customer_exit TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION swiftpress_customer_exit.cleanup_due(uuid) TO swiftpress_function_owner;
RESET ROLE;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
SET LOCAL ROLE swiftpress_file_analysis_owner;
CREATE FUNCTION public.retire_customer_cancelled_analyses(p_submission_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 IF NOT public.swiftpress_is_service_role_request() OR NOT public.customer_order_cancelled(p_submission_id) THEN
  RAISE EXCEPTION 'Confirmed customer cancellation required' USING ERRCODE='42501'; END IF;
 UPDATE public.file_analyses a SET status='failed',error_code='canceled',error_message='Active order canceled by customer.',
  total_pages=NULL,summary='{}'::jsonb,completed_at=clock_timestamp(),worker_id=NULL,lease_expires_at=NULL
 FROM public.order_files f WHERE f.id=a.file_id AND f.submission_id=p_submission_id AND a.status IN ('queued','processing');
END $f$;
RESET ROLE;
CREATE POLICY customer_exit_analysis_retirement ON public.file_analyses FOR UPDATE TO swiftpress_file_analysis_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_files f
  WHERE f.id=file_id AND public.customer_order_cancelled(f.submission_id)))
 WITH CHECK(public.swiftpress_is_service_role_request() AND status='failed' AND error_code='canceled' AND EXISTS
  (SELECT 1 FROM public.order_files f WHERE f.id=file_id AND public.customer_order_cancelled(f.submission_id)));

DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.confirm_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),chr(13),''))<>'4c7ccf10219e910a39fd8637717d59a7' THEN RAISE EXCEPTION 'Payment dispatcher predecessor differs' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.confirm_paymongo_payment(p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text, p_amount_centavos bigint, p_paid_at timestamp with time zone, p_event_id text, p_livemode boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE v_order_type public.order_type;v_customer_id uuid;v_guest_session_id uuid;v_service_code text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501';
  END IF;
  -- Only this already service-gated signed-webhook dispatcher can let a paid
  -- callback win over an unresolved cancellation. Any rejected callback rolls
  -- the state change back in the same transaction. Cancelled work stays closed.
  PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
  UPDATE swiftpress_customer_exit.sessions x SET state='paid',claim_id=NULL,claim_until=NULL
  WHERE x.submission_id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id)
   AND x.state IN ('requested','reconciling') AND EXISTS(SELECT 1 FROM public.payments p WHERE p.id=p_payment_id
    AND p.status='pending' AND p.provider='paymongo' AND p.method='gcash_online'
    AND p.provider_reference=p_checkout_session_id AND (p.amount*100)::bigint=p_amount_centavos);
  SELECT s.order_type,s.customer_id,s.guest_session_id,s.service_code
  INTO v_order_type,v_customer_id,v_guest_session_id,v_service_code
  FROM public.payments p JOIN public.order_submissions s ON s.id=p.submission_id
  WHERE p.id=p_payment_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_order_type='registered' AND v_customer_id IS NOT NULL AND v_guest_session_id IS NULL THEN
    RETURN public.confirm_registered_customer_paymongo_payment(p_payment_id,p_checkout_session_id,
      p_provider_payment_id,p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  ELSIF v_order_type='walk_in' AND v_customer_id IS NULL AND v_guest_session_id IS NOT NULL
        AND v_service_code IN ('book_binding','bw_print','colored_print','photo_print') THEN
    PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
    IF EXISTS(SELECT 1 FROM public.payments WHERE id=p_payment_id AND status<>'pending') THEN
      RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
        p_amount_centavos,p_paid_at,p_event_id,p_livemode);
    END IF;
    RETURN public.confirm_guest_paymongo_payment(p_payment_id,p_checkout_session_id,
      p_provider_payment_id,p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;
  RAISE EXCEPTION 'SwiftPress payment actor identity is inconsistent' USING ERRCODE='55000';
END;
$function$
;
RESET ROLE;

RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.cleanup_file_due(uuid)'::regprocedure),chr(13),''))<>'022ecf787bab398b7ea58bdb5e028347' THEN RAISE EXCEPTION 'Cancellation predecessor changed: swiftpress_abandoned_drafts.cleanup_file_due(uuid)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.cleanup_file_due(p_file_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v record; v_due timestamptz;
BEGIN
 IF EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id AND NOT public.customer_order_cancelled(s.id) AND s.created_at+interval '24 hours'>statement_timestamp()) THEN RETURN NULL; END IF;

 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT f.id,f.submission_id,f.order_id,f.file_sequence,f.storage_scope,f.deleted_at,f.cleanup_claimed_at,
  f.original_bucket,f.original_object_path,f.preview_bucket,f.preview_object_path,
  s.customer_id,s.guest_session_id,s.order_type,s.status AS submission_status,
  s.configuration_locked_at INTO v FROM public.order_files f
  JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF v.deleted_at IS NOT NULL OR v.cleanup_claimed_at IS NOT NULL OR (NOT public.customer_order_cancelled(v.submission_id) AND (v.order_id IS NOT NULL OR v.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v.submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v.submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v.submission_id AND NOT swiftpress_file_retention.noncollectible_payment(status::text,provider::text,exceptional_receipt,metadata))))
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=p_file_id AND status IN ('queued','processing'))
  OR public.has_unresolved_draft_writes(v.submission_id,p_file_id) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file
  CROSS JOIN LATERAL (VALUES(v.original_bucket,v.original_object_path),(v.preview_bucket,v.preview_object_path)) obj(bucket,path)
  WHERE other_file.id<>p_file_id AND obj.path IS NOT NULL AND
   ((other_file.original_bucket=obj.bucket AND other_file.original_object_path=obj.path)
    OR (other_file.preview_bucket=obj.bucket AND other_file.preview_object_path=obj.path))) THEN RETURN NULL; END IF;
 v_due:=swiftpress_customer_exit.cleanup_due(v.submission_id);
 IF v.order_type='registered' AND v.submission_status='expired' AND v.guest_session_id IS NULL THEN
  IF v_due IS NULL THEN SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=v.submission_id AND customer_id=v.customer_id AND abandoned_at IS NOT NULL; END IF;
  -- The namespace check complements the exact ledger and insertion provenance
  -- guard. Prefix matching alone never establishes ownership or finality.
  IF v.storage_scope IS DISTINCT FROM 'registered' OR v.original_bucket IS DISTINCT FROM 'order-files' OR NOT public.cp03a_file_path_matches(v.original_object_path,
   'registered/'||v.customer_id::text||'/'||v.submission_id::text||'/'||v.file_sequence::text) THEN RETURN NULL; END IF;
 ELSIF v.order_type='walk_in' THEN
  IF v_due IS NULL THEN v_due:=swiftpress_abandoned_drafts.guest_due(p_file_id); END IF;
 ELSE RETURN NULL; END IF;
 IF v.preview_object_path IS NOT NULL AND (v.preview_bucket IS DISTINCT FROM 'order-files'
  OR NOT public.cp03a_file_path_matches(v.preview_object_path,'validation-previews/registered/'||v.submission_id::text||'/'||v.id::text||'.pdf'))
 THEN RETURN NULL; END IF;
 IF v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $function$
;
RESET ROLE;


RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure),chr(13),''))<>'25a0145c11946019046872c2008322d0' THEN RAISE EXCEPTION 'Cancellation predecessor changed: swiftpress_abandoned_draft_discovery.legacy_path_due(text)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(p_path text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s record; f record; v_due timestamptz; v_sub uuid; v_seq integer;
 v_guest boolean; v_preview boolean; v_customer uuid;
BEGIN
 IF EXISTS(SELECT 1 FROM public.order_submissions guard_submission WHERE guard_submission.id::text=split_part(p_path,'/',3) AND NOT public.customer_order_cancelled(guard_submission.id) AND guard_submission.created_at+interval '24 hours'>statement_timestamp()) THEN RETURN NULL; END IF;

 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_path IS NULL OR length(p_path)>1024 OR p_path~'[[:cntrl:]\\]' THEN RETURN NULL; END IF;
 v_guest:=p_path~'^walk-in/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*(/[0-9a-f-]{36})?$';
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}(/[0-9a-f-]{36})?[.]pdf$';
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*(/[0-9a-f-]{36})?$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT id,customer_id,guest_session_id,order_type,status,configuration_locked_at
 INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR (NOT public.customer_order_cancelled(v_sub) AND (s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub AND NOT swiftpress_file_retention.noncollectible_payment(status::text,provider::text,exceptional_receipt,metadata))
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())))
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 v_due:=swiftpress_customer_exit.cleanup_due(v_sub);
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   IF v_due IS NULL THEN SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL; END IF;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   IF v_due IS NOT NULL THEN v_due:=v_due+interval '24 hours'; ELSE SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL; END IF;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT id,submission_id,order_id,cleanup_claimed_at,deleted_at,deletion_reason,
  retention_delete_at,file_sequence,original_bucket,original_object_path,preview_bucket,preview_object_path
 INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF (f.order_id IS NOT NULL AND NOT public.customer_order_cancelled(v_sub)) OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR (public.has_unresolved_draft_writes(v_sub,f.id) AND swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,p_path) IS NULL)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   IF coalesce(swiftpress_abandoned_drafts.cleanup_file_due(f.id),swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,p_path)) IS NULL THEN RETURN NULL; END IF;
   v_due:=greatest(v_due,coalesce(swiftpress_abandoned_drafts.cleanup_file_due(f.id),swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,p_path)));
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    ((other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub)
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $function$
;
RESET ROLE;


RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.legacy_file_proven_due(uuid,text)'::regprocedure),chr(13),''))<>'f6fa4b664565d7f20d169c2b968543fa' THEN RAISE EXCEPTION 'Cancellation predecessor changed: swiftpress_abandoned_draft_discovery.legacy_file_proven_due(uuid,text)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.legacy_file_proven_due(p_file uuid, p_path text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE f record; s record; due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT id,submission_id,order_id,deleted_at,cleanup_claimed_at,storage_scope,file_sequence,
  original_bucket,original_object_path,preview_object_path,size_bytes,retention_delete_at,created_at
 INTO f FROM public.order_files WHERE id=p_file AND original_bucket='order-files'
 AND original_object_path=p_path;
 IF NOT FOUND OR (f.order_id IS NOT NULL AND NOT public.customer_order_cancelled(f.submission_id)) OR f.deleted_at IS NOT NULL
 OR f.cleanup_claimed_at IS NOT NULL OR f.preview_object_path IS NOT NULL OR f.size_bytes IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=f.submission_id)
 OR EXISTS(SELECT 1 FROM public.order_files other_file
    WHERE other_file.id<>f.id AND
       ((other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
        OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path)))
 THEN RETURN NULL; END IF;
 SELECT id,order_type,status,customer_id,guest_session_id,configuration_locked_at INTO s
 FROM public.order_submissions WHERE id=f.submission_id;
 IF NOT FOUND OR (NOT public.customer_order_cancelled(s.id) AND (s.configuration_locked_at IS NOT NULL
 OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
 OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND NOT swiftpress_file_retention.noncollectible_payment(status::text,provider::text,exceptional_receipt,metadata))
 OR EXISTS(SELECT 1 FROM public.order_files ofile WHERE ofile.submission_id=s.id AND ofile.order_id IS NOT NULL)))
 OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files af ON af.id=a.file_id
    WHERE af.submission_id=s.id AND a.status IN ('queued','processing'))
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
    WHERE submission_id=s.id AND expires_at>statement_timestamp() AND NOT public.customer_order_cancelled(s.id))
 THEN RETURN NULL; END IF;
 due:=swiftpress_customer_exit.cleanup_due(s.id);
 IF s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL
    AND f.storage_scope='registered' AND
    public.cp03a_file_path_matches(p_path,
      'registered/'||s.customer_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
 THEN
  IF due IS NULL THEN SELECT abandoned_at INTO due FROM swiftpress_abandoned_drafts.sessions
  WHERE submission_id=s.id AND customer_id=s.customer_id AND abandoned_at IS NOT NULL; END IF;
 ELSIF s.order_type='walk_in' AND (s.status='draft' OR public.customer_order_cancelled(s.id)) AND s.customer_id IS NULL
    AND f.storage_scope='walk_in_temporary'
    AND public.cp03a_file_path_matches(p_path,
      'walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
 THEN
  IF due IS NULL THEN due:=swiftpress_abandoned_drafts.guest_due(f.id); ELSE due:=due+interval '24 hours'; END IF;
 ELSE RETURN NULL; END IF;
 IF due IS NULL OR due>statement_timestamp() OR f.created_at>due
   OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
   OR NOT EXISTS(
    SELECT 1 FROM storage.objects o
    JOIN swiftpress_abandoned_draft_discovery.discovered_objects d ON d.path=o.name
    JOIN swiftpress_abandoned_draft_discovery.daily_scan scan ON scan.singleton
    WHERE o.bucket_id='order-files' AND o.name=p_path
     AND o.id=d.object_id AND o.version IS NOT NULL AND o.version=d.storage_version
     AND d.last_present AND d.last_run=scan.run_id AND d.last_seen_at>=due+interval '15 minutes'
     AND d.bytes=f.size_bytes AND o.metadata->>'size'=f.size_bytes::text)
 THEN RETURN NULL; END IF;
 RETURN due;
END $function$
;
RESET ROLE;


RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.coordinate_file_retention(integer)'::regprocedure),chr(13),''))<>'02649a8c7b74512033ae305fd8482a0a' THEN RAISE EXCEPTION 'Cancellation predecessor changed: public.coordinate_file_retention(integer)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.coordinate_file_retention(p_limit integer DEFAULT 10)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE s record; d record; c jsonb; cursor_value text; terminal jsonb; n integer:=0; expired integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid retention bound' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'state','disabled','expired',0,'observed',0); END IF;
 FOR s IN SELECT x.id,x.created_at,x.origin FROM public.order_submissions x WHERE x.status NOT IN ('expired','converted')
  AND NOT public.customer_order_lifecycle_managed(x.id)
  AND x.created_at<=statement_timestamp()-interval '24 hours'
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)
  AND (x.origin<>'staff_initiated' OR NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.expirations e
   WHERE e.submission_id=x.id AND (e.observations>=4 OR e.next_check_at>statement_timestamp())))
  ORDER BY x.created_at,x.id LIMIT p_limit LOOP
  -- The new dedicated authority locks Manual rows; the old restrictive policy remains.
  IF s.origin='staff_initiated' THEN
   terminal:=public.expire_manual_submission_at_deadline(s.id,gen_random_uuid());
   INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
    VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN terminal->>'state'='expired'
     THEN CASE WHEN (terminal->>'payment_review_required')::boolean THEN 'payment_finality_or_recovery'
      ELSE 'writer_and_identity_review' END ELSE terminal->>'state' END)
    ON CONFLICT(submission_id) DO UPDATE SET review_reason=excluded.review_reason;
   IF terminal->>'state'='expired' THEN expired:=expired+1; END IF;
   CONTINUE;
  END IF;
  PERFORM 1 FROM public.order_submissions WHERE id=s.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id) THEN CONTINUE; END IF;
  UPDATE public.order_submissions SET status='expired' WHERE id=s.id;
  INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
   VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
    THEN 'payment_finality_or_recovery' ELSE 'writer_and_identity_review' END) ON CONFLICT DO NOTHING;
  expired:=expired+1;
 END LOOP;
 -- Bounded retries become a durable review/alert after four observations.
 UPDATE swiftpress_file_retention.expirations e SET observations=e.observations+1,
  next_check_at=clock_timestamp()+interval '1 hour' WHERE e.submission_id IN (
   SELECT submission_id FROM swiftpress_file_retention.expirations WHERE observations<4 AND next_check_at<=statement_timestamp()
   ORDER BY next_check_at,submission_id LIMIT p_limit);
 SELECT cursor_path INTO cursor_value FROM swiftpress_file_retention.control WHERE singleton;
 FOR d IN SELECT path,object_id,storage_version,bytes FROM swiftpress_abandoned_draft_discovery.discovered_objects
  WHERE cursor_value IS NULL OR path>cursor_value ORDER BY path LIMIT p_limit LOOP
  c:=swiftpress_file_retention.classify(d.path);
  IF (c->>'due_at' IS NOT NULL OR c->>'classification'='protected_order') AND c->>'submission_id' IS NOT NULL AND d.storage_version IS NOT NULL THEN
   INSERT INTO swiftpress_file_retention.objects(path,submission_id,order_id,due_at,object_id,storage_version,bytes,state,reason)
    VALUES(d.path,(c->>'submission_id')::uuid,(c->>'order_id')::uuid,coalesce((c->>'due_at')::timestamptz,'infinity'::timestamptz),d.object_id,d.storage_version,d.bytes,
     CASE WHEN (c->>'deletion_ready')::boolean THEN 'ready' WHEN c->>'classification' IN ('active_draft','completed_retained','protected_order') THEN 'scheduled' ELSE 'review' END,
     coalesce(c->>'reason',c->>'classification')) ON CONFLICT(path) DO UPDATE SET
      order_id=excluded.order_id,due_at=excluded.due_at,state=excluded.state,reason=excluded.reason
     WHERE objects.claim_id IS NULL
      AND (objects.state IN ('scheduled','ready')
        OR (objects.state='review'
          AND (objects.reason IN ('revision_writer_finality_unavailable','revision_upload_window_or_approval_unproven') OR public.customer_order_cancelled(objects.submission_id))
          AND objects.object_id=excluded.object_id
          AND objects.storage_version=excluded.storage_version
          AND objects.bytes=excluded.bytes))
      AND objects.submission_id=excluded.submission_id;
  END IF;
  UPDATE swiftpress_file_retention.control SET cursor_path=d.path WHERE singleton; n:=n+1;
 END LOOP;
 IF n=0 THEN UPDATE swiftpress_file_retention.control SET cursor_path=NULL WHERE singleton; END IF;
 -- Recover no destructive request. A lost claim/dispatch stays in review.
 UPDATE swiftpress_file_retention.objects SET state='review',reason='dispatch_or_worker_uncertain'
  WHERE state IN ('claimed','dispatched') AND dispatch_before<=clock_timestamp();
 UPDATE swiftpress_file_retention.control SET last_tick=clock_timestamp() WHERE singleton;
 RETURN jsonb_build_object('protocol',1,'state','observed','expired',expired,'observed',n);
END $function$
;
RESET ROLE;


RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.get_guest_order_tracking_engine(uuid,uuid,uuid)'::regprocedure),chr(13),''))<>'b361b9a722498aaeb2a55e2c14c28183' THEN RAISE EXCEPTION 'Cancellation predecessor changed: public.get_guest_order_tracking_engine(uuid,uuid,uuid)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_guest_order_tracking_engine(p_order_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF p_order_id IS NULL
     OR p_guest_session_id IS NULL
     OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest tracking input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest tracking requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'service_code', order_record.service_code,
    'service_display_name', order_record.service_display_name_snapshot,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'status', order_record.status,
    'quantity', order_record.quantity,
    'paper_size', order_record.paper_size,
    'total_pages', order_record.total_pages,
    'total_amount', order_record.total_amount,
    'created_at', order_record.created_at,
    'confirmed_at', order_record.confirmed_at,
    'processing_started_at', order_record.processing_started_at,
    'ready_at', order_record.ready_at,
    'completed_at', order_record.completed_at,
    'estimate', CASE
      WHEN estimate_record.order_id IS NULL THEN NULL
      ELSE pg_catalog.jsonb_build_object(
        'status', estimate_record.status,
        'earliest_ready_at', estimate_record.earliest_ready_at,
        'latest_ready_at', estimate_record.latest_ready_at,
        'unavailable_reason', estimate_record.unavailable_reason,
        'calculated_at', estimate_record.calculated_at
      )
    END,
    'history', COALESCE(history_record.items, '[]'::jsonb)
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record
    ON branch_record.id = order_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = order_record.service_code
   AND service_record.is_active
   AND service_record.allows_walk_in_orders
  LEFT JOIN public.order_estimates AS estimate_record
    ON estimate_record.order_id = order_record.id
   AND estimate_record.branch_id = order_record.branch_id
   AND estimate_record.queue_lane = 'standard'
  LEFT JOIN LATERAL (
    SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'from_status', history_item.from_status,
        'to_status', history_item.to_status,
        'reason', CASE history_item.to_status
          WHEN 'pending' THEN 'Order created'
          WHEN 'confirmed' THEN 'Payment confirmed'
          WHEN 'processing' THEN 'Production started'
          WHEN 'ready_for_claiming' THEN 'Order ready for claiming'
          ELSE NULL
        END,
        'changed_at', history_item.changed_at
      )
      ORDER BY history_item.changed_at, history_item.id
    ) AS items
    FROM public.order_status_history AS history_item
    WHERE history_item.order_id = order_record.id
  ) AS history_record ON true
  WHERE order_record.id = p_order_id AND order_record.closed_at IS NULL
    AND order_record.branch_id = p_guest_branch_id
    AND order_record.guest_session_id = p_guest_session_id
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.service_code IN (
      'book_binding', 'bw_print', 'colored_print', 'photo_print'
    )
    AND order_record.queue_lane = 'standard'
    AND order_record.status IN (
      'pending', 'confirmed', 'processing', 'ready_for_claiming'
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest order tracking is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$
;
RESET ROLE;


RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('public.recover_guest_canonical_order_engine(uuid,uuid)'::regprocedure),chr(13),''))<>'0bcee543cb73b3f1d542b1f1c030e38b' THEN RAISE EXCEPTION 'Cancellation predecessor changed: public.recover_guest_canonical_order_engine(uuid,uuid)' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.recover_guest_canonical_order_engine(p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_order_id uuid;
BEGIN
  IF p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest recovery input is invalid' USING ERRCODE = '22023';
  END IF;
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest recovery requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  SELECT id INTO v_order_id FROM public.orders
  WHERE guest_session_id = p_guest_session_id AND closed_at IS NULL
    AND branch_id = p_guest_branch_id
    AND order_type = 'walk_in' AND customer_id IS NULL
    AND queue_lane = 'standard'
    AND service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
    AND status IN ('pending', 'confirmed', 'processing', 'ready_for_claiming');
  IF v_order_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest order tracking is unavailable' USING ERRCODE = 'P0002';
  END IF;
  RETURN public.get_guest_order_tracking_engine(v_order_id, p_guest_session_id, p_guest_branch_id);
END;
$function$
;
RESET ROLE;
RESET ROLE;
DO $predecessor$ BEGIN IF md5(replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.operational_due(uuid)'::regprocedure),chr(13),''))<>'c28efcd8180ae9673a47f66d83362df3' THEN RAISE EXCEPTION 'Operational cleanup predecessor changed' USING ERRCODE='55000'; END IF; END $predecessor$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.operational_due(p_attempt_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE w record; s record; v_due timestamptz; v_legacy text;
BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes guard_write JOIN public.order_submissions guard_submission ON guard_submission.id=guard_write.submission_id WHERE guard_write.attempt_id=p_attempt_id AND NOT public.customer_order_cancelled(guard_submission.id) AND guard_submission.created_at+interval '24 hours'>statement_timestamp()) THEN RETURN NULL; END IF;

 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed
  AND writer_phase='storage_accepted' AND storage_object_id IS NOT NULL AND nullif(btrim(storage_version),'') IS NOT NULL
  AND writer_generation IS NOT NULL AND slot_generation IS NOT NULL AND storage_model_digest IS NOT NULL
  AND storage_accepted_at>=admission_closed_at AND writer_closed_at>=storage_accepted_at
  AND capability_resolved_at IS NOT NULL AND admission_closed_at IS NOT NULL;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.order_files WHERE id=w.logical_file_id OR id=p_attempt_id)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes other_write WHERE other_write.submission_id=w.submission_id
   AND ((NOT other_write.managed AND other_write.state NOT IN ('resolved','retired'))
    OR (other_write.managed AND (other_write.writer_phase NOT IN ('storage_accepted','no_write')
     OR other_write.writer_closed_at IS NULL OR other_write.capability_resolved_at IS NULL
     OR other_write.admission_closed_at IS NULL
     OR (other_write.writer_phase='storage_accepted' AND (other_write.storage_object_id IS NULL
      OR nullif(btrim(other_write.storage_version),'') IS NULL OR other_write.storage_accepted_at IS NULL
      OR other_write.writer_generation IS NULL OR other_write.storage_model_digest IS NULL
      OR other_write.writer_closed_at<other_write.storage_accepted_at))
     OR (other_write.writer_phase='no_write' AND other_write.storage_object_id IS NOT NULL))))) THEN RETURN NULL; END IF;
 SELECT id,customer_id,guest_session_id,order_type,status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=w.submission_id;
 IF NOT FOUND OR (NOT public.customer_order_cancelled(s.id) AND (s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id AND NOT swiftpress_file_retention.noncollectible_payment(status::text,provider::text,exceptional_receipt,metadata))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=s.id AND expires_at>statement_timestamp())))
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id
   WHERE f.submission_id=s.id AND a.status IN ('queued','processing'))
  OR (NOT public.customer_order_cancelled(s.id) AND EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL))
  OR EXISTS(SELECT 1 FROM public.order_files WHERE (original_bucket=w.bucket AND original_object_path=w.object_path)
   OR (preview_bucket=w.bucket AND preview_object_path=w.object_path))
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=w.logical_file_id AND status IN ('queued','processing')) THEN RETURN NULL; END IF;
 v_due:=swiftpress_customer_exit.cleanup_due(s.id);
 IF s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL THEN
  IF v_due IS NULL THEN SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=s.id AND abandoned_at IS NOT NULL AND customer_id=s.customer_id; END IF;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL THEN
  IF v_due IS NULL THEN SELECT greatest(g.sanitized_at+interval '24 hours',coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours')) INTO v_due
   FROM public.guest_sessions g LEFT JOIN public.order_files f ON f.id=w.logical_file_id AND f.submission_id=s.id
   WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL; END IF;
 ELSE RETURN NULL; END IF;
 IF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
  v_legacy:='validation-previews/registered/'||s.id::text||'/'||w.logical_file_id::text||'.pdf';
 ELSIF w.writer='registered_direct' AND s.order_type='registered' THEN
  v_legacy:='registered/'||s.customer_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSIF w.writer='guest_signed' AND s.order_type='walk_in' THEN
  v_legacy:='walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSE RETURN NULL; END IF;
 IF w.object_path= v_legacy OR NOT public.cp03a_file_path_matches(w.object_path,v_legacy)
  OR (w.writer='validator' AND w.object_path IS DISTINCT FROM left(v_legacy,length(v_legacy)-4)||'/'||w.attempt_id::text||'.pdf')
  OR (w.writer<>'validator' AND w.object_path IS DISTINCT FROM v_legacy||'/'||w.attempt_id::text) OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $function$
;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.legacy_customer_order_active(p_submission_id uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT max(expires_at) FROM swiftpress_abandoned_drafts.participants WHERE submission_id=p_submission_id
$f$;
RESET ROLE;
CREATE POLICY customer_exit_analysis_visibility ON public.file_analyses FOR SELECT TO swiftpress_file_analysis_owner
 USING(public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_files f
  WHERE f.id=file_analyses.file_id AND public.customer_order_cancelled(f.submission_id)));
CREATE POLICY customer_exit_analysis_file_visibility ON public.order_files FOR SELECT TO swiftpress_file_analysis_owner
 USING(public.swiftpress_is_service_role_request() AND public.customer_order_cancelled(submission_id));

DO $acl$
DECLARE f record;
BEGIN
 FOR f IN SELECT p.oid::regprocedure AS signature,p.proname,pg_get_userbyid(p.proowner) AS owner FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'
  AND NOT EXISTS(SELECT 1 FROM customer_exit_metadata m WHERE m.oid=p.oid) LOOP
  EXECUTE format('SET LOCAL ROLE %I',f.owner);
  EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated,service_role',f.signature);
  IF f.proname IN ('open_customer_order_session','customer_order_participation','request_customer_order_cancellation') THEN
   EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated,service_role,swiftpress_function_owner',f.signature);
  ELSIF f.proname IN ('customer_checkout_open','begin_customer_checkout','record_customer_checkout','claim_customer_order_cancellation','record_customer_checkout_recovery','finish_customer_order_cancellation') THEN
   EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role',f.signature);
  END IF;
  IF f.proname IN ('customer_order_cancelled','customer_order_lifecycle_managed','customer_order_cancellation_ready','customer_order_accepts_exit') THEN
   EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO swiftpress_function_owner',f.signature);
  END IF;
  IF f.proname='customer_order_cancelled' THEN EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO swiftpress_file_analysis_owner',f.signature); END IF;
  IF f.proname IN ('refresh_customer_draft_compatibility','legacy_customer_order_active','retire_customer_cancelled_analyses') THEN
   EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO swiftpress_registered_order_owner',f.signature);
  END IF;
  EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO postgres',f.signature);
  RESET ROLE;
 END LOOP;
END $acl$;
-- No existing session is treated as browser-close evidence during installation.
SET LOCAL ROLE swiftpress_registered_order_owner;
INSERT INTO swiftpress_customer_exit.sessions(submission_id,disconnect_after)
 SELECT s.id,greatest(s.created_at+interval '24 hours',clock_timestamp()+interval '15 minutes',public.legacy_customer_order_active(s.id))
 FROM public.order_submissions s WHERE swiftpress_customer_exit.eligible(s.id) ON CONFLICT DO NOTHING;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_function_owner,swiftpress_file_analysis_owner;
REVOKE swiftpress_registered_order_owner,swiftpress_function_owner,swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $postconditions$
BEGIN
 IF EXISTS(SELECT 1 FROM customer_exit_metadata m JOIN pg_proc p ON p.oid=m.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM m.value) THEN
  RAISE EXCEPTION 'Existing function metadata changed' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM customer_exit_members)
  UNION ALL (SELECT * FROM customer_exit_members EXCEPT SELECT * FROM pg_auth_members)) THEN
  RAISE EXCEPTION 'Existing role memberships changed' USING ERRCODE='55000'; END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r')<>43 THEN
  RAISE EXCEPTION 'Public table contract changed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_customer_exit'
  AND c.relkind='r' AND (NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) THEN
  RAISE EXCEPTION 'Private cancellation RLS missing' USING ERRCODE='55000'; END IF;
END $postconditions$;
COMMIT;
