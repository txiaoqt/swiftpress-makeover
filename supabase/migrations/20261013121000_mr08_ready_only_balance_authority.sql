-- October 13 approved local correction. Gate B attempt-finality rules are unchanged.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE correction_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE correction_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE correction_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,'public.attach_registered_customer_paymongo_checkout(uuid,text,text)'::regprocedure,'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,'public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure,'public.swiftpress_mr08_guard_payment()'::regprocedure);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$v_order.status='completed'$old$,'')))/length($old$v_order.status='completed'$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.get_or_create_registered_customer_paymongo_payment(uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$v_order.status='completed'$old$,$new$v_order.status<>'ready_for_claiming'$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$pg_catalog.jsonb_build_object('provider_api_version','v2')$old$,'')))/length($old$pg_catalog.jsonb_build_object('provider_api_version','v2')$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.get_or_create_registered_customer_paymongo_payment(uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$pg_catalog.jsonb_build_object('provider_api_version','v2')$old$,$new$pg_catalog.jsonb_build_object('provider_api_version','v2') || CASE WHEN v_kind='balance' THEN jsonb_build_object('balance_authorized_order_id',v_order.id,'balance_authorized_at',clock_timestamp(),'balance_authorized_status','ready_for_claiming') ELSE '{}'::jsonb END$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$ELSIF v_payment.amount<>v_amount$old$,'')))/length($old$ELSIF v_payment.amount<>v_amount$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.get_or_create_registered_customer_paymongo_payment(uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$ELSIF v_payment.amount<>v_amount$old$,$new$ELSIF (v_kind='balance' AND (v_payment.metadata->>'balance_authorized_order_id' IS DISTINCT FROM v_order.id::text OR v_payment.metadata->>'balance_authorized_status' IS DISTINCT FROM 'ready_for_claiming' OR v_payment.metadata->>'balance_authorized_at' IS NULL)) OR v_payment.amount<>v_amount$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.attach_registered_customer_paymongo_checkout(uuid,text,text)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$  SELECT payment_record.* INTO v_payment$old$,'')))/length($old$  SELECT payment_record.* INTO v_payment$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.attach_registered_customer_paymongo_checkout(uuid,text,text)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$  SELECT payment_record.* INTO v_payment$old$,$new$  IF EXISTS(SELECT 1 FROM public.payments WHERE id=p_payment_id AND installment_kind='balance') THEN
    PERFORM 1 FROM public.orders WHERE submission_id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
    IF NOT EXISTS(SELECT 1 FROM public.orders o JOIN public.payments p ON p.submission_id=o.submission_id
      WHERE p.id=p_payment_id AND o.status='ready_for_claiming' AND o.closed_at IS NULL
      AND p.metadata->>'balance_authorized_order_id'=o.id::text AND p.metadata->>'balance_authorized_status'='ready_for_claiming'
      AND p.metadata->>'balance_authorized_at' IS NOT NULL) THEN
      RAISE EXCEPTION 'Balance checkout requires Ready for Claiming authorization' USING ERRCODE='55000';
    END IF;
  END IF;
  SELECT payment_record.* INTO v_payment$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL$old$,'')))/length($old$IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL$old$,$new$IF v_submission.status<>'converted' OR v_balance_order.id IS NULL OR v_balance_order.closed_at IS NOT NULL
      OR v_payment.metadata->>'balance_authorized_order_id' IS DISTINCT FROM v_balance_order.id::text
      OR v_payment.metadata->>'balance_authorized_status' IS DISTINCT FROM 'ready_for_claiming'
      OR v_payment.metadata->>'balance_authorized_at' IS NULL$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$o.status='completed'$old$,'')))/length($old$o.status='completed'$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$o.status='completed'$old$,$new$o.status<>'ready_for_claiming'$new$);
 EXECUTE d;
END $patch$;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.swiftpress_mr08_guard_payment()'::regprocedure); before_source text;
BEGIN
 IF (length(d)-length(replace(d,$old$ IF NEW.installment_kind='balance' AND (o.id IS NULL$old$,'')))/length($old$ IF NEW.installment_kind='balance' AND (o.id IS NULL$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected correction baseline: public.swiftpress_mr08_guard_payment()' USING ERRCODE='55000';
 END IF;
 d:=replace(d,$old$ IF NEW.installment_kind='balance' AND (o.id IS NULL$old$,$new$ IF NEW.installment_kind='balance' THEN
  IF TG_OP='UPDATE' AND ROW(NEW.metadata->>'balance_authorized_order_id',NEW.metadata->>'balance_authorized_at',NEW.metadata->>'balance_authorized_status')
    IS DISTINCT FROM ROW(OLD.metadata->>'balance_authorized_order_id',OLD.metadata->>'balance_authorized_at',OLD.metadata->>'balance_authorized_status') THEN
    RAISE EXCEPTION 'Balance initiation evidence is immutable' USING ERRCODE='55000'; END IF;
  IF NEW.method IN ('cash','gcash_counter') OR NEW.status='pending' THEN
    IF o.status IS DISTINCT FROM 'ready_for_claiming' THEN RAISE EXCEPTION 'Balance is payable only when Ready for Claiming' USING ERRCODE='55000'; END IF;
  END IF;
  IF NEW.method='gcash_online' AND (NEW.metadata->>'balance_authorized_order_id' IS DISTINCT FROM o.id::text
    OR NEW.metadata->>'balance_authorized_status' IS DISTINCT FROM 'ready_for_claiming' OR NEW.metadata->>'balance_authorized_at' IS NULL) THEN
    RAISE EXCEPTION 'Balance requires protected initiation evidence' USING ERRCODE='55000'; END IF;
 END IF;
 IF NEW.installment_kind='balance' AND (o.id IS NULL$new$);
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
