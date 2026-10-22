-- Isolated database contract tests. Storage rows below are synthetic catalogue
-- fixtures, not provider observations or successful live deletion evidence.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR session_user<>'postgres' OR current_database()<>'historical_review'
  OR current_setting('server_version') NOT LIKE '17.6%'
  OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable historical QA test context required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
CREATE TEMP TABLE cp242_members AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE cp242_storage AS SELECT md5(coalesce(jsonb_agg(to_jsonb(o) ORDER BY id)::text,'[]')) AS digest FROM storage.objects o;
-- Temporary local probe permission only; transaction rollback restores it.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION swiftpress_historical_qa.eligible(uuid) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
-- Existing financial guard is invoker-authority. Grant only its exact pure
-- calculation helper to the isolated fixture author; rollback restores ACLs.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_installment_centavos(numeric,text,text),public.swiftpress_bulk_eligible(public.order_type,text,integer),public.swiftpress_is_service_role_request() TO postgres;
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT plan(52);
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy WHERE enabled),'historical policy disabled by default');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted),'all seven managed gates false');
SELECT ok((SELECT bool_and(c.relrowsecurity AND c.relforcerowsecurity AND c.relowner='swiftpress_function_owner'::regrole) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_historical_qa' AND c.relkind='r'),'private historical tables force RLS with dedicated owner');
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_historical_qa','USAGE'),'service has no direct private schema access');
SELECT ok(NOT has_function_privilege('service_role','public.authorize_historical_qa_cleanup(uuid,uuid,jsonb,text)','EXECUTE'),'service cannot authorize a manifest');
SELECT ok(NOT has_function_privilege('anon','public.claim_historical_qa_cleanup()','EXECUTE'),'anonymous cannot claim');
SELECT ok(NOT has_function_privilege('authenticated','public.record_historical_qa_cleanup(uuid,uuid,text,jsonb)','EXECUTE'),'browser cannot fabricate observations');
SELECT ok((SELECT bool_and(prosecdef AND proowner='swiftpress_function_owner'::regrole AND 'search_path=pg_catalog'=ANY(proconfig)) FROM pg_proc WHERE proname IN ('prepare_historical_qa_checkpoint','authorize_historical_qa_cleanup','activate_historical_qa_cleanup','review_historical_qa_claim','claim_historical_qa_cleanup','dispatch_historical_qa_cleanup','record_historical_qa_cleanup')),'all historical RPC ownership and search paths fixed');
SELECT throws_ok($$SELECT public.prepare_historical_qa_checkpoint('test operator reference','{}',now()+interval '10 minutes')$$,'22023','Human maintenance and residual-risk acceptance required','no checkpoint without maintenance and explicit unknown-writer risk acceptance');
CREATE TEMP TABLE cp242_context(label text PRIMARY KEY,value jsonb);
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE n name; BEGIN
 SELECT nspname INTO STRICT n FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',n);
END $temp$;
GRANT SELECT ON cp242_context TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp242_private(p_action text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $probe$
DECLARE eligible boolean;
BEGIN
 IF p_action IN ('admitted_writer','legacy_uncertainty') THEN
  BEGIN
   INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,bucket,object_path,writer,state)
    VALUES('24200000-0000-4000-8000-000000000003','24200000-0000-4000-8000-000000000004','order-files','cp242/synthetic-writer',
     'guest_signed',CASE WHEN p_action='admitted_writer' THEN 'admitted' ELSE 'uncertain' END);
   eligible:=swiftpress_historical_qa.eligible('24200000-0000-4000-8000-000000000004');
   RAISE EXCEPTION USING ERRCODE='ZX242',MESSAGE='Rollback synthetic writer probe';
  EXCEPTION WHEN SQLSTATE 'ZX242' THEN RETURN eligible;
  END;
 ELSIF p_action='reopen' THEN
  UPDATE swiftpress_historical_qa.authorizations SET state='authorized' WHERE id=(SELECT (value->>'authorization_id')::uuid FROM pg_temp.cp242_context WHERE label='crash');
 ELSIF p_action='observe' THEN
  INSERT INTO swiftpress_abandoned_draft_discovery.discovery_history(run_id,path,object_id,storage_version,classification,reappeared)
   SELECT '24200000-0000-4000-8000-000000000009',name,id,version,'identity_mismatch',true FROM storage.objects WHERE id='24200000-0000-4000-8000-000000000007';
 ELSE RAISE EXCEPTION 'Unknown isolated fixture probe'; END IF;
 RETURN true;
END $probe$;
REVOKE ALL ON FUNCTION pg_temp.cp242_private(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp242_private(text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

INSERT INTO cp242_context SELECT 'checkpoint',to_jsonb(public.prepare_historical_qa_checkpoint('synthetic test maintenance',
 '{"qa_only":true,"admissions_paused":true,"known_operations_drained":true,"unobservable_provider_writers_risk_accepted":true,"maintenance_evidence":"synthetic isolated test checkpoint"}',clock_timestamp()+interval '30 minutes'));
INSERT INTO public.branches(id,name,address,is_active) VALUES ('24200000-0000-4000-8000-000000000001','CP242','Synthetic',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,created_at,submission_expires_at,terminated_at,termination_reason,sanitized_at)
 VALUES('24200000-0000-4000-8000-000000000002','24200000-0000-4000-8000-000000000001','synthetic','terminated',now()-interval '4 days',now()-interval '3 days',now()-interval '2 days','submission_timeout',now()-interval '2 days');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at)
 VALUES('24200000-0000-4000-8000-000000000003','24200000-0000-4000-8000-000000000001','24200000-0000-4000-8000-000000000002','bw_print','walk_in','draft',now()-interval '3 days');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,validation_status,original_bucket,original_object_path,preview_bucket,preview_object_path)
 VALUES('24200000-0000-4000-8000-000000000004','24200000-0000-4000-8000-000000000003',1,'walk_in_temporary','synthetic.pdf','application/pdf','pdf',12,'valid','order-files',
 'walk-in/24200000-0000-4000-8000-000000000002/24200000-0000-4000-8000-000000000003/1','order-files',
 'validation-previews/registered/24200000-0000-4000-8000-000000000003/24200000-0000-4000-8000-000000000004.pdf');
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT DO NOTHING;
INSERT INTO storage.objects(id,bucket_id,name,version,metadata) SELECT
 '24200000-0000-4000-8000-000000000005','order-files',original_object_path,'original-v1','{"size":12}' FROM public.order_files WHERE id='24200000-0000-4000-8000-000000000004';
INSERT INTO storage.objects(id,bucket_id,name,version,metadata) SELECT
 '24200000-0000-4000-8000-000000000006','order-files',preview_object_path,'preview-v1','{"size":8}' FROM public.order_files WHERE id='24200000-0000-4000-8000-000000000004';
INSERT INTO cp242_context SELECT 'objects',jsonb_agg(jsonb_build_object('kind',CASE WHEN version='original-v1' THEN 'original' ELSE 'preview' END,
 'bucket',bucket_id,'path',name,'object_id',id,'storage_version',version,'bytes',(metadata->>'size')::bigint) ORDER BY name) FROM storage.objects WHERE id IN ('24200000-0000-4000-8000-000000000005','24200000-0000-4000-8000-000000000006');
SELECT ok(swiftpress_historical_qa.eligible('24200000-0000-4000-8000-000000000004'),'terminated due Guest original/preview eligible only for separate policy');
CREATE FUNCTION pg_temp.cp242_locked_probe() RETURNS boolean LANGUAGE plpgsql AS $probe$
DECLARE protected boolean;
BEGIN
 BEGIN
  UPDATE public.order_submissions SET configuration_locked_at=clock_timestamp() WHERE id='24200000-0000-4000-8000-000000000003';
  protected:=NOT swiftpress_historical_qa.eligible('24200000-0000-4000-8000-000000000004');
  RAISE EXCEPTION USING ERRCODE='ZX242',MESSAGE='Rollback synthetic lock probe';
 EXCEPTION WHEN SQLSTATE 'ZX242' THEN RETURN protected;
 END;
END $probe$;
SELECT ok(pg_temp.cp242_locked_probe(),'locked submission lifecycle protected; fixture rollback respects immutable quotation');
CREATE FUNCTION pg_temp.cp242_safety_probe(p_action text) RETURNS boolean LANGUAGE plpgsql AS $probe$
DECLARE protected boolean;
BEGIN
 BEGIN
  IF p_action='payment' THEN
   UPDATE public.order_submissions SET subtotal_amount=1,total_amount=1 WHERE id='24200000-0000-4000-8000-000000000003';
   INSERT INTO public.payments(submission_id,branch_id,method,amount,idempotency_key)
    VALUES('24200000-0000-4000-8000-000000000003','24200000-0000-4000-8000-000000000001','cash',1,'cp242-synthetic-payment');
  ELSIF p_action='analysis' THEN
   INSERT INTO public.file_analyses(file_id,service_code,status) VALUES('24200000-0000-4000-8000-000000000004','bw_print','queued');
  ELSIF p_action='retention' THEN
   UPDATE public.order_files SET retention_delete_at=clock_timestamp()+interval '1 day' WHERE id='24200000-0000-4000-8000-000000000004';
  ELSIF p_action='validation' THEN
   UPDATE public.order_files SET validation_status='pending' WHERE id='24200000-0000-4000-8000-000000000004';
  ELSE RAISE EXCEPTION 'Unknown synthetic safety probe'; END IF;
  protected:=NOT swiftpress_historical_qa.eligible('24200000-0000-4000-8000-000000000004');
  RAISE EXCEPTION USING ERRCODE='ZX242',MESSAGE='Rollback synthetic safety probe';
 EXCEPTION WHEN SQLSTATE 'ZX242' THEN RETURN protected;
 END;
END $probe$;
SELECT ok(pg_temp.cp242_safety_probe('payment'),'every payment protects the draft, including pending payment');
SELECT ok(pg_temp.cp242_safety_probe('analysis'),'queued analysis prevents deletion');
SELECT ok(pg_temp.cp242_safety_probe('retention'),'explicit later retention prevents deletion');
SELECT ok(pg_temp.cp242_safety_probe('validation'),'pending Validator work prevents deletion');
SELECT ok(NOT pg_temp.cp242_private('admitted_writer'),'known admitted writer prevents deletion');
SELECT ok(pg_temp.cp242_private('legacy_uncertainty'),'legacy provider uncertainty remains explicit; separate Human policy is required');

SELECT throws_ok($$SELECT public.authorize_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),'24200000-0000-4000-8000-000000000004',(SELECT jsonb_build_array(value->0) FROM cp242_context WHERE label='objects'),'synthetic QA review manifest')$$,'55000','Every original and preview requires exact evidence','cannot omit required original or preview');
INSERT INTO cp242_context SELECT 'authorized',public.authorize_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),
 '24200000-0000-4000-8000-000000000004',(SELECT value FROM cp242_context WHERE label='objects'),'synthetic QA review manifest');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.authorizations),2::bigint,'two identities separately authorized');
SELECT ok((SELECT bool_and(length(manifest_digest)=64) FROM swiftpress_historical_qa.authorizations),'immutable manifest SHA-256 retained');
SELECT throws_ok($$SELECT pg_temp.cp242_private('admitted_writer')$$,'55000','Historical QA submission retired for review','approved submission cannot admit another known writer');
SELECT throws_ok($$UPDATE public.order_submissions SET configuration_locked_at=clock_timestamp() WHERE id='24200000-0000-4000-8000-000000000003'$$,'55000','Historical QA submission retired for review','new lifecycle/order admission blocked by tombstone');
SELECT throws_ok($$UPDATE public.order_files SET original_object_path=original_object_path||'/replacement' WHERE id='24200000-0000-4000-8000-000000000004'$$,'55000',NULL,'file identity cannot change after approval');
SELECT public.activate_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),'synthetic activation approval',true);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.activate_historical_qa_cleanup(NULL,'unauthorized activation',false)$$,'42501',NULL,'service cannot activate policy');
RESET ROLE;
INSERT INTO cp242_context SELECT 'claim',public.claim_historical_qa_cleanup();
SELECT is((SELECT value->>'policy' FROM cp242_context WHERE label='claim'),'historical_qa_risk_accepted','claim cannot masquerade as managed orphan');
SELECT is(public.claim_historical_qa_cleanup(),NULL::jsonb,'unresolved claim prevents another concurrent executor');
SELECT is(public.dispatch_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='claim'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='claim')),true,'fresh exact identity and protections permit one dispatch');
SELECT is(public.dispatch_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='claim'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='claim')),false,'second dispatch rejected before DELETE');
-- No actual provider DELETE. A rejection is recorded without synthetic absence.
SELECT is(public.record_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='claim'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='claim'),'uncertain',
 '{"protocol":2,"provider_version":"1.80.2","response":null,"absent":false,"absence_response":null,"physical_erasure":false}')->>'recorded','true','ambiguous operation recorded once without absence');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.completions),0::bigint,'partial/uncertain original-preview cleanup never finalizes');
SELECT is(public.dispatch_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='claim'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='claim')),false,'uncertain generation never retries');
INSERT INTO cp242_context SELECT 'crash',public.claim_historical_qa_cleanup();
SELECT is(public.claim_historical_qa_cleanup(),NULL::jsonb,'process interruption leaves a durable consumed claim');
SELECT set_config('request.jwt.claims','{}',true);
SELECT public.activate_historical_qa_cleanup(NULL,NULL,false);
SELECT is(public.review_historical_qa_claim((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='crash'),'Human isolated crash review; executor stopped'),true,'Human closes crash slot for review without reauthorizing DELETE');
SELECT throws_ok($$SELECT pg_temp.cp242_private('reopen')$$,'55000','Historical authorization cannot be rewritten or retried','consumed generation cannot reopen');
SELECT throws_ok($$SELECT public.authorize_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),'24200000-0000-4000-8000-000000000004',(SELECT value FROM cp242_context WHERE label='objects'),'synthetic repeated QA review')$$,'23505',NULL,'same exact generation cannot be reauthorized');
-- Replacement is a distinct observed generation, not a managed orphan.
UPDATE storage.objects SET id=CASE WHEN version='original-v1' THEN '24200000-0000-4000-8000-000000000007'::uuid ELSE '24200000-0000-4000-8000-000000000008'::uuid END,version=version||'-replacement'
 WHERE id IN ('24200000-0000-4000-8000-000000000005','24200000-0000-4000-8000-000000000006');
UPDATE cp242_context SET value=(SELECT jsonb_agg(jsonb_build_object('kind',CASE WHEN version LIKE 'original%' THEN 'original' ELSE 'preview' END,
 'bucket',bucket_id,'path',name,'object_id',id,'storage_version',version,'bytes',(metadata->>'size')::bigint)) FROM storage.objects WHERE id IN ('24200000-0000-4000-8000-000000000007','24200000-0000-4000-8000-000000000008')) WHERE label='objects';
SELECT pg_temp.cp242_private('observe');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.observations),1::bigint,'existing scanner durably observes reappearance without authorization');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.authorizations),2::bigint,'scanner never approves replacement deletion');
SELECT public.authorize_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),
 '24200000-0000-4000-8000-000000000004',(SELECT value FROM cp242_context WHERE label='objects'),'new separate Human replacement decision');
SELECT is((SELECT max(generation) FROM swiftpress_historical_qa.authorizations),2,'second generation needs explicit fresh Human decision');
SELECT throws_ok($$SELECT public.authorize_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),'24200000-0000-4000-8000-000000000004',(SELECT value FROM cp242_context WHERE label='objects'),'third Human replacement review')$$,'55000','Two generations exhausted; mandatory Human review','third generation prohibited even with another approval reference');
-- Positive finalization uses explicitly synthetic catalogue/evidence doubles.
-- It establishes SQL acceptance rules, not actual provider deletion evidence.
SELECT public.activate_historical_qa_cleanup((SELECT (value#>>'{}')::uuid FROM cp242_context WHERE label='checkpoint'),'isolated second generation activation',true);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO cp242_context SELECT 'success1',public.claim_historical_qa_cleanup();
SELECT is(public.dispatch_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success1'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success1')),true,'second generation dispatch independently rechecks identity');
INSERT INTO cp242_context SELECT 'evidence1',jsonb_build_object('protocol',2,'provider_version','1.80.2','physical_erasure',false,'absent',true,
 'absence_response',jsonb_build_object('http_status',400,'status',404,'code','NoSuchKey'),
 'response',jsonb_build_object('status',200,'objects',jsonb_build_array(jsonb_build_object('id',value->>'object_id','bucket_id','order-files','name',value->>'path','version',value->>'storage_version','metadata',jsonb_build_object('size',value->'bytes'))))) FROM cp242_context WHERE label='success1';
SELECT throws_ok($$SELECT public.record_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success1'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success1'),'acknowledged',(SELECT jsonb_set(value,'{absence_response}','{"http_status":404,"status":404,"code":"AccessDenied"}') FROM cp242_context WHERE label='evidence1'))$$,'22023','Exact deletion acknowledgement and authorized absence required','generic or unauthorized absence cannot complete');
UPDATE storage.objects SET name='isolated-synthetic-removed/'||id WHERE id=(SELECT (value->>'object_id')::uuid FROM cp242_context WHERE label='success1');
SELECT is(public.record_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success1'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success1'),'acknowledged',(SELECT value FROM cp242_context WHERE label='evidence1'))->>'accepted_absence','true','synthetic exact operational evidence accepted under fresh protection checks');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.completions),0::bigint,'one absent object cannot finalize original-preview pair');
INSERT INTO cp242_context SELECT 'success2',public.claim_historical_qa_cleanup();
SELECT is(public.dispatch_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success2'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success2')),true,'remaining original or preview has its own one-shot dispatch');
INSERT INTO cp242_context SELECT 'evidence2',jsonb_build_object('protocol',2,'provider_version','1.80.2','physical_erasure',false,'absent',true,
 'absence_response',jsonb_build_object('http_status',400,'status',404,'code','NoSuchKey'),
 'response',jsonb_build_object('status',200,'objects',jsonb_build_array(jsonb_build_object('id',value->>'object_id','bucket_id','order-files','name',value->>'path','version',value->>'storage_version','metadata',jsonb_build_object('size',value->'bytes'))))) FROM cp242_context WHERE label='success2';
UPDATE storage.objects SET name='isolated-synthetic-removed/'||id WHERE id=(SELECT (value->>'object_id')::uuid FROM cp242_context WHERE label='success2');
SELECT is(public.record_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success2'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success2'),'acknowledged',(SELECT value FROM cp242_context WHERE label='evidence2'))->>'completed','true','logical operational retirement requires both exact original and preview absent');
SELECT is(public.record_historical_qa_cleanup((SELECT (value->>'authorization_id')::uuid FROM cp242_context WHERE label='success2'),(SELECT (value->>'claim_id')::uuid FROM cp242_context WHERE label='success2'),'acknowledged',(SELECT value FROM cp242_context WHERE label='evidence2'))->>'recorded','true','lost finalization acknowledgement may repeat only identical evidence, never DELETE');
SELECT is(public.claim_historical_qa_cleanup(),NULL::jsonb,'completed or consumed generations cannot be polled into another DELETE');
SELECT set_config('request.jwt.claims','{}',true);
SELECT public.activate_historical_qa_cleanup(NULL,NULL,false);
SELECT is((SELECT count(*) FROM swiftpress_abandoned_drafts.cleanup_queue),0::bigint,'legacy objects never become managed orphans');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE finality_verified_at IS NOT NULL),'no legacy finality fabricated');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.results WHERE physical_erasure),'no physical erasure claim');
SELECT is((SELECT count(*) FROM swiftpress_historical_qa.activation_events),4::bigint,'activation and shutdown decisions remain durably audited before rollback');
SELECT ok(NOT EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM cp242_members) UNION ALL (SELECT * FROM cp242_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)),'owner memberships unchanged');
SELECT * FROM finish();
ROLLBACK;
