-- Disposable local SQL only: no provider calls or physical deletion.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable local test context required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SET LOCAL statement_timeout='15s';
SELECT plan(30);
SELECT ok(NOT (SELECT maintenance_enabled OR deletion_enabled FROM swiftpress_file_retention.control WHERE singleton),'retention baseline disabled');
SELECT ok(NOT (SELECT lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled FROM swiftpress_abandoned_drafts.coordinator WHERE singleton),'abandoned baseline disabled');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.branches(id,name,address,is_active)
 VALUES('00000000-0000-4000-8000-000000274001','Synthetic handoff 274','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000274010','authenticated','authenticated','handoff274@example.invalid','','{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
 VALUES('00000000-0000-4000-8000-000000274010','Synthetic handoff owner','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,created_at)
 SELECT ('00000000-0000-4000-8000-00000027410'||n)::uuid,'00000000-0000-4000-8000-000000274001',
 '00000000-0000-4000-8000-000000274010','bw_print','registered','draft',clock_timestamp(),clock_timestamp()-interval '24 hours'+interval '4 seconds'
 FROM generate_series(1,8)n;
CREATE TEMP TABLE orphan274_time AS SELECT max(created_at+interval '24 hours') deadline
 FROM public.order_submissions WHERE id::text LIKE '00000000-0000-4000-8000-00000027410%';
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
CREATE TEMP TABLE orphan274_vectors AS SELECT n,
 ('00000000-0000-4000-8000-00000027410'||n)::uuid sid,
 ('00000000-0000-4000-8000-00000027420'||n)::uuid attempt,
 ('00000000-0000-4000-8000-00000027430'||n)::uuid object_id,
 CASE WHEN n=2 THEN 'validation-previews/registered/00000000-0000-4000-8000-000000274102/00000000-0000-4000-8000-000000274402/00000000-0000-4000-8000-000000274202.pdf'
 ELSE 'registered/00000000-0000-4000-8000-000000274010/00000000-0000-4000-8000-00000027410'||n||'/1/00000000-0000-4000-8000-00000027420'||n END path
 FROM generate_series(1,8)n;
INSERT INTO storage.objects(id,bucket_id,name,version,metadata)
 SELECT object_id,'order-files',path,CASE WHEN n=4 THEN 'replacement' ELSE 'synthetic274-v1' END,'{"size":7}'
 FROM orphan274_vectors WHERE n<>3;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT SELECT ON orphan274_vectors,orphan274_time TO swiftpress_function_owner;
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
-- Synthetic gates are transaction-local fixture state and roll back. No cron or
-- executor with a provider transport runs in this isolated database.
UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,eligibility_enabled=true,deletion_enabled=true,
 identity_mapping_ready=true,writer_boundary_enabled=true,writer_model_accepted=true,
 writer_model_image_digest='sha256:'||repeat('b',64),writer_model_reference='SYNTHETIC-HANDOFF-274';
INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,
 slot_generation,writer_generation,writer_phase,state,admission_closed_at,capability_resolved_at,storage_accepted_at,writer_closed_at,
 storage_object_id,storage_version,storage_model_digest,finality_verified_at,finality_reference)
 SELECT attempt,sid,CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000274402'::uuid END,1,'order-files',path,
 CASE WHEN n=2 THEN 'validator' ELSE 'registered_direct' END,true,sha256('synthetic274'),gen_random_uuid(),gen_random_uuid(),
 'storage_accepted',CASE WHEN n=6 THEN 'uncertain' ELSE 'resolved' END,
 clock_timestamp()-interval '3 minutes',clock_timestamp()-interval '3 minutes',clock_timestamp()-interval '2 minutes',clock_timestamp()-interval '1 minute',
 object_id,'synthetic274-v1','sha256:'||repeat('b',64),clock_timestamp(),
 'exclusive-writer:sha256:'||repeat('b',64)||':SYNTHETIC-HANDOFF-274' FROM orphan274_vectors;
UPDATE swiftpress_abandoned_drafts.sessions SET abandoned_at=clock_timestamp()-interval '1 minute',
 disconnect_after=clock_timestamp()-interval '1 minute',automatic_armed=false,cause='leave'
 WHERE submission_id IN(SELECT sid FROM orphan274_vectors);
INSERT INTO swiftpress_abandoned_drafts.participants(submission_id,participant_id,expires_at)
 SELECT sid,gen_random_uuid(),clock_timestamp()+interval '1 hour' FROM orphan274_vectors WHERE n=7;
RESET ROLE;
UPDATE public.order_submissions SET status='expired' WHERE id IN(SELECT sid FROM orphan274_vectors);
SET LOCAL ROLE swiftpress_function_owner;
INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,resource_kind,attempts)
 SELECT attempt,sid,clock_timestamp()-interval '1 minute',
 jsonb_build_object('resource_kind',CASE WHEN n=2 THEN 'orphan_preview' ELSE 'orphan_original' END,'objects',
 jsonb_build_array(jsonb_build_object('bucket','order-files','path',path,'object_id',CASE WHEN n<>8 THEN object_id END,
 'storage_version','synthetic274-v1','evidence_id',attempt))),repeat('a',64),
 CASE WHEN n=2 THEN 'orphan_preview' ELSE 'orphan_original' END,CASE WHEN n=5 THEN 1 ELSE 0 END FROM orphan274_vectors;
CREATE TEMP TABLE orphan274_before AS SELECT file_id,manifest,manifest_digest FROM swiftpress_abandoned_drafts.cleanup_queue
 WHERE file_id IN(SELECT attempt FROM orphan274_vectors);
GRANT SELECT ON orphan274_before TO postgres;
CREATE FUNCTION pg_temp.orphan274_handoff(n integer) RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(('00000000-0000-4000-8000-00000027420'||$1)::uuid)
$f$;
CREATE FUNCTION pg_temp.orphan274_view(n integer) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT jsonb_build_object('state',r.state,'manifest',r.manifest,'digest',r.manifest_digest,'successors',
 (SELECT count(*) FROM swiftpress_abandoned_drafts.cleanup_queue s WHERE s.eventual_policy AND s.manifest->>'handoff_source_queue'=r.file_id::text))
 FROM swiftpress_abandoned_drafts.cleanup_queue r WHERE r.file_id=('00000000-0000-4000-8000-00000027420'||$1)::uuid
$f$;
REVOKE ALL ON FUNCTION pg_temp.orphan274_handoff(integer),pg_temp.orphan274_view(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.orphan274_handoff(integer),pg_temp.orphan274_view(integer) TO postgres;
RESET ROLE;
SELECT pg_sleep(greatest(0,extract(epoch FROM (SELECT deadline FROM orphan274_time)-clock_timestamp()))+0.1);
SELECT ok(pg_temp.orphan274_handoff(1),'closed exact original receives successor');
SELECT ok(pg_temp.orphan274_handoff(2),'closed exact preview receives successor');
SELECT is(pg_temp.orphan274_view(1)->>'state','review','original legacy queue excluded from competing claims');
SELECT is(pg_temp.orphan274_view(2)->>'state','review','preview legacy queue excluded from competing claims');
SELECT is(pg_temp.orphan274_view(1)->'manifest',(SELECT manifest FROM orphan274_before WHERE file_id='00000000-0000-4000-8000-000000274201'),'original immutable manifest preserved');
SELECT is(pg_temp.orphan274_view(2)->'manifest',(SELECT manifest FROM orphan274_before WHERE file_id='00000000-0000-4000-8000-000000274202'),'preview immutable manifest preserved');
SELECT ok(NOT pg_temp.orphan274_handoff(1),'repeat handoff does not create competing authority');
SELECT is(pg_temp.orphan274_view(1)->>'successors','1','exactly one successor per original');
SELECT is(pg_temp.orphan274_view(2)->>'successors','1','exactly one successor per preview');
SELECT ok(NOT pg_temp.orphan274_handoff(3),'missing catalog row authorizes neither deletion nor absence');
SELECT ok(NOT pg_temp.orphan274_handoff(4),'replacement version remains protected');
SELECT ok(NOT pg_temp.orphan274_handoff(5),'previous legacy attempt requires review');
SELECT ok(NOT pg_temp.orphan274_handoff(6),'uncertain writer remains protected');
SELECT ok(NOT pg_temp.orphan274_handoff(7),'active participant remains protected');
SELECT ok(NOT pg_temp.orphan274_handoff(8),'missing original catalog identity cannot be fabricated');
SET LOCAL ROLE swiftpress_function_owner;
CREATE TEMP TABLE orphan274_claim AS SELECT public.claim_abandoned_operational_retry() c;
GRANT SELECT ON orphan274_claim TO postgres;
CREATE FUNCTION pg_temp.orphan274_dispatch() RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT public.dispatch_abandoned_operational_retry((c->>'execution_id')::uuid,(c->>'claim_id')::uuid,true) FROM pg_temp.orphan274_claim
$f$;
CREATE FUNCTION pg_temp.orphan274_finish() RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT public.finish_abandoned_operational_retry((c->>'execution_id')::uuid,(c->>'claim_id')::uuid,'uncertain',
 '{"protocol":3,"physical_erasure":false,"absent":false,"response":null,"absence_response":null}') FROM pg_temp.orphan274_claim
$f$;
REVOKE ALL ON FUNCTION pg_temp.orphan274_dispatch(),pg_temp.orphan274_finish() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.orphan274_dispatch(),pg_temp.orphan274_finish() TO postgres;
RESET ROLE;
SELECT is((SELECT c->>'protocol' FROM orphan274_claim),'3','successor uses existing bounded claim protocol');
SELECT is((SELECT c->>'source_type' FROM orphan274_claim),'managed_handoff','claim preserves explicit handoff provenance');
SELECT is((SELECT c->>'storage_version' FROM orphan274_claim),'synthetic274-v1','claim pins original exact Storage generation');
SELECT ok((SELECT c->>'writer_attempt_id'=c->>'handoff_source_queue' FROM orphan274_claim),'writer identity remains original evidence identity');
SELECT ok(pg_temp.orphan274_dispatch(),'one fresh exact-generation dispatch authorized without provider I/O');
SELECT ok(NOT pg_temp.orphan274_dispatch(),'same dispatch cannot be consumed twice');
SELECT is(pg_temp.orphan274_finish()->>'recorded','true','ambiguous result retained as immutable evidence');
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()+interval '1 day'
 WHERE eventual_policy AND state='review' AND file_id<>(SELECT (c->>'attempt_id')::uuid FROM orphan274_claim);
UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()-interval '1 second'
 WHERE file_id=(SELECT (c->>'attempt_id')::uuid FROM orphan274_claim);
CREATE TEMP TABLE orphan274_reclaim AS SELECT public.claim_abandoned_operational_retry() c;
GRANT SELECT ON orphan274_reclaim TO postgres;
CREATE FUNCTION pg_temp.orphan274_attempt_count() RETURNS bigint LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT count(*) FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE attempt_id=(SELECT (c->>'attempt_id')::uuid FROM pg_temp.orphan274_claim)
$f$;
REVOKE ALL ON FUNCTION pg_temp.orphan274_attempt_count() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.orphan274_attempt_count() TO postgres;
RESET ROLE;
SELECT is((SELECT c FROM orphan274_reclaim),NULL::jsonb,'elapsed backoff cannot issue another destructive permit after ambiguity');
SELECT is(pg_temp.orphan274_attempt_count(),1::bigint,'no duplicate attempt was created');
SELECT is(pg_temp.orphan274_view(1)->'manifest',(SELECT manifest FROM orphan274_before WHERE file_id='00000000-0000-4000-8000-000000274201'),'legacy original evidence remains unchanged after dispatch');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(uuid)','EXECUTE'),'browser has no handoff authority');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(uuid)','EXECUTE'),'service retains RPC-only boundary');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='swiftpress_abandoned_drafts.cleanup_queue'::regclass),'existing queue retains FORCE RLS');
SELECT * FROM finish();
ROLLBACK;
