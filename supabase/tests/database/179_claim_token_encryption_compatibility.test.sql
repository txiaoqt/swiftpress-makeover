BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

SELECT is(
  (SELECT pg_catalog.count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'claim-token compatibility adds no application table'
);

SELECT is(
  (SELECT pg_catalog.count(*) FROM supabase_migrations.schema_migrations
   WHERE version = '20260925040000'),
  1::bigint,
  'claim-token compatibility migration is present exactly once'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_claim_secret_owner'
      AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
      AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
      AND NOT rolbypassrls
  ),
  'dedicated claim-secret owner has the exact restrictive role posture'
);

SELECT is(
  (SELECT pg_catalog.count(*) FROM vault.secrets
   WHERE name = 'swiftpress_claim_token_encryption_key'),
  1::bigint,
  'exactly one dedicated claim-token key identity exists in Vault'
);

SELECT ok(
  (SELECT pg_catalog.bool_and(
      decrypted_secret IS NOT NULL
      AND pg_catalog.btrim(decrypted_secret) <> ''
      AND pg_catalog.length(decrypted_secret) >= 32
    )
   FROM vault.decrypted_secrets
   WHERE name = 'swiftpress_claim_token_encryption_key'),
  'dedicated Vault key is nonblank and at least 32 characters'
);

SELECT ok(
  pg_catalog.current_setting('app.settings.jwt_secret', true) IS NULL
  OR (SELECT pg_catalog.bool_and(
        decrypted_secret <> pg_catalog.current_setting('app.settings.jwt_secret', true)
      )
      FROM vault.decrypted_secrets
      WHERE name = 'swiftpress_claim_token_encryption_key'),
  'dedicated Vault key is distinct from a locally exposed legacy JWT secret'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = 'public.swiftpress_claim_token_encryption_key()'::regprocedure
      AND function_record.provolatile = 's'
      AND function_record.prosecdef
      AND function_record.proconfig = ARRAY['search_path=pg_catalog']::text[]
      AND pg_catalog.pg_get_userbyid(function_record.proowner) = 'swiftpress_claim_secret_owner'
  ),
  'protected key helper is STABLE SECURITY DEFINER with the exact owner and search path'
);

SELECT ok(
  NOT pg_catalog.has_function_privilege('anon', 'public.swiftpress_claim_token_encryption_key()', 'EXECUTE'),
  'anon cannot execute the protected key helper'
);
SELECT ok(
  NOT pg_catalog.has_function_privilege('authenticated', 'public.swiftpress_claim_token_encryption_key()', 'EXECUTE'),
  'authenticated cannot execute the protected key helper'
);
SELECT ok(
  NOT pg_catalog.has_function_privilege('service_role', 'public.swiftpress_claim_token_encryption_key()', 'EXECUTE'),
  'service_role cannot execute the protected key helper'
);
SELECT ok(
  NOT pg_catalog.has_function_privilege('swiftpress_function_owner', 'public.swiftpress_claim_token_encryption_key()', 'EXECUTE'),
  'swiftpress_function_owner cannot execute the protected key helper'
);
SELECT ok(
  pg_catalog.has_function_privilege('swiftpress_registered_order_owner', 'public.swiftpress_claim_token_encryption_key()', 'EXECUTE'),
  'swiftpress_registered_order_owner can execute the protected key helper'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record,
         pg_catalog.aclexplode(COALESCE(function_record.proacl, acldefault('f', function_record.proowner))) AS privilege
    WHERE function_record.oid = 'public.swiftpress_claim_token_encryption_key()'::regprocedure
      AND privilege.grantee = 0
      AND privilege.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the protected key helper'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS schema_record ON schema_record.oid = relation_record.relnamespace,
         pg_catalog.aclexplode(COALESCE(relation_record.relacl, acldefault('r', relation_record.relowner))) AS privilege
    WHERE schema_record.nspname = 'vault'
      AND relation_record.relname IN ('secrets', 'decrypted_secrets')
      AND privilege.grantee = 0
      AND privilege.privilege_type = 'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege('anon', 'vault.secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('anon', 'vault.decrypted_secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('authenticated', 'vault.secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('authenticated', 'vault.decrypted_secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('swiftpress_function_owner', 'vault.secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('swiftpress_function_owner', 'vault.decrypted_secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('swiftpress_registered_order_owner', 'vault.secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('swiftpress_registered_order_owner', 'vault.decrypted_secrets', 'SELECT')
  AND NOT pg_catalog.has_function_privilege(
    'anon', 'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)', 'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'authenticated', 'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)', 'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'swiftpress_function_owner', 'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)', 'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'swiftpress_registered_order_owner', 'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)', 'EXECUTE'
  ),
  'PUBLIC, browser roles, and protected application owners have no direct Vault read access'
);

WITH service_role_vault_grants AS (
  SELECT privilege.grantor
  FROM pg_catalog.pg_class AS relation_record
  JOIN pg_catalog.pg_namespace AS schema_record
    ON schema_record.oid = relation_record.relnamespace
  CROSS JOIN LATERAL pg_catalog.aclexplode(relation_record.relacl) AS privilege
  WHERE schema_record.nspname = 'vault'
    AND relation_record.relname IN ('secrets', 'decrypted_secrets')
    AND privilege.grantee = 'service_role'::regrole
  UNION ALL
  SELECT privilege.grantor
  FROM pg_catalog.pg_proc AS function_record
  JOIN pg_catalog.pg_namespace AS schema_record
    ON schema_record.oid = function_record.pronamespace
  CROSS JOIN LATERAL pg_catalog.aclexplode(function_record.proacl) AS privilege
  WHERE function_record.oid =
    'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)'::regprocedure
    AND privilege.grantee = 'service_role'::regrole
)
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM service_role_vault_grants
    WHERE pg_catalog.pg_get_userbyid(grantor) <> 'supabase_admin'
  ),
  'any existing service_role Vault grants remain Supabase platform-owned'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS relation_record
    JOIN pg_catalog.pg_namespace AS schema_record
      ON schema_record.oid = relation_record.relnamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(relation_record.relacl) AS privilege
    WHERE schema_record.nspname = 'vault'
      AND privilege.grantee = 'service_role'::regrole
      AND privilege.grantor IN (
        'postgres'::regrole,
        'swiftpress_claim_secret_owner'::regrole
      )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    JOIN pg_catalog.pg_namespace AS schema_record
      ON schema_record.oid = function_record.pronamespace
    CROSS JOIN LATERAL pg_catalog.aclexplode(function_record.proacl) AS privilege
    WHERE schema_record.nspname = 'vault'
      AND privilege.grantee = 'service_role'::regrole
      AND privilege.grantor IN (
        'postgres'::regrole,
        'swiftpress_claim_secret_owner'::regrole
      )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_namespace AS schema_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(schema_record.nspacl) AS privilege
    WHERE schema_record.nspname = 'vault'
      AND privilege.grantee = 'service_role'::regrole
      AND privilege.grantor IN (
        'postgres'::regrole,
        'swiftpress_claim_secret_owner'::regrole
      )
  ),
  'SwiftPress migration roles add no service_role Vault privilege'
);

SELECT ok(
  pg_catalog.has_schema_privilege('swiftpress_claim_secret_owner', 'vault', 'USAGE')
  AND pg_catalog.has_table_privilege('swiftpress_claim_secret_owner', 'vault.decrypted_secrets', 'SELECT')
  AND NOT pg_catalog.has_table_privilege('swiftpress_claim_secret_owner', 'vault.secrets', 'SELECT')
  AND pg_catalog.has_function_privilege(
    'swiftpress_claim_secret_owner',
    'vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_table_privilege(
    'swiftpress_claim_secret_owner', 'vault.decrypted_secrets',
    'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'
  ),
  'dedicated owner has only the required Vault read surface'
);

SELECT ok(
  NOT pg_catalog.has_schema_privilege('swiftpress_claim_secret_owner', 'public', 'CREATE'),
  'dedicated owner has no CREATE on schema public'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members AS membership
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
  ),
  'dedicated owner retains no owner, app-role, inheritable, or SET-capable membership'
);

WITH targets(signature) AS (
  VALUES
    ('public.mark_book_binding_order_ready(uuid)'),
    ('public.mark_bw_print_order_ready(uuid)'),
    ('public.mark_colored_print_order_ready(uuid)'),
    ('public.mark_photo_print_order_ready(uuid)'),
    ('public.mark_tarpaulin_order_ready(uuid)'),
    ('public.get_registered_customer_claim_token(uuid)'),
    ('public.get_guest_claim_credential_engine(uuid,uuid,uuid)')
)
SELECT ok(
  (SELECT pg_catalog.count(*) = 7
     AND pg_catalog.bool_and(
       pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature))
         LIKE '%public.swiftpress_claim_token_encryption_key()%'
     )
   FROM targets),
  'all seven exact target functions use the protected helper'
);

WITH targets(signature) AS (
  VALUES
    ('public.mark_book_binding_order_ready(uuid)'),
    ('public.mark_bw_print_order_ready(uuid)'),
    ('public.mark_colored_print_order_ready(uuid)'),
    ('public.mark_photo_print_order_ready(uuid)'),
    ('public.mark_tarpaulin_order_ready(uuid)'),
    ('public.get_registered_customer_claim_token(uuid)'),
    ('public.get_guest_claim_credential_engine(uuid,uuid,uuid)')
)
SELECT ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature))
       NOT LIKE '%app.settings.jwt_secret%'
   ) FROM targets),
  'none of the seven target functions retains the obsolete dependency'
);

WITH targets(signature, volatility) AS (
  VALUES
    ('public.mark_book_binding_order_ready(uuid)', 'v'::"char"),
    ('public.mark_bw_print_order_ready(uuid)', 'v'::"char"),
    ('public.mark_colored_print_order_ready(uuid)', 'v'::"char"),
    ('public.mark_photo_print_order_ready(uuid)', 'v'::"char"),
    ('public.mark_tarpaulin_order_ready(uuid)', 'v'::"char"),
    ('public.get_registered_customer_claim_token(uuid)', 's'::"char"),
    ('public.get_guest_claim_credential_engine(uuid,uuid,uuid)', 's'::"char")
)
SELECT ok(
  (SELECT pg_catalog.count(*) = 7
     AND pg_catalog.bool_and(
       pg_catalog.pg_get_userbyid(function_record.proowner) = 'swiftpress_registered_order_owner'
       AND function_record.prosecdef
       AND function_record.provolatile = targets.volatility
       AND function_record.proconfig = ARRAY['search_path=pg_catalog']::text[]
     )
   FROM targets
   JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = pg_catalog.to_regprocedure(targets.signature)),
  'all seven target functions preserve owner, SECURITY DEFINER, volatility, and search path'
);

WITH releases(signature) AS (
  VALUES
    ('public.release_book_binding_order(uuid,text,public.verification_method)'),
    ('public.release_bw_print_order(uuid,text,public.verification_method)'),
    ('public.release_colored_print_order(uuid,text,public.verification_method)'),
    ('public.release_photo_print_order(uuid,text,public.verification_method)'),
    ('public.release_tarpaulin_order(uuid,text,public.verification_method)')
)
SELECT ok(
  (SELECT pg_catalog.count(*) = 5
     AND pg_catalog.bool_and(
       pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature)) LIKE '%extensions.crypt%'
       AND pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature)) LIKE '%token_hash%'
       AND pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature)) NOT LIKE '%swiftpress_claim_token_encryption_key%'
       AND pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure(signature)) NOT LIKE '%pgp_sym_decrypt%'
     )
   FROM releases),
  'release functions remain authoritative hash verifiers and do not decrypt credentials'
);

CREATE TEMP TABLE claim_token_snapshot_179 AS
SELECT * FROM public.claim_tokens;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE
  GRANTED BY postgres;
SET ROLE swiftpress_registered_order_owner;
DO $test$ BEGIN
  PERFORM public.swiftpress_claim_token_encryption_key();
END $test$;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT ok(
  NOT EXISTS (
    (SELECT * FROM public.claim_tokens EXCEPT SELECT * FROM claim_token_snapshot_179)
    UNION ALL
    (SELECT * FROM claim_token_snapshot_179 EXCEPT SELECT * FROM public.claim_tokens)
  ),
  'establishing and reading the protected boundary does not mutate claim-token rows'
);

SELECT * FROM finish();
ROLLBACK;
