BEGIN;

GRANT swiftpress_registered_order_owner, swiftpress_function_owner
TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public
TO swiftpress_registered_order_owner, swiftpress_function_owner;

SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.recover_guest_canonical_order_engine(
  p_guest_session_id uuid, p_guest_branch_id uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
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
  WHERE guest_session_id = p_guest_session_id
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
$function$;

REVOKE ALL ON FUNCTION public.recover_guest_canonical_order_engine(uuid,uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.recover_guest_canonical_order_engine(uuid,uuid)
TO swiftpress_function_owner;

CREATE FUNCTION public.get_branch_admin_walk_in_claim_recovery_state(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  IF p_order_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery input is invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM public.get_branch_admin_context();
  v_branch_id := public.current_branch_id();

  SELECT pg_catalog.jsonb_build_object(
    'order_id', o.id, 'order_reference', o.order_reference,
    'service_code', o.service_code, 'generation_number', t.generation_number
  ) INTO v_result
  FROM public.orders o
  JOIN public.claim_tokens t ON t.order_id = o.id
  WHERE o.id = p_order_id AND o.branch_id = v_branch_id
    AND o.order_type = 'walk_in' AND o.customer_id IS NULL
    AND o.guest_session_id IS NOT NULL AND o.queue_lane = 'standard'
    AND o.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
    AND o.status = 'ready_for_claiming'
    AND EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id = o.id AND p.status = 'successful')
    AND t.status = 'active' AND t.encrypted_token IS NOT NULL
    AND t.invalidated_at IS NULL AND t.invalidation_reason IS NULL
    AND t.invalidated_by IS NULL AND t.generation_number > 0
    AND pg_catalog.btrim(t.token_hash) <> ''
    AND t.token_fingerprint ~ '^[0-9a-f]{12}$';
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.regenerate_branch_admin_walk_in_claim_credential(
  p_order_id uuid, p_expected_generation integer
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token_row public.claim_tokens%ROWTYPE;
  v_branch_id uuid;
  v_actor_id uuid;
  v_now timestamptz;
  v_token text;
  v_fingerprint text;
  v_key text;
  v_attempt integer;
  v_count integer;
BEGIN
  IF p_order_id IS NULL OR p_expected_generation IS NULL OR p_expected_generation < 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery input is invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM public.get_branch_admin_context();
  v_branch_id := public.current_branch_id();
  v_actor_id := public.current_profile_id();

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_order_id::text || ':guest-claim-recovery', 0)
  );
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND OR v_order.branch_id IS DISTINCT FROM v_branch_id
     OR NOT public.is_branch_admin_for(v_order.branch_id)
     OR v_order.order_type <> 'walk_in' OR v_order.customer_id IS NOT NULL
     OR v_order.guest_session_id IS NULL OR v_order.queue_lane <> 'standard'
     OR v_order.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     OR v_order.status <> 'ready_for_claiming'
     OR NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id = p_order_id AND p.status = 'successful') THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_token_row FROM public.claim_tokens
  WHERE order_id = p_order_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND OR v_token_row.generation_number IS DISTINCT FROM p_expected_generation THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = '40001';
  END IF;
  IF v_token_row.encrypted_token IS NULL OR pg_catalog.btrim(v_token_row.token_hash) = ''
     OR v_token_row.token_fingerprint !~ '^[0-9a-f]{12}$'
     OR v_token_row.invalidated_at IS NOT NULL
     OR v_token_row.invalidation_reason IS NOT NULL OR v_token_row.invalidated_by IS NOT NULL
     OR v_token_row.generation_number < 1 OR v_token_row.generation_number >= 32767 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = '55000';
  END IF;

  v_key := public.swiftpress_claim_token_encryption_key();
  FOR v_attempt IN 1..10 LOOP
    v_token := pg_catalog.lpad((100000 + ((('x' || pg_catalog.encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 900000)))::text, 6, '0');
    v_fingerprint := pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token, 'sha256'), 'hex'), 1, 12);
    EXIT WHEN v_fingerprint <> v_token_row.token_fingerprint;
  END LOOP;
  IF v_fingerprint = v_token_row.token_fingerprint THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential generation is unavailable' USING ERRCODE = '55000';
  END IF;

  v_now := pg_catalog.clock_timestamp();
  UPDATE public.claim_tokens SET status = 'invalidated', encrypted_token = NULL,
    invalidated_at = v_now, invalidation_reason = 'regenerated', invalidated_by = v_actor_id
  WHERE id = v_token_row.id AND status = 'active';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = '40001';
  END IF;

  INSERT INTO public.claim_tokens (
    order_id, generation_number, status, token_hash, encrypted_token,
    token_fingerprint, generated_by
  ) VALUES (
    p_order_id, (v_token_row.generation_number + 1)::smallint, 'active',
    extensions.crypt(v_token, extensions.gen_salt('bf', 10)),
    pg_catalog.encode(extensions.pgp_sym_encrypt(v_token, v_key, 'cipher-algo=aes256,compress-algo=0'), 'base64'),
    v_fingerprint, v_actor_id
  );

  INSERT INTO public.release_records (
    order_id, branch_id, action_type, verification_method, performed_by,
    order_reference_snapshot, customer_display_name_snapshot,
    order_type_snapshot, token_fingerprint, metadata, occurred_at
  ) VALUES (
    p_order_id, v_order.branch_id, 'token_regenerated', NULL, v_actor_id,
    v_order.order_reference, v_order.customer_display_name_snapshot,
    v_order.order_type, v_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', v_order.service_code,
      'previous_generation', v_token_row.generation_number,
      'new_generation', v_token_row.generation_number + 1,
      'previous_token_fingerprint', v_token_row.token_fingerprint,
      'recovery_reason', 'guest_access_unavailable'
    ), v_now
  );

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id, 'order_reference', v_order.order_reference,
    'service_code', v_order.service_code,
    'generation_number', v_token_row.generation_number + 1, 'token', v_token
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_branch_admin_walk_in_claim_recovery_state(uuid),
  public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_walk_in_claim_recovery_state(uuid),
  public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)
TO authenticated;

RESET ROLE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.recover_guest_canonical_order(p_session_id uuid, p_access_token text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE v_session jsonb;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest recovery requires the trusted server boundary'
      USING ERRCODE = '42501';
  END IF;
  v_session := public.validate_guest_access_token(p_session_id, p_access_token);
  IF v_session ->> 'status' IS DISTINCT FROM 'anchored' THEN
    RAISE EXCEPTION 'SwiftPress Guest order tracking is unavailable' USING ERRCODE = 'P0002';
  END IF;
  RETURN public.recover_guest_canonical_order_engine(
    p_session_id, (v_session ->> 'branch_id')::uuid
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.recover_guest_canonical_order(uuid,text)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.recover_guest_canonical_order(uuid,text) TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public
FROM swiftpress_registered_order_owner, swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner, swiftpress_function_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
COMMIT;
