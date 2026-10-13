\set ON_ERROR_STOP on
\set VERBOSITY verbose
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', :'actor', true);
SELECT 'QA_SESSION_A_PID=' || pg_backend_pid();
SELECT :call;
\echo QA_SESSION_A_READY
-- The coordinator keeps stdin open here. It sends COMMIT only after B is
-- confirmed blocked by this backend. Do not execute this file standalone.
