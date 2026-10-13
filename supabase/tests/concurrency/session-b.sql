\set ON_ERROR_STOP on
\set VERBOSITY verbose
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', :'actor', true);
SELECT 'QA_SESSION_B_PID=' || pg_backend_pid();
SELECT :call;
COMMIT;
-- The coordinator expects either a committed result or a verified SQLSTATE.
