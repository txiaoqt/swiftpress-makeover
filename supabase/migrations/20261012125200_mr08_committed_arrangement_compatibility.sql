BEGIN;
CREATE TEMP TABLE mr08_proc_before ON COMMIT DROP AS SELECT to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid='public.get_registered_customer_payment_state(uuid)'::regprocedure;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_registered_customer_payment_state(uuid)'::regprocedure),chr(13),''))<>'dcbf396888e1cf6d136105e9780cb7c4' THEN RAISE EXCEPTION 'Unexpected effective payment projection' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'submission_status',s.status,'total_amount',s.total_amount,'payment_arrangement',s.payment_arrangement,'payment_id',p.id,'payment_status',p.status,'provider_reference',p.provider_reference,'order_id',o.id,'order_reference',o.order_reference,'order_status',o.status) INTO v_result FROM public.order_submissions AS s LEFT JOIN LATERAL(SELECT * FROM public.payments WHERE submission_id=s.id ORDER BY created_at DESC LIMIT 1) AS p ON true LEFT JOIN public.orders AS o ON o.id=p.order_id WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.service_code IN('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing') AND s.status IN('payment_pending','converted');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress payment state is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid='public.get_registered_customer_payment_state(uuid)'::regprocedure) IS DISTINCT FROM (SELECT metadata FROM mr08_proc_before) THEN RAISE EXCEPTION 'Payment projection metadata changed' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
