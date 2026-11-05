BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'exactly 43 public application tables remain');
SELECT columns_are('public','file_analyses',ARRAY['id','file_id','service_code','status','engine_version','total_pages','summary','error_code','error_message','started_at','completed_at','created_at','updated_at','worker_id','lease_expires_at','attempt_count'],'file_analyses has only the three minimum Package 3 ownership columns');
SELECT ok(to_regclass('public.file_analyses_durable_queue_order_idx') IS NOT NULL,'queued oldest-eligible claim index exists');
SELECT ok(pg_get_indexdef('public.file_analyses_durable_queue_order_idx'::regclass) LIKE '%created_at, id%WHERE (status = ''queued''%','queue index is partial and ordered by durable queue age');

SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
  'public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure,
  'public.renew_registered_customer_file_analysis_lease(uuid,text,integer)'::regprocedure,
  'public.recover_stale_registered_customer_file_analyses(integer,integer)'::regprocedure,
  'public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)'::regprocedure,
  'public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)'::regprocedure,
  'public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure
) AND pg_get_userbyid(proowner)='swiftpress_file_analysis_owner' AND prosecdef AND 'search_path=pg_catalog'=ANY(COALESCE(proconfig,ARRAY[]::text[]))),6::bigint,'all worker RPCs use the isolated owner, SECURITY DEFINER, and hardened search_path');
SELECT is((SELECT count(*) FROM pg_auth_members WHERE (roleid='swiftpress_file_analysis_owner'::regrole OR member='swiftpress_file_analysis_owner'::regrole) AND (inherit_option OR set_option)),0::bigint,'temporary protected-owner membership is fully removed');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.file_analyses'::regclass),'file_analyses RLS remains enabled');
SELECT ok(pg_get_functiondef('public.get_registered_customer_file_analysis_results(uuid)'::regprocedure) NOT LIKE '%worker_id%' AND pg_get_functiondef('public.get_registered_customer_file_analysis_results(uuid)'::regprocedure) NOT LIKE '%lease_expires_at%','customer projections do not expose worker ownership metadata');

SELECT ok(
  has_function_privilege('service_role','public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)','EXECUTE')
  AND has_function_privilege('service_role','public.renew_registered_customer_file_analysis_lease(uuid,text,integer)','EXECUTE')
  AND has_function_privilege('service_role','public.recover_stale_registered_customer_file_analyses(integer,integer)','EXECUTE')
  AND has_function_privilege('service_role','public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)','EXECUTE')
  AND has_function_privilege('service_role','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE'),
  'service_role can execute every internal worker RPC');
SELECT ok(
  NOT has_function_privilege('anon','public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)','EXECUTE')
  AND NOT has_function_privilege('anon','public.renew_registered_customer_file_analysis_lease(uuid,text,integer)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.renew_registered_customer_file_analysis_lease(uuid,text,integer)','EXECUTE')
  AND NOT has_function_privilege('anon','public.recover_stale_registered_customer_file_analyses(integer,integer)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.recover_stale_registered_customer_file_analyses(integer,integer)','EXECUTE')
  AND NOT has_function_privilege('anon','public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)','EXECUTE')
  AND NOT has_function_privilege('anon','public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)','EXECUTE')
  AND NOT has_function_privilege('anon','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE'),
  'browser roles cannot execute any worker ownership RPC');
SELECT is((SELECT count(*) FROM pg_proc AS function_record CROSS JOIN LATERAL aclexplode(COALESCE(function_record.proacl,acldefault('f',function_record.proowner))) AS acl WHERE function_record.oid IN(
  'public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure,
  'public.renew_registered_customer_file_analysis_lease(uuid,text,integer)'::regprocedure,
  'public.recover_stale_registered_customer_file_analyses(integer,integer)'::regprocedure,
  'public.complete_registered_customer_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)'::regprocedure,
  'public.fail_registered_customer_file_analysis_attempt(uuid,text,text,text)'::regprocedure,
  'public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure
) AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),0::bigint,'PUBLIC has no worker RPC execution grant');
SELECT ok(
  NOT has_function_privilege('service_role','public.claim_registered_customer_file_analysis(uuid,text)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.complete_registered_customer_file_analysis(uuid,integer,jsonb,jsonb)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.fail_registered_customer_file_analysis(uuid,text,text)','EXECUTE'),
  'legacy ownerless claim and finalize RPCs are closed to service_role');
SELECT ok(pg_get_functiondef('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure) LIKE '%FOR UPDATE OF analysis_record, submission_record SKIP LOCKED%','claim-next locks analysis and Package 2 cancellation authority in one SKIP LOCKED transaction');
SELECT ok(pg_get_functiondef('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure) LIKE '%ORDER BY analysis_record.created_at, analysis_record.id%','claim-next uses deterministic oldest-eligible ordering');
SELECT ok(pg_get_functiondef('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure) LIKE '%submission_record.status = ''draft''%' AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis(text,text,text,integer,integer)'::regprocedure) LIKE '%configuration_locked_at IS NULL%','canceled and Proceed-locked submissions are excluded in PostgreSQL');

-- Preserve unrelated local work while preventing legitimate pre-existing
-- queued rows from contaminating this rollback-only ordering fixture.
CREATE TEMP TABLE preexisting_queued_analyses(id uuid PRIMARY KEY) ON COMMIT DROP;
INSERT INTO preexisting_queued_analyses(id)
SELECT id FROM public.file_analyses
WHERE status = 'queued'::public.analysis_status;

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-0000-0000-000000610001','Durable Worker Branch 061','Worker Test Address',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-0000-0000-000000610002','authenticated','authenticated','durable-worker-061@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-0000-0000-000000610002','Durable Worker Customer 061','customer',true);

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,configuration_locked_at) VALUES
('00000000-0000-0000-0000-000000610101','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','bw_print','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000610102','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','bw_print','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000610103','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000610104','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000610105','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000610106','00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','book_binding','registered','draft',pg_catalog.now(),NULL);

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-0000-0000-000000610201','00000000-0000-0000-0000-000000610101',1,'registered','oldest.pdf','application/pdf','pdf',1000,'order-files','test/061/oldest',1,'valid'),
('00000000-0000-0000-0000-000000610202','00000000-0000-0000-0000-000000610102',1,'registered','second.pdf','application/pdf','pdf',1000,'order-files','test/061/second',1,'valid'),
('00000000-0000-0000-0000-000000610203','00000000-0000-0000-0000-000000610103',1,'registered','single.pdf','application/pdf','pdf',1000,'order-files','test/061/single',1,'valid'),
('00000000-0000-0000-0000-000000610204','00000000-0000-0000-0000-000000610104',1,'registered','canceled.pdf','application/pdf','pdf',1000,'order-files','test/061/canceled',1,'valid'),
('00000000-0000-0000-0000-000000610205','00000000-0000-0000-0000-000000610105',1,'registered','locked.pdf','application/pdf','pdf',1000,'order-files','test/061/locked',1,'valid'),
('00000000-0000-0000-0000-000000610206','00000000-0000-0000-0000-000000610106',1,'registered','retry.pdf','application/pdf','pdf',1000,'order-files','test/061/retry',1,'valid');

CREATE TEMP TABLE worker_claims(label text PRIMARY KEY, payload jsonb) ON COMMIT DROP;
INSERT INTO worker_claims VALUES
('oldest',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610201'))),
('second',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610202'))),
('single',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610203'))),
('canceled',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610204'))),
('locked',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610205'))),
('retry',pg_catalog.jsonb_build_object('analysis_id',public.queue_registered_customer_file_analysis('00000000-0000-0000-0000-000000610206')));

UPDATE public.file_analyses SET created_at='2026-08-29 00:00:00+00' WHERE file_id='00000000-0000-0000-0000-000000610201';
UPDATE public.file_analyses SET created_at='2026-08-29 00:01:00+00' WHERE file_id='00000000-0000-0000-0000-000000610202';
UPDATE public.file_analyses AS analysis_record
SET created_at = 'infinity'::timestamptz
FROM preexisting_queued_analyses AS preexisting
WHERE analysis_record.id = preexisting.id;
UPDATE public.order_submissions SET status='expired' WHERE id='00000000-0000-0000-0000-000000610104';
UPDATE public.order_submissions SET configuration_locked_at=pg_catalog.now() WHERE id='00000000-0000-0000-0000-000000610105';
UPDATE public.order_submissions SET configuration_locked_at=pg_catalog.now() WHERE id='00000000-0000-0000-0000-000000610106';

INSERT INTO worker_claims VALUES('worker-a',public.claim_next_registered_customer_file_analysis('worker-a','engine-061','document',120,3));
INSERT INTO worker_claims VALUES('worker-b',public.claim_next_registered_customer_file_analysis('worker-b','engine-061','document',120,3));
SELECT is((SELECT payload->>'file_id' FROM worker_claims WHERE label='worker-a'),'00000000-0000-0000-0000-000000610201','first worker receives the oldest eligible queued analysis');
SELECT is((SELECT payload->>'file_id' FROM worker_claims WHERE label='worker-b'),'00000000-0000-0000-0000-000000610202','second worker receives a different queued analysis');
SELECT isnt((SELECT payload->>'analysis_id' FROM worker_claims WHERE label='worker-a'),(SELECT payload->>'analysis_id' FROM worker_claims WHERE label='worker-b'),'two workers never receive the same analysis');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE worker_id IN('worker-a','worker-b') AND status='processing'),2::bigint,'claimed rows persist processing ownership');

INSERT INTO worker_claims VALUES('single-owner',public.claim_next_registered_customer_file_analysis('worker-single','engine-061','book_binding',120,3));
SELECT is(public.claim_next_registered_customer_file_analysis('worker-loser','engine-061','book_binding',120,3),NULL::jsonb,'with one eligible job exactly one worker wins; canceled and locked rows are skipped');
SELECT ok(public.renew_registered_customer_file_analysis_lease(((SELECT payload->>'analysis_id' FROM worker_claims WHERE label='single-owner')::uuid),'worker-single',120),'current owner renews a live lease');
SELECT ok(NOT public.renew_registered_customer_file_analysis_lease(((SELECT payload->>'analysis_id' FROM worker_claims WHERE label='single-owner')::uuid),'worker-old',120),'non-owner cannot renew the lease');
SELECT is(public.recover_stale_registered_customer_file_analyses(3)->>'requeued','0','live ownership is not recovered');

UPDATE public.file_analyses SET lease_expires_at=pg_catalog.clock_timestamp()-interval '1 second' WHERE id=((SELECT payload->>'analysis_id' FROM worker_claims WHERE label='single-owner')::uuid);
SELECT is(public.recover_stale_registered_customer_file_analyses(3)->>'requeued','1','expired ownership is safely requeued');
INSERT INTO worker_claims VALUES('replacement',public.claim_next_registered_customer_file_analysis('worker-replacement','engine-061','book_binding',120,3));
SELECT throws_ok(pg_catalog.format('SELECT public.fail_registered_customer_file_analysis_attempt(%L::uuid,%L,%L,%L)',(SELECT payload->>'analysis_id' FROM worker_claims WHERE label='single-owner'),'worker-single','old_worker','stale'), 'P0002', NULL::text, 'stale worker cannot finalize over the replacement owner');
SELECT lives_ok(pg_catalog.format('SELECT public.fail_registered_customer_file_analysis_attempt(%L::uuid,%L,%L,%L)',(SELECT payload->>'analysis_id' FROM worker_claims WHERE label='replacement'),'worker-replacement','deterministic_failure','safe failure'), 'current owner can persist a deterministic terminal failure');
SELECT is(public.claim_next_registered_customer_file_analysis('worker-after-failure','engine-061','book_binding',120,3),NULL::jsonb,'deterministic failure is not requeued forever');

UPDATE public.file_analyses SET status='processing',worker_id='worker-retry',lease_expires_at='-infinity'::timestamptz,attempt_count=3,engine_version='engine-061',started_at=pg_catalog.now() WHERE file_id='00000000-0000-0000-0000-000000610206';
SELECT is(public.recover_stale_registered_customer_file_analyses(3,1)->>'failed','1','expired ownership at the attempt bound becomes failed');
SELECT is((SELECT error_code FROM public.file_analyses WHERE file_id='00000000-0000-0000-0000-000000610206'),'worker_lost_max_attempts','bounded infrastructure-loss failure is distinguishable');

UPDATE public.order_submissions SET status='expired' WHERE id='00000000-0000-0000-0000-000000610101';
SELECT throws_ok(pg_catalog.format('SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,%L,1,%L::jsonb,%L::jsonb)',(SELECT payload->>'analysis_id' FROM worker_claims WHERE label='worker-a'),'worker-a','{}','[]'), 'P0002', NULL::text, 'Package 2 cancellation still prevents worker completion');

CREATE TEMP TABLE structural_jobs AS
SELECT number,
       pg_catalog.gen_random_uuid() AS submission_id,
       pg_catalog.gen_random_uuid() AS file_id,
       pg_catalog.gen_random_uuid() AS analysis_id
FROM pg_catalog.generate_series(1,100) AS series(number);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,configuration_locked_at)
SELECT submission_id,'00000000-0000-0000-0000-000000610001','00000000-0000-0000-0000-000000610002','book_binding','registered','draft',pg_catalog.now(),NULL FROM structural_jobs;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,'registered',pg_catalog.format('structural-%s.pdf',number),'application/pdf','pdf',1000,'order-files',pg_catalog.format('test/061/structural/%s',number),1,'valid' FROM structural_jobs;
INSERT INTO public.file_analyses(id,file_id,service_code,status)
SELECT analysis_id,file_id,'book_binding','queued' FROM structural_jobs;
SELECT is((SELECT count(*) FROM public.file_analyses AS analysis_record JOIN structural_jobs AS job ON job.analysis_id=analysis_record.id WHERE analysis_record.status='queued'),100::bigint,'one hundred jobs coexist durably as authoritative queued rows');
UPDATE public.order_submissions AS submission_record SET status='expired' FROM structural_jobs AS job WHERE submission_record.id=job.submission_id AND job.number<=10;
SELECT is((SELECT count(*) FROM public.file_analyses AS analysis_record JOIN structural_jobs AS job ON job.analysis_id=analysis_record.id JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id WHERE analysis_record.status='queued' AND submission_record.status='draft'),90::bigint,'cancellation removes queued jobs from the eligible durable set without deleting queue history');

SELECT * FROM finish();
ROLLBACK;
