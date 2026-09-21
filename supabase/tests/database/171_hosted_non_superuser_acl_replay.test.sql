BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(35);

-- Hosted-equivalent PostgreSQL 16 reproduction.  The test runner is deliberately
-- not a superuser, but has the role/schema administration capabilities needed by
-- the migration runner.  Everything remains inside this rolled-back test.
CREATE ROLE swiftpress_test171_runner
  NOSUPERUSER CREATEDB CREATEROLE INHERIT LOGIN;
GRANT CREATE ON SCHEMA public TO swiftpress_test171_runner
WITH GRANT OPTION;
GRANT USAGE ON SCHEMA extensions TO swiftpress_test171_runner;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA extensions
TO swiftpress_test171_runner;
GRANT swiftpress_test171_runner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_test171_runner;

CREATE ROLE swiftpress_test171_owner
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOLOGIN NOBYPASSRLS;
CREATE ROLE swiftpress_test171_bridge
  NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOLOGIN NOBYPASSRLS;
GRANT CREATE ON SCHEMA public TO swiftpress_test171_owner;
GRANT swiftpress_test171_owner TO swiftpress_test171_runner
WITH INHERIT FALSE, SET TRUE;

SELECT extensions.ok(
  NOT (SELECT rolsuper FROM pg_catalog.pg_roles WHERE rolname = current_user),
  'hosted-equivalent migration runner is not a superuser'
);
SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'swiftpress_test171_runner', 'swiftpress_test171_owner', 'USAGE'
  ),
  'INHERIT FALSE does not confer protected-owner authority'
);

CREATE FUNCTION public.swiftpress_test171_legacy_function()
RETURNS integer
LANGUAGE sql
AS 'SELECT 1';
REVOKE ALL ON FUNCTION public.swiftpress_test171_legacy_function()
FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.swiftpress_test171_legacy_function()
TO anon;
ALTER FUNCTION public.swiftpress_test171_legacy_function()
OWNER TO swiftpress_test171_owner;

CREATE TEMP TABLE test171_results(
  phase text PRIMARY KEY,
  succeeded boolean NOT NULL,
  sqlstate text,
  message text
);

DO $capture$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION '
          'public.swiftpress_test171_legacy_function() '
          'FROM PUBLIC, anon, authenticated';
  INSERT INTO test171_results VALUES ('unbridged', true, NULL, NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO test171_results VALUES ('unbridged', false, SQLSTATE, SQLERRM);
END;
$capture$;

SELECT extensions.ok(
  NOT (SELECT succeeded FROM test171_results WHERE phase = 'unbridged'),
  'non-superuser post-owner REVOKE fails without the replay bridge'
);
SELECT extensions.is(
  (SELECT sqlstate FROM test171_results WHERE phase = 'unbridged'),
  '42501',
  'unbridged post-owner REVOKE raises SQLSTATE 42501'
);

GRANT swiftpress_test171_owner TO swiftpress_test171_bridge
WITH INHERIT TRUE, SET FALSE;
GRANT swiftpress_test171_bridge TO swiftpress_test171_runner
WITH INHERIT TRUE, SET FALSE;

SELECT extensions.ok(
  pg_catalog.pg_has_role(
    'swiftpress_test171_runner', 'swiftpress_test171_owner', 'USAGE'
  ),
  'indirect bridge confers inherited protected-owner authority'
);
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(NOT membership.set_option)
   FROM pg_catalog.pg_auth_members AS membership
   WHERE (membership.roleid = 'swiftpress_test171_owner'::pg_catalog.regrole
          AND membership.member =
            'swiftpress_test171_bridge'::pg_catalog.regrole)
      OR (membership.roleid = 'swiftpress_test171_bridge'::pg_catalog.regrole
          AND membership.member =
            'swiftpress_test171_runner'::pg_catalog.regrole)),
  'both indirect bridge edges explicitly deny SET ROLE authority'
);

CREATE OR REPLACE FUNCTION public.swiftpress_test171_legacy_function()
RETURNS integer
LANGUAGE sql
AS 'SELECT 2';

SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.swiftpress_test171_legacy_function()'::pg_catalog.regprocedure),
  'swiftpress_test171_owner',
  'CREATE OR REPLACE preserves the simulated legacy protected owner'
);

REVOKE ALL ON FUNCTION public.swiftpress_test171_legacy_function()
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.swiftpress_test171_legacy_function()
TO service_role;
SELECT extensions.pass(
  'bridge permits post-owner REVOKE and GRANT as the non-superuser runner'
);
SELECT extensions.ok(
  NOT pg_catalog.has_function_privilege(
    'anon', 'public.swiftpress_test171_legacy_function()', 'EXECUTE'
  ),
  'bridged reconciliation removes anon EXECUTE'
);
SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.swiftpress_test171_legacy_function()',
    'EXECUTE'
  ),
  'bridged reconciliation retains trusted service-role EXECUTE'
);

REVOKE swiftpress_test171_owner FROM swiftpress_test171_runner;
REVOKE ALL ON FUNCTION public.swiftpress_test171_legacy_function()
FROM PUBLIC, anon, authenticated;
SELECT extensions.pass(
  'indirect authority survives frozen-style direct membership revocation'
);

REVOKE CREATE ON SCHEMA public FROM swiftpress_test171_owner;
REVOKE swiftpress_test171_bridge FROM swiftpress_test171_runner;
REVOKE swiftpress_test171_owner FROM swiftpress_test171_bridge;
DROP ROLE swiftpress_test171_bridge;

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'swiftpress_test171_runner', 'swiftpress_test171_owner', 'USAGE'
  ),
  'cleanup removes inherited protected-owner authority'
);
SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'swiftpress_test171_runner', 'swiftpress_test171_owner', 'SET'
  ),
  'cleanup leaves no protected-owner SET authority'
);

DO $capture$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION '
          'public.swiftpress_test171_legacy_function() FROM service_role';
  INSERT INTO test171_results VALUES ('cleaned', true, NULL, NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO test171_results VALUES ('cleaned', false, SQLSTATE, SQLERRM);
END;
$capture$;

SELECT extensions.ok(
  NOT (SELECT succeeded FROM test171_results WHERE phase = 'cleaned'),
  'runner loses protected-owner ACL authority after cleanup'
);
SELECT extensions.is(
  (SELECT sqlstate FROM test171_results WHERE phase = 'cleaned'),
  '42501',
  'post-cleanup ACL attempt raises SQLSTATE 42501'
);
SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.swiftpress_test171_legacy_function()'::pg_catalog.regprocedure),
  'swiftpress_test171_owner',
  'cleanup preserves protected function ownership'
);
SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_test171_bridge'
  ),
  'cleanup drops the no-login reproduction bridge role'
);

RESET ROLE;

WITH expected(signature, owner_name) AS (
  VALUES
    ('public.create_guest_session(uuid)', 'swiftpress_function_owner'),
    ('public.validate_guest_access_token(uuid,text)', 'swiftpress_function_owner'),
    ('public.anchor_guest_session(uuid)', 'swiftpress_function_owner'),
    ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)', 'swiftpress_function_owner'),
    ('public.terminate_expired_guest_sessions()', 'swiftpress_function_owner'),
    ('public.create_guest_submission(uuid,text,text)', 'swiftpress_function_owner'),
    ('public.get_guest_submission(uuid,text,uuid)', 'swiftpress_function_owner'),
    ('public.get_guest_bw_print_analysis_results(uuid,text,uuid)', 'swiftpress_file_analysis_owner'),
    ('public.get_guest_colored_print_analysis_results(uuid,text,uuid)', 'swiftpress_file_analysis_owner'),
    ('public.can_view_canonical_artifact(uuid)', 'swiftpress_secure_file_authorization_owner'),
    ('public.can_access_photo_original(uuid,uuid)', 'swiftpress_secure_file_authorization_owner')
)
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     procedure_oid IS NOT NULL
     AND pg_catalog.pg_get_userbyid(function_record.proowner) = owner_name
   )
   FROM (
     SELECT signature, owner_name,
       pg_catalog.to_regprocedure(signature) AS procedure_oid
     FROM expected
   ) AS resolved
   LEFT JOIN pg_catalog.pg_proc AS function_record
     ON function_record.oid = resolved.procedure_oid),
  'all replay-affected functions retain their intended protected owners'
);

WITH affected(signature) AS (
  VALUES
    ('public.create_guest_session(uuid)'),
    ('public.validate_guest_access_token(uuid,text)'),
    ('public.anchor_guest_session(uuid)'),
    ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)'),
    ('public.terminate_expired_guest_sessions()'),
    ('public.create_guest_submission(uuid,text,text)'),
    ('public.get_guest_submission(uuid,text,uuid)'),
    ('public.get_guest_bw_print_analysis_results(uuid,text,uuid)'),
    ('public.get_guest_colored_print_analysis_results(uuid,text,uuid)'),
    ('public.can_view_canonical_artifact(uuid)'),
    ('public.can_access_photo_original(uuid,uuid)')
)
SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM affected
    JOIN pg_catalog.pg_proc AS function_record
      ON function_record.oid = pg_catalog.to_regprocedure(signature)
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC has no EXECUTE on any replay-affected function'
);

WITH affected(signature) AS (
  VALUES
    ('public.create_guest_session(uuid)'),
    ('public.validate_guest_access_token(uuid,text)'),
    ('public.anchor_guest_session(uuid)'),
    ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)'),
    ('public.terminate_expired_guest_sessions()'),
    ('public.create_guest_submission(uuid,text,text)'),
    ('public.get_guest_submission(uuid,text,uuid)'),
    ('public.get_guest_bw_print_analysis_results(uuid,text,uuid)'),
    ('public.get_guest_colored_print_analysis_results(uuid,text,uuid)'),
    ('public.can_view_canonical_artifact(uuid)'),
    ('public.can_access_photo_original(uuid,uuid)')
)
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     NOT pg_catalog.has_function_privilege('anon', signature, 'EXECUTE')
   ) FROM affected),
  'anon has no EXECUTE on any replay-affected function'
);

WITH affected(signature, expected_execute) AS (
  VALUES
    ('public.create_guest_session(uuid)', false),
    ('public.validate_guest_access_token(uuid,text)', false),
    ('public.anchor_guest_session(uuid)', false),
    ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)', false),
    ('public.terminate_expired_guest_sessions()', false),
    ('public.create_guest_submission(uuid,text,text)', false),
    ('public.get_guest_submission(uuid,text,uuid)', false),
    ('public.get_guest_bw_print_analysis_results(uuid,text,uuid)', false),
    ('public.get_guest_colored_print_analysis_results(uuid,text,uuid)', false),
    ('public.can_view_canonical_artifact(uuid)', true),
    ('public.can_access_photo_original(uuid,uuid)', true)
)
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.has_function_privilege(
       'authenticated', signature, 'EXECUTE'
     ) = expected_execute
   ) FROM affected),
  'authenticated retains only the two intended authorization checks'
);

WITH affected(signature, expected_execute) AS (
  VALUES
    ('public.create_guest_session(uuid)', true),
    ('public.validate_guest_access_token(uuid,text)', true),
    ('public.anchor_guest_session(uuid)', true),
    ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)', true),
    ('public.terminate_expired_guest_sessions()', true),
    ('public.create_guest_submission(uuid,text,text)', true),
    ('public.get_guest_submission(uuid,text,uuid)', true),
    ('public.get_guest_bw_print_analysis_results(uuid,text,uuid)', true),
    ('public.get_guest_colored_print_analysis_results(uuid,text,uuid)', true),
    ('public.can_view_canonical_artifact(uuid)', false),
    ('public.can_access_photo_original(uuid,uuid)', false)
)
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.has_function_privilege(
       'service_role', signature, 'EXECUTE'
     ) = expected_execute
   ) FROM affected),
  'service_role retains only intended trusted execution'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_auth_members AS membership
   JOIN pg_catalog.pg_roles AS granted_role
     ON granted_role.oid = membership.roleid
   JOIN pg_catalog.pg_roles AS member_role
     ON member_role.oid = membership.member
   WHERE member_role.rolname = 'postgres'
     AND (membership.inherit_option OR membership.set_option)
     AND granted_role.rolname IN (
       'swiftpress_function_owner',
       'swiftpress_file_validation_owner',
       'swiftpress_file_analysis_owner',
       'swiftpress_customer_configuration_owner',
       'swiftpress_registered_order_owner',
       'swiftpress_bw_cost_owner',
       'swiftpress_colored_cost_owner',
       'swiftpress_secure_file_authorization_owner'
     )),
  0::bigint,
  'postgres retains no usable protected-owner membership'
);
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     NOT pg_catalog.has_schema_privilege(role_name, 'public', 'CREATE')
   )
   FROM unnest(ARRAY[
     'swiftpress_function_owner',
     'swiftpress_file_validation_owner',
     'swiftpress_file_analysis_owner',
     'swiftpress_customer_configuration_owner',
     'swiftpress_registered_order_owner',
     'swiftpress_bw_cost_owner',
     'swiftpress_colored_cost_owner',
     'swiftpress_secure_file_authorization_owner'
   ]) AS role_name),
  'protected owners retain no CREATE privilege on public'
);
SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname IN (
      'swiftpress_guest_function_acl_replay_bridge',
      'swiftpress_production_file_acl_replay_bridge'
    )
  ),
  'permanent replay bridge roles are removed after their bounded windows'
);
SELECT extensions.ok(
  (SELECT NOT rolcanlogin
          AND NOT rolsuper
          AND NOT rolcreatedb
          AND NOT rolcreaterole
          AND NOT rolinherit
          AND NOT rolreplication
          AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_secure_file_authorization_owner'),
  'secure-file authorization owner retains exact protected role attributes'
);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'replay correction creates no application table 41'
);
SELECT extensions.is(
  (SELECT pg_catalog.array_agg(code ORDER BY code) FROM public.services),
  ARRAY[
    'book_binding', 'bw_print', 'colored_print', 'photo_print',
    'tarpaulin_printing'
  ]::text[],
  'exactly the five approved services remain'
);
SELECT extensions.is(
  (SELECT pg_catalog.array_agg(code ORDER BY code)
   FROM public.services WHERE allows_walk_in_orders),
  ARRAY['book_binding', 'bw_print', 'colored_print', 'photo_print']::text[],
  'Guest eligibility remains exactly the four approved services'
);
SELECT extensions.ok(
  NOT (SELECT allows_walk_in_orders FROM public.services
       WHERE code = 'tarpaulin_printing'),
  'Guest Tarpaulin remains forbidden'
);

SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid =
     'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::pg_catalog.regprocedure),
  'swiftpress_registered_order_owner',
  'Registered PayMongo wrapper ownership remains unchanged'
);
SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon',
    'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'authenticated',
    'public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)',
    'EXECUTE'
  ),
  'Registered PayMongo wrapper security remains service-role only'
);
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_registered_order_owner'
   )
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.calculate_registered_customer_colored_print_cost(uuid)'::pg_catalog.regprocedure,
     'public.get_registered_customer_colored_print_cost_preview(uuid)'::pg_catalog.regprocedure
   )),
  'Registered Colored wrappers retain registered-order ownership'
);
SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'authenticated',
    'public.calculate_registered_customer_colored_print_cost(uuid)',
    'EXECUTE'
  )
  AND pg_catalog.has_function_privilege(
    'authenticated',
    'public.get_registered_customer_colored_print_cost_preview(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon',
    'public.calculate_registered_customer_colored_print_cost(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon',
    'public.get_registered_customer_colored_print_cost_preview(uuid)',
    'EXECUTE'
  ),
  'Registered Colored wrapper browser contract remains authenticated-only'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM supabase_migrations.schema_migrations
   WHERE version IN (
     '20260915020500',
     '20260916130500',
     '20260916131500',
     '20260921110000',
     '20260921120500'
   )),
  5::bigint,
  'fresh replay records all five bounded correction migrations'
);

SELECT * FROM extensions.finish();
ROLLBACK;
