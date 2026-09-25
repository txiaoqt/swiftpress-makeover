BEGIN;

DO $migration$
DECLARE
  v_secret_count bigint;
  v_key text;
  v_jwt_secret text;
  v_role pg_catalog.pg_roles%ROWTYPE;
BEGIN
  IF pg_catalog.to_regnamespace('vault') IS NULL
     OR pg_catalog.to_regclass('vault.secrets') IS NULL
     OR pg_catalog.to_regclass('vault.decrypted_secrets') IS NULL
     OR pg_catalog.to_regprocedure('vault.create_secret(text,text,text,uuid)') IS NULL
     OR pg_catalog.to_regprocedure('extensions.gen_random_bytes(integer)') IS NULL
  THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption requires the expected Supabase Vault facilities'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.claim_tokens
    WHERE status = 'active'
      AND encrypted_token IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Active encrypted SwiftPress claim credentials require Human review before claim-token key migration'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*), pg_catalog.min(decrypted_secret)
  INTO v_secret_count, v_key
  FROM vault.decrypted_secrets
  WHERE name = 'swiftpress_claim_token_encryption_key';

  IF v_secret_count > 1 THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption key is ambiguous in Supabase Vault'
      USING ERRCODE = '55000';
  ELSIF v_secret_count = 0 THEN
    v_key := pg_catalog.encode(extensions.gen_random_bytes(32), 'hex');
    PERFORM vault.create_secret(
      v_key,
      'swiftpress_claim_token_encryption_key',
      'Dedicated SwiftPress claim-token encryption key',
      NULL
    );
  END IF;

  SELECT pg_catalog.count(*), pg_catalog.min(decrypted_secret)
  INTO v_secret_count, v_key
  FROM vault.decrypted_secrets
  WHERE name = 'swiftpress_claim_token_encryption_key';

  IF v_secret_count <> 1
     OR v_key IS NULL
     OR pg_catalog.btrim(v_key) = ''
     OR pg_catalog.length(v_key) < 32
  THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption key is absent, ambiguous, blank, or too short'
      USING ERRCODE = '55000';
  END IF;

  v_jwt_secret := pg_catalog.current_setting('app.settings.jwt_secret', true);
  IF v_jwt_secret IS NOT NULL AND v_key = v_jwt_secret THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption key must be distinct from the legacy JWT secret'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_role
  FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_claim_secret_owner';

  IF NOT FOUND THEN
    CREATE ROLE swiftpress_claim_secret_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOREPLICATION NOBYPASSRLS;
  ELSIF v_role.rolcanlogin
     OR v_role.rolinherit
     OR v_role.rolsuper
     OR v_role.rolcreatedb
     OR v_role.rolcreaterole
     OR v_role.rolreplication
     OR v_role.rolbypassrls
  THEN
    RAISE EXCEPTION 'Existing swiftpress_claim_secret_owner role has conflicting attributes'
      USING ERRCODE = '55000';
  END IF;

END;
$migration$;

DO $membership_check$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    WHERE membership.member = 'swiftpress_claim_secret_owner'::regrole
       OR (
         membership.roleid = 'swiftpress_claim_secret_owner'::regrole
         AND (
           membership.member IN (
             'anon'::regrole,
             'authenticated'::regrole,
             'service_role'::regrole,
             'swiftpress_function_owner'::regrole,
             'swiftpress_registered_order_owner'::regrole
           )
           OR membership.inherit_option
           OR membership.set_option
         )
       )
  ) THEN
    RAISE EXCEPTION 'swiftpress_claim_secret_owner retains an inheritable, SET-capable, app-role, or owner membership'
      USING ERRCODE = '55000';
  END IF;
END;
$membership_check$;

REVOKE SELECT ON TABLE vault.secrets, vault.decrypted_secrets
  FROM PUBLIC, anon, authenticated,
       swiftpress_function_owner, swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION
  vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)
  FROM PUBLIC, anon, authenticated,
       swiftpress_function_owner, swiftpress_registered_order_owner;

REVOKE ALL PRIVILEGES ON TABLE vault.secrets, vault.decrypted_secrets
  FROM swiftpress_claim_secret_owner;
REVOKE ALL ON FUNCTION
  vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)
  FROM swiftpress_claim_secret_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_claim_secret_owner;
REVOKE ALL PRIVILEGES ON SCHEMA vault FROM swiftpress_claim_secret_owner;
GRANT USAGE ON SCHEMA vault TO swiftpress_claim_secret_owner;
GRANT SELECT ON TABLE vault.decrypted_secrets TO swiftpress_claim_secret_owner;
GRANT EXECUTE ON FUNCTION
  vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)
  TO swiftpress_claim_secret_owner;

CREATE FUNCTION public.swiftpress_claim_token_encryption_key()
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_secret_count bigint;
  v_key text;
BEGIN
  SELECT pg_catalog.count(*), pg_catalog.min(decrypted_secret)
  INTO v_secret_count, v_key
  FROM vault.decrypted_secrets
  WHERE name = 'swiftpress_claim_token_encryption_key';

  IF v_secret_count <> 1
     OR v_key IS NULL
     OR pg_catalog.btrim(v_key) = ''
     OR pg_catalog.length(v_key) < 32
  THEN
    RAISE EXCEPTION 'SwiftPress claim-token encryption key is unavailable'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_key;
END;
$function$;

GRANT CREATE ON SCHEMA public TO swiftpress_claim_secret_owner;
GRANT swiftpress_claim_secret_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;
ALTER FUNCTION public.swiftpress_claim_token_encryption_key()
  OWNER TO swiftpress_claim_secret_owner;

SET ROLE swiftpress_claim_secret_owner;
REVOKE ALL ON FUNCTION public.swiftpress_claim_token_encryption_key()
  FROM PUBLIC, anon, authenticated, service_role,
       swiftpress_function_owner, swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_claim_token_encryption_key()
  TO swiftpress_registered_order_owner;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_claim_secret_owner;
REVOKE swiftpress_claim_secret_owner FROM postgres GRANTED BY postgres;

DO $ownership_cleanup$
BEGIN
  IF pg_catalog.has_schema_privilege(
       'swiftpress_claim_secret_owner', 'public', 'CREATE'
     )
     OR EXISTS (
       SELECT 1
       FROM pg_catalog.pg_auth_members AS membership
       WHERE membership.roleid = 'swiftpress_claim_secret_owner'::regrole
         AND (
           membership.member IN (
             'anon'::regrole,
             'authenticated'::regrole,
             'service_role'::regrole,
             'swiftpress_function_owner'::regrole,
             'swiftpress_registered_order_owner'::regrole
           )
           OR membership.inherit_option
           OR membership.set_option
         )
     )
  THEN
    RAISE EXCEPTION 'SwiftPress claim-secret owner temporary migration authority was not revoked'
      USING ERRCODE = '55000';
  END IF;
END;
$ownership_cleanup$;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;
SET ROLE swiftpress_registered_order_owner;

DO $rewrite$
DECLARE
  v_signature text;
  v_oid oid;
  v_definition text;
  v_rewritten text;
  v_owner oid;
  v_security_definer boolean;
  v_volatility "char";
  v_config text[];
  v_acl aclitem[];
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'public.mark_book_binding_order_ready(uuid)',
    'public.mark_bw_print_order_ready(uuid)',
    'public.mark_colored_print_order_ready(uuid)',
    'public.mark_photo_print_order_ready(uuid)',
    'public.mark_tarpaulin_order_ready(uuid)',
    'public.get_registered_customer_claim_token(uuid)',
    'public.get_guest_claim_credential_engine(uuid,uuid,uuid)'
  ]
  LOOP
    v_oid := pg_catalog.to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Required SwiftPress claim function is missing: %', v_signature
        USING ERRCODE = '55000';
    END IF;

    SELECT p.proowner, p.prosecdef, p.provolatile, p.proconfig, p.proacl,
           pg_catalog.pg_get_functiondef(p.oid)
    INTO v_owner, v_security_definer, v_volatility, v_config, v_acl, v_definition
    FROM pg_catalog.pg_proc AS p
    WHERE p.oid = v_oid;

    IF (pg_catalog.length(v_definition)
          - pg_catalog.length(pg_catalog.replace(v_definition, 'app.settings.jwt_secret', '')))
         / pg_catalog.length('app.settings.jwt_secret') <> 1
       OR v_definition !~ $pattern$pg_catalog\.current_setting\('app\.settings\.jwt_secret',[[:space:]]*true\)$pattern$
    THEN
      RAISE EXCEPTION 'SwiftPress claim function dependency no longer matches the approved rewrite map: %', v_signature
        USING ERRCODE = '55000';
    END IF;

    v_rewritten := pg_catalog.regexp_replace(
      v_definition,
      $pattern$pg_catalog\.current_setting\('app\.settings\.jwt_secret',[[:space:]]*true\)$pattern$,
      'public.swiftpress_claim_token_encryption_key()',
      'g'
    );
    EXECUTE v_rewritten;

    IF EXISTS (
      SELECT 1
      FROM pg_catalog.pg_proc AS p
      WHERE p.oid = v_oid
        AND (
          p.proowner IS DISTINCT FROM v_owner
          OR p.prosecdef IS DISTINCT FROM v_security_definer
          OR p.provolatile IS DISTINCT FROM v_volatility
          OR p.proconfig IS DISTINCT FROM v_config
          OR p.proacl IS DISTINCT FROM v_acl
        )
    ) THEN
      RAISE EXCEPTION 'SwiftPress claim function metadata changed during compatibility rewrite: %', v_signature
        USING ERRCODE = '55000';
    END IF;

    v_definition := pg_catalog.pg_get_functiondef(v_oid);
    IF v_definition LIKE '%app.settings.jwt_secret%'
       OR v_definition NOT LIKE '%public.swiftpress_claim_token_encryption_key()%'
    THEN
      RAISE EXCEPTION 'SwiftPress claim function compatibility rewrite failed: %', v_signature
        USING ERRCODE = '55000';
    END IF;
  END LOOP;
END;
$rewrite$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

DO $rewrite_cleanup$
BEGIN
  IF pg_catalog.has_schema_privilege(
       'swiftpress_registered_order_owner', 'public', 'CREATE'
     )
     OR EXISTS (
       SELECT 1
       FROM pg_catalog.pg_auth_members AS membership
       WHERE membership.roleid = 'swiftpress_registered_order_owner'::regrole
         AND membership.member = 'postgres'::regrole
         AND (membership.inherit_option OR membership.set_option)
     )
  THEN
    RAISE EXCEPTION 'SwiftPress claim-function rewrite authority was not revoked'
      USING ERRCODE = '55000';
  END IF;
END;
$rewrite_cleanup$;

COMMIT;
