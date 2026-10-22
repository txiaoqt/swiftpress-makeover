-- OPERATOR SCRIPT, NOT AN AUTOMATIC MIGRATION. DO NOT EXECUTE before separate
-- Architecture approval and disposable-environment verification. It installs
-- exactly one INACTIVE job; does not activate any lifecycle/deletion flag.
-- Requires provider-supported pg_cron, pg_net, Vault and operator permissions.
-- https://supabase.com/docs/guides/cron/quickstart
-- https://supabase.com/docs/guides/database/extensions/pg_net
-- No CREATE EXTENSION, role provisioning or plaintext credentials here.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='5s';
DO $install$
DECLARE v_job bigint;
BEGIN
 IF current_user<>'postgres'
  OR NOT EXISTS(SELECT 1 FROM pg_extension WHERE extname='pg_cron')
  OR NOT EXISTS(SELECT 1 FROM pg_extension WHERE extname='pg_net')
  OR to_regclass('vault.decrypted_secrets') IS NULL
  OR to_regprocedure('public.abandoned_draft_schedule_ready()') IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A scheduler prerequisites unverified or unavailable'; END IF;
 IF EXISTS(SELECT 1 FROM cron.job WHERE jobname='swiftpress-cp03a-coordinator') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Existing coordinator job requires explicit operator review'; END IF;
 IF (SELECT count(*) FROM vault.decrypted_secrets
  WHERE name IN ('cp03a_coordinator_endpoint','cp03a_coordinator_secret'))<>2 THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A scheduler Vault provisioning required'; END IF;
 v_job:=cron.schedule('swiftpress-cp03a-coordinator','*/15 * * * *',$job$
 DO $tick$
 DECLARE v_url text; v_secret text;
 BEGIN
  IF NOT public.abandoned_draft_schedule_ready() THEN RETURN; END IF;
  SELECT decrypted_secret INTO STRICT v_url FROM vault.decrypted_secrets WHERE name='cp03a_coordinator_endpoint';
  SELECT decrypted_secret INTO STRICT v_secret FROM vault.decrypted_secrets WHERE name='cp03a_coordinator_secret';
  IF length(v_secret)<32 OR v_url !~ '^https://[^/?#]+/api/internal/abandoned-drafts$' THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A scheduler configuration unavailable'; END IF;
  PERFORM net.http_post(url:=v_url,body:='{}'::jsonb,
   headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||v_secret),
   timeout_milliseconds:=45000);
 END $tick$;
 $job$);
 -- Other sessions cannot observe the uncommitted job. It is inactive before
 -- COMMIT, with all database/application enablement gates still independent.
 PERFORM cron.alter_job(job_id:=v_job,active:=false);
 IF NOT EXISTS(SELECT 1 FROM cron.job WHERE jobid=v_job AND NOT active AND schedule='*/15 * * * *') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A disabled schedule postcondition failed'; END IF;
END $install$;
COMMIT;
