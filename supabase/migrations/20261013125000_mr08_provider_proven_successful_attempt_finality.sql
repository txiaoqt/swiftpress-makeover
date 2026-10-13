-- Option A: documented one-success-per-session finality plus canonical signed receipt evidence.
-- Source: https://docs.paymongo.com/docs/payment-channels-key-concepts (October 13, 2026).
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE correction_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE correction_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE correction_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.swiftpress_mr08_assert_attempts_terminal(uuid)'::regprocedure,'public.get_mr08_payment_state(uuid)'::regprocedure);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE FUNCTION public.swiftpress_mr08_attempt_is_terminal(p public.payments)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT COALESCE(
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
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr08_attempt_is_terminal(public.payments) FROM PUBLIC,anon,authenticated,service_role;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_assert_attempts_terminal(uuid)'::regprocedure);
 old text:=$old$NOT (metadata ? 'noncollectible_resolution_reference' AND metadata ? 'noncollectible_resolved_by'
     AND metadata ? 'noncollectible_resolved_at')$old$;
BEGIN
 old:=replace(old,chr(13),'');
 IF position(old IN replace(d,chr(13),''))=0 THEN RAISE EXCEPTION 'Unexpected terminal-attempt guard baseline' USING ERRCODE='55000'; END IF;
 d:=replace(replace(d,chr(13),''),old,'NOT public.swiftpress_mr08_attempt_is_terminal(payments)');
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.get_mr08_payment_state(uuid)'::regprocedure),chr(13),'');
 old text:=$old$NOT (metadata ? 'noncollectible_resolution_reference' AND metadata ? 'noncollectible_resolved_by' AND metadata ? 'noncollectible_resolved_at')$old$;
BEGIN
 IF position(old IN d)=0 OR position($old$p.metadata ? 'noncollectible_resolution_reference'$old$ IN d)=0 THEN RAISE EXCEPTION 'Unexpected financial-attempt projection baseline' USING ERRCODE='55000'; END IF;
 d:=replace(d,old,'NOT public.swiftpress_mr08_attempt_is_terminal(payments)');
 d:=replace(d,$old$p.metadata ? 'noncollectible_resolution_reference'$old$,'public.swiftpress_mr08_attempt_is_terminal(p)');
 EXECUTE d;
END $patch$;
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
