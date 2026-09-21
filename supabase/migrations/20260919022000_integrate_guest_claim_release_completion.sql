BEGIN;

GRANT swiftpress_registered_order_owner, swiftpress_function_owner
TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public
TO swiftpress_registered_order_owner, swiftpress_function_owner;

-- Guest claim presentation reads only the active credential created by the
-- existing Ready transition for a canonical four-service Walk-In order.
CREATE POLICY claim_tokens_guest_claim_owner_select
ON public.claim_tokens
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND status = 'active'
  AND encrypted_token IS NOT NULL
  AND invalidated_at IS NULL
  AND invalidation_reason IS NULL
  AND invalidated_by IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.orders AS order_record
    WHERE order_record.id = claim_tokens.order_id
      AND order_record.order_type = 'walk_in'
      AND order_record.customer_id IS NULL
      AND order_record.guest_session_id IS NOT NULL
      AND order_record.queue_lane = 'standard'
      AND order_record.status = 'ready_for_claiming'
      AND order_record.service_code IN (
        'book_binding', 'bw_print', 'colored_print', 'photo_print'
      )
  )
);

-- Make the cryptographic dependency explicit for the protected claim reader.
GRANT EXECUTE ON FUNCTION extensions.pgp_sym_decrypt(bytea,text)
TO swiftpress_registered_order_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_guest_claim_credential_engine(
  p_order_id uuid,
  p_guest_session_id uuid,
  p_guest_branch_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
  v_key text;
BEGIN
  IF p_order_id IS NULL
     OR p_guest_session_id IS NULL
     OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest claim input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest claim requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  v_key := pg_catalog.current_setting('app.settings.jwt_secret', true);
  IF v_key IS NULL OR v_key = '' THEN
    RAISE EXCEPTION 'SwiftPress claim credential is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'order_id', order_record.id,
    'order_reference', order_record.order_reference,
    'token', extensions.pgp_sym_decrypt(
      pg_catalog.decode(token_record.encrypted_token, 'base64'),
      v_key
    )
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.services AS service_record
    ON service_record.code = order_record.service_code
   AND service_record.is_active
   AND service_record.allows_walk_in_orders
  JOIN public.claim_tokens AS token_record
    ON token_record.order_id = order_record.id
   AND token_record.status = 'active'
   AND token_record.encrypted_token IS NOT NULL
   AND token_record.invalidated_at IS NULL
   AND token_record.invalidation_reason IS NULL
   AND token_record.invalidated_by IS NULL
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = p_guest_branch_id
    AND order_record.guest_session_id = p_guest_session_id
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'ready_for_claiming'
    AND order_record.service_code IN (
      'book_binding', 'bw_print', 'colored_print', 'photo_print'
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress claim credential is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_guest_claim_credential_engine(uuid,uuid,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_claim_credential_engine(uuid,uuid,uuid)
TO swiftpress_registered_order_owner, swiftpress_function_owner;

RESET ROLE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.get_guest_claim_credential(
  p_session_id uuid,
  p_access_token text,
  p_order_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_session jsonb;
  v_branch_id uuid;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest claim requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;

  v_session := public.validate_guest_access_token(p_session_id, p_access_token);
  v_branch_id := (v_session ->> 'branch_id')::uuid;

  RETURN public.get_guest_claim_credential_engine(
    p_order_id,
    p_session_id,
    v_branch_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_guest_claim_credential(uuid,text,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_claim_credential(uuid,text,uuid)
TO service_role;

-- Completion is bridged into the existing Guest sanitizer in the same release
-- transaction. Any sanitization failure aborts the order transition.
CREATE FUNCTION public.sanitize_guest_session_after_order_completed()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_sanitized boolean;
BEGIN
  IF OLD.status = 'ready_for_claiming'
     AND NEW.status = 'completed'
     AND NEW.order_type = 'walk_in'
     AND NEW.customer_id IS NULL
     AND NEW.guest_session_id IS NOT NULL
     AND NEW.queue_lane = 'standard'
     AND NEW.service_code IN (
       'book_binding', 'bw_print', 'colored_print', 'photo_print'
     ) THEN
    v_sanitized := public.sanitize_guest_session(
      NEW.guest_session_id,
      'order_completed'::public.guest_session_termination_reason
    );

    IF NOT v_sanitized
       AND NOT EXISTS (
         SELECT 1
         FROM public.guest_sessions AS session_record
         WHERE session_record.id = NEW.guest_session_id
           AND session_record.status = 'terminated'
           AND session_record.sanitized_at IS NOT NULL
           AND session_record.termination_reason IN (
             'order_completed'::public.guest_session_termination_reason,
             'fallback_timeout'::public.guest_session_termination_reason
           )
       ) THEN
      RAISE EXCEPTION 'SwiftPress completed Guest session sanitization failed'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sanitize_guest_session_after_order_completed()
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sanitize_guest_session_after_order_completed()
TO postgres;

RESET ROLE;

CREATE TRIGGER sanitize_guest_session_after_order_completed
AFTER UPDATE OF status ON public.orders
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION public.sanitize_guest_session_after_order_completed();

SET ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.sanitize_guest_session_after_order_completed()
FROM postgres;
RESET ROLE;

REVOKE CREATE ON SCHEMA public
FROM swiftpress_registered_order_owner, swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner, swiftpress_function_owner
FROM postgres;

NOTIFY pgrst, 'reload schema';

COMMIT;
