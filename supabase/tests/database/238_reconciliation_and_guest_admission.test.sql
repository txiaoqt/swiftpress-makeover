-- REVIEW REQUIRED. One rollback-only SQL qualification, not HTTP/Storage proof.
-- Requires additive 190000. The reviewed runner installs it in this SAME
-- rollback transaction; do not install it permanently just to run this test.
-- Two branches -> 74 inventory rows; two Guest sessions/submissions; <=4 real
-- SQL-issued attempts and two slots. No order/file/payment/Storage fixture rows.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
  OR to_regprocedure('public.observe_abandoned_draft_reconciliation(integer)') IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit isolated reconciliation test context required'; END IF;
 IF extract(isodow FROM clock_timestamp() AT TIME ZONE 'Asia/Manila') NOT BETWEEN 1 AND 6
  OR (clock_timestamp() AT TIME ZONE 'Asia/Manila')::time<'06:00'::time
  OR (clock_timestamp() AT TIME ZONE 'Asia/Manila')::time>='18:55'::time THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest fixture qualification requires canonical operating hours'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(48);
CREATE TEMP TABLE cp238_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp238_tickets(label text PRIMARY KEY,value jsonb) ON COMMIT DROP;
CREATE TEMP TABLE cp238_results(label text PRIMARY KEY,value jsonb) ON COMMIT DROP;
CREATE TEMP TABLE cp238_storage_baseline ON COMMIT DROP AS SELECT count(*) AS count FROM storage.objects;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM cp238_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unexpected test membership baseline'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE n name; BEGIN
 SELECT nspname INTO STRICT n FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',n);
END $temp$;
GRANT SELECT ON cp238_tickets TO swiftpress_function_owner;
GRANT SELECT,INSERT ON cp238_tickets,cp238_results TO service_role;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp238_probe(p_action text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record; m jsonb; v jsonb;
BEGIN
 IF p_action='enable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true,identity_mapping_ready=true,writer_boundary_enabled=true WHERE singleton;
 ELSIF p_action='disable' THEN
  UPDATE swiftpress_abandoned_drafts.coordinator SET writer_boundary_enabled=false,identity_mapping_ready=false,lifecycle_enabled=false WHERE singleton;
 ELSIF p_action='config' THEN SELECT to_jsonb(c) INTO v FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;
 ELSIF p_action='attempt' THEN
  SELECT to_jsonb(x) INTO v FROM swiftpress_abandoned_drafts.writes x
   WHERE attempt_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSIF p_action='mutate_identity' THEN
  UPDATE swiftpress_abandoned_drafts.writes SET object_path=object_path||'/forbidden'
   WHERE attempt_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSIF p_action='seed_observation_fixture' THEN
  -- Diagnostic-only queue fixture for an UNRESOLVED real admission. This is
  -- NOT an eligible cleanup claim, Storage receipt or physical-finality proof.
  SELECT * INTO STRICT w FROM swiftpress_abandoned_drafts.writes
   WHERE attempt_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
  m:=jsonb_build_object('resource_kind','orphan_original','objects',jsonb_build_array(
   jsonb_build_object('bucket',w.bucket,'path',w.object_path,'object_id',NULL,'storage_version',NULL,'evidence_id',w.attempt_id)));
  INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,resource_kind)
   VALUES(w.attempt_id,w.submission_id,statement_timestamp()-interval '1 hour',m,encode(sha256(convert_to(m::text,'UTF8')),'hex'),'orphan_original');
 ELSIF p_action IN ('due','limit_fixture') THEN
  -- Synthetic counter boundary, never a writer-finality observation.
  UPDATE swiftpress_abandoned_drafts.reconciliation SET next_check_at=statement_timestamp()-interval '1 second',
   observations=CASE WHEN p_action='limit_fixture' THEN 95 ELSE observations END
   WHERE file_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSIF p_action='observation' THEN
  SELECT to_jsonb(o) INTO v FROM swiftpress_abandoned_drafts.reconciliation_observations o
   WHERE file_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one') ORDER BY sequence DESC LIMIT 1;
 ELSIF p_action='head' THEN
  SELECT to_jsonb(r) INTO v FROM swiftpress_abandoned_drafts.reconciliation r
   WHERE file_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSIF p_action='history_update' THEN
  UPDATE swiftpress_abandoned_drafts.reconciliation_observations SET physical_absence='unverified'
   WHERE file_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSIF p_action='history_delete' THEN
  DELETE FROM swiftpress_abandoned_drafts.reconciliation_observations
   WHERE file_id=(SELECT (value->>'attempt_id')::uuid FROM pg_temp.cp238_tickets WHERE label='one');
 ELSE RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Unknown isolated fixture action'; END IF;
 RETURN coalesce(v,'{}'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp238_probe(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp238_probe(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

-- 1-10: exact extension inventory and security, no blanket count relaxation.
SELECT is(ARRAY(SELECT c.relname::text FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r' ORDER BY c.relname),
 ARRAY['cleanup_queue','coordinator','executions','participants','reconciliation','reconciliation_cursor','reconciliation_observations','sessions','slots','writes']::text[],
 'complete private extension inventory is exact');
SELECT ok((SELECT bool_and(c.relrowsecurity AND c.relforcerowsecurity) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r'),'every private table forces RLS');
SELECT ok((SELECT bool_and(c.relowner='swiftpress_function_owner'::regrole) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r'),'every private table retains restricted ownership');
SELECT ok(has_function_privilege('service_role','public.observe_abandoned_draft_reconciliation(integer)','EXECUTE'),'service has observation RPC access');
SELECT ok(NOT has_function_privilege('authenticated','public.observe_abandoned_draft_reconciliation(integer)','EXECUTE'),'customer cannot invoke observation');
SELECT ok(NOT has_function_privilege('anon','public.observe_abandoned_draft_reconciliation(integer)','EXECUTE'),'anonymous observation rejected');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'service gains no direct private access');
SELECT ok((SELECT prosecdef AND proowner='swiftpress_function_owner'::regrole AND 'search_path=pg_catalog'=ANY(proconfig)
 FROM pg_proc WHERE oid='public.observe_abandoned_draft_reconciliation(integer)'::regprocedure),'observation function security fixed');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.observe_abandoned_draft_reconciliation(1)->>'observed','0','disabled observation creates no work');
SELECT throws_ok($$SELECT public.observe_abandoned_draft_reconciliation(11)$$,'22023','Reconciliation limit must be 1..10','observation limit enforced');
RESET ROLE;

-- Fresh UUIDs are sealed in the operator package; tokens below are disposable
-- synthetic Guest test secrets, NOT service JWTs or execution-approval tokens.
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('21059cb9-6248-40a6-8458-adcb4f8d8a3e','CP238 A','Synthetic',true),('bbca6d1a-e7f0-42cd-a3d3-79673918d9ea','CP238 B','Synthetic',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,created_at,submission_expires_at) VALUES
 ('ce9f6d51-1200-4a7f-af61-d9560b88bd9f','21059cb9-6248-40a6-8458-adcb4f8d8a3e',extensions.crypt(repeat('a',64),extensions.gen_salt('bf')),now()-interval '1 minute',now()+interval '29 minutes'),
 ('38588255-6ac6-4fb2-b83c-18bbd19b8b93','bbca6d1a-e7f0-42cd-a3d3-79673918d9ea',extensions.crypt(repeat('b',64),extensions.gen_salt('bf')),now()-interval '1 minute',now()+interval '29 minutes');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at) VALUES
 ('3c2ce180-c5be-437e-9d3d-341e7bd6dba8','21059cb9-6248-40a6-8458-adcb4f8d8a3e','ce9f6d51-1200-4a7f-af61-d9560b88bd9f','bw_print','walk_in','draft',now()+interval '29 minutes'),
 ('105f6450-2b6c-482c-81a9-d1fc3842944b','bbca6d1a-e7f0-42cd-a3d3-79673918d9ea','38588255-6ac6-4fb2-b83c-18bbd19b8b93','bw_print','walk_in','draft',now()+interval '29 minutes');
SELECT pg_temp.cp238_probe('enable');
SET LOCAL ROLE service_role;
-- 11-15: real token checking; request GUCs are not HTTP JWT authentication.
SELECT is(public.validate_guest_access_token('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64))->>'session_id','ce9f6d51-1200-4a7f-af61-d9560b88bd9f','correct Guest token accepted');
SELECT throws_ok($$SELECT public.issue_guest_draft_upload('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('c',64),'3c2ce180-c5be-437e-9d3d-341e7bd6dba8','test.pdf','application/pdf',7)$$,'28000','SwiftPress Guest credentials are invalid or expired','wrong token rejected');
SELECT throws_ok($$SELECT public.validate_guest_access_token('38588255-6ac6-4fb2-b83c-18bbd19b8b93',repeat('a',64))$$,'28000','SwiftPress Guest credentials are invalid or expired','token bound to exact session');
SELECT throws_ok($$SELECT public.issue_guest_draft_upload('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64),'105f6450-2b6c-482c-81a9-d1fc3842944b','test.pdf','application/pdf',7)$$,'42501','Owned Guest draft required','cross-branch/session submission rejected');
RESET ROLE;
UPDATE public.guest_sessions SET created_at=now()-interval '2 hours',submission_expires_at=now()-interval '1 hour' WHERE id='38588255-6ac6-4fb2-b83c-18bbd19b8b93';
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.issue_guest_draft_upload('38588255-6ac6-4fb2-b83c-18bbd19b8b93',repeat('b',64),'105f6450-2b6c-482c-81a9-d1fc3842944b','test.pdf','application/pdf',7)$$,'28000','SwiftPress Guest credentials are invalid or expired','expired Guest cannot issue');
RESET ROLE;
UPDATE public.guest_sessions SET submission_expires_at=now()+interval '29 minutes' WHERE id='38588255-6ac6-4fb2-b83c-18bbd19b8b93';
SET LOCAL ROLE service_role;
INSERT INTO cp238_tickets VALUES
 ('one',public.issue_guest_draft_upload('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64),'3c2ce180-c5be-437e-9d3d-341e7bd6dba8','test.pdf','application/pdf',7)),
 ('two',public.issue_guest_draft_upload('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64),'3c2ce180-c5be-437e-9d3d-341e7bd6dba8','test.pdf','application/pdf',7)),
 ('other',public.issue_guest_draft_upload('38588255-6ac6-4fb2-b83c-18bbd19b8b93',repeat('b',64),'105f6450-2b6c-482c-81a9-d1fc3842944b','test.pdf','application/pdf',7));
-- 16-28: actual durable admissions, claims and cancellation; no Storage dispatch.
SELECT is((SELECT count(*) FROM cp238_tickets),3::bigint,'three real SQL admissions issued');
SELECT is((SELECT count(DISTINCT value->>'attempt_id') FROM cp238_tickets),3::bigint,'attempt IDs are unique');
SELECT isnt((SELECT value->>'path' FROM cp238_tickets WHERE label='one'),(SELECT value->>'path' FROM cp238_tickets WHERE label='two'),'same slot never reuses a physical path');
SELECT is(split_part(value->>'path','/',2),'ce9f6d51-1200-4a7f-af61-d9560b88bd9f','Guest session identity bound in immutable path') FROM cp238_tickets WHERE label='one';
SELECT is(split_part(value->>'path','/',3),'3c2ce180-c5be-437e-9d3d-341e7bd6dba8','submission identity bound in immutable path') FROM cp238_tickets WHERE label='one';
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,repeat('c',64)) FROM cp238_tickets WHERE label='one'$$,'PT409','Writer ticket unavailable or consumed','incorrect writer ticket rejected');
INSERT INTO cp238_results SELECT 'claim',public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp238_tickets WHERE label='one';
SELECT is((SELECT value->>'protocol' FROM cp238_results WHERE label='claim'),'1','correct Guest writer ticket claimed');
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp238_tickets WHERE label='one'$$,'PT409','Writer ticket unavailable or consumed','duplicate claim rejected');
SELECT throws_ok($$SELECT public.cancel_managed_guest_upload('38588255-6ac6-4fb2-b83c-18bbd19b8b93',repeat('b',64),(value->>'attempt_id')::uuid) FROM cp238_tickets WHERE label='two'$$,'42501','Owned managed Guest attempt required','other Guest cannot cancel');
SELECT is(public.cancel_managed_guest_upload('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64),(value->>'attempt_id')::uuid),true,'own Guest cancellation closes admission') FROM cp238_tickets WHERE label='two';
SELECT throws_ok($$SELECT public.claim_managed_draft_write((value->>'attempt_id')::uuid,value->>'ticket') FROM cp238_tickets WHERE label='two'$$,'PT409','Writer ticket unavailable or consumed','canceled writer cannot claim');
SELECT throws_ok($$SELECT public.register_managed_guest_draft_file('ce9f6d51-1200-4a7f-af61-d9560b88bd9f',repeat('a',64),(value->>'attempt_id')::uuid) FROM cp238_tickets WHERE label='one'$$,'55000','Exact managed Storage receipt unavailable','no registration without actual Storage observation');
RESET ROLE;
SELECT throws_ok($$SELECT pg_temp.cp238_probe('mutate_identity')$$,'55000','Managed write identity is immutable','attempt path cannot be reassigned');
-- 29-31: no Storage metadata, provider model or writer-finality fabrication.
SELECT is((SELECT count(*) FROM storage.objects),(SELECT count FROM cp238_storage_baseline),'Storage catalog untouched');
SELECT is(pg_temp.cp238_probe('config')->>'writer_model_accepted','false','no writer model accepted');
SELECT is(pg_temp.cp238_probe('attempt')->>'state','uncertain','admitted Guest writer remains unresolved');

SELECT pg_temp.cp238_probe('seed_observation_fixture');
SET LOCAL ROLE service_role;
INSERT INTO cp238_results VALUES('observation',public.observe_abandoned_draft_reconciliation(1));
RESET ROLE;
-- 32-43: real SQL observation of an unresolved, catalog-absent exact admission.
SELECT is((SELECT value->>'observed' FROM cp238_results WHERE label='observation'),'1','bounded exact candidate observed');
SELECT is(pg_temp.cp238_probe('observation')->>'catalog_state','absent','catalog absence recorded separately');
SELECT is(pg_temp.cp238_probe('observation')->>'protection_state','protected_or_unresolved','uncertain writer never becomes eligible');
SELECT is(pg_temp.cp238_probe('observation')->>'physical_absence','unverified','catalog absence cannot prove physical absence');
SELECT is((SELECT value->>'authorizes_deletion' FROM cp238_results WHERE label='observation'),'false','observation never grants deletion authority');
SELECT is(pg_temp.cp238_probe('observation')->>'api_absence','not_checked','no API absence fabricated');
SET LOCAL ROLE service_role;
SELECT is(public.observe_abandoned_draft_reconciliation(1)->>'observed','0','idempotent immediate repeat respects backoff');
RESET ROLE;
SELECT pg_temp.cp238_probe('due');
SET LOCAL ROLE service_role;
SELECT is(public.observe_abandoned_draft_reconciliation(1)->>'observed','1','due observation can retry without Storage mutation');
RESET ROLE;
SELECT is(pg_temp.cp238_probe('observation')->>'sequence','2','retry retains distinct immutable history');
SELECT throws_ok($$SELECT pg_temp.cp238_probe('history_update')$$,'55000','Reconciliation observations are append-only','history cannot be rewritten');
SELECT throws_ok($$SELECT pg_temp.cp238_probe('history_delete')$$,'55000','Reconciliation observations are append-only','history cannot be deleted');
SELECT ok((pg_temp.cp238_probe('head')->>'next_check_at')::timestamptz>statement_timestamp(),'retry backoff is durable');
-- 44-48: explicit synthetic counter boundary, not 95 fabricated real observations.
SELECT pg_temp.cp238_probe('limit_fixture');
SET LOCAL ROLE service_role;
SELECT is(public.observe_abandoned_draft_reconciliation(1)->>'observed','1','last bounded observation executes');
RESET ROLE;
SELECT is(pg_temp.cp238_probe('head')->>'review_reason','observation_limit','exhausted uncertainty requires manual review');
SET LOCAL ROLE service_role;
SELECT is(public.observe_abandoned_draft_reconciliation(1)->>'observed','0','manual review never retries automatically');
RESET ROLE;
SELECT is((SELECT count(*) FROM ((SELECT * FROM cp238_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)
 UNION ALL (SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp238_members)) d),0::bigint,'temporary membership restored exactly');
SELECT pg_temp.cp238_probe('disable');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_each(pg_temp.cp238_probe('config')) x WHERE x.key IN
 ('lifecycle_enabled','eligibility_enabled','deletion_enabled','schedule_enabled','writer_boundary_enabled','identity_mapping_ready','writer_model_accepted') AND x.value<>'false'::jsonb),'all seven gates disabled before rollback');
SELECT * FROM finish();
ROLLBACK;
