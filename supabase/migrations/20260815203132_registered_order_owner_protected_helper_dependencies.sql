BEGIN;

GRANT USAGE ON SCHEMA extensions TO swiftpress_registered_order_owner;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_branch_id(), public.is_super_admin()
TO swiftpress_registered_order_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

-- Repair installations that applied the first operations migration before
-- pgcrypto's canonical `extensions` schema was made explicit.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;
DO $do$
DECLARE
  v_identity regprocedure;
  v_definition text;
BEGIN
  FOREACH v_identity IN ARRAY ARRAY[
    'public.mark_book_binding_order_ready(uuid)'::regprocedure,
    'public.get_registered_customer_claim_token(uuid)'::regprocedure,
    'public.release_book_binding_order(uuid,text,public.verification_method)'::regprocedure
  ]
  LOOP
    SELECT pg_catalog.pg_get_functiondef(v_identity) INTO v_definition;
    v_definition := pg_catalog.replace(v_definition, 'public.gen_random_bytes', 'extensions.gen_random_bytes');
    v_definition := pg_catalog.replace(v_definition, 'public.gen_salt', 'extensions.gen_salt');
    v_definition := pg_catalog.replace(v_definition, 'public.crypt', 'extensions.crypt');
    v_definition := pg_catalog.replace(v_definition, 'public.digest', 'extensions.digest');
    v_definition := pg_catalog.replace(v_definition, 'public.pgp_sym_encrypt', 'extensions.pgp_sym_encrypt');
    v_definition := pg_catalog.replace(v_definition, 'public.pgp_sym_decrypt', 'extensions.pgp_sym_decrypt');
    EXECUTE v_definition;
  END LOOP;
END;
$do$;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
