BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT extensions.plan(65);

-- Rollback-only synthetic Guest fixture, consistent with Tests 172/203.
INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000205001','Guest overview 205','QA',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
VALUES
('00000000-0000-4000-8000-000000205002','00000000-0000-4000-8000-000000205001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes'),
('00000000-0000-4000-8000-000000205012','00000000-0000-4000-8000-000000205001',extensions.crypt(repeat('d',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,expires_at,status,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000205003','00000000-0000-4000-8000-000000205001','00000000-0000-4000-8000-000000205002','bw_print','walk_in',clock_timestamp()+interval '30 minutes','draft',clock_timestamp());

SELECT extensions.ok(to_regprocedure('public.get_guest_analysis_overview(uuid,text,uuid)') IS NOT NULL,'exact overview signature exists');
SELECT extensions.is((SELECT prorettype::regtype::text FROM pg_proc WHERE oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure),'jsonb','returns jsonb');
SELECT extensions.ok((SELECT prosecdef FROM pg_proc WHERE oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure),'SECURITY DEFINER');
SELECT extensions.is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure),'s','STABLE');
SELECT extensions.ok((SELECT proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure),'fixed pg_catalog search path');
SELECT extensions.is((SELECT pg_get_userbyid(proowner)::text FROM pg_proc WHERE oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure),'swiftpress_file_analysis_owner','dedicated analysis owner');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl WHERE p.oid='public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),'PUBLIC cannot execute');
SELECT extensions.ok(NOT has_function_privilege('anon','public.get_guest_analysis_overview(uuid,text,uuid)','EXECUTE'),'anon cannot execute');
SELECT extensions.ok(NOT has_function_privilege('authenticated','public.get_guest_analysis_overview(uuid,text,uuid)','EXECUTE'),'authenticated cannot execute');
SELECT extensions.ok(has_function_privilege('service_role','public.get_guest_analysis_overview(uuid,text,uuid)','EXECUTE'),'service_role can execute');
SELECT extensions.ok((SELECT NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreatedb AND NOT rolcreaterole FROM pg_roles WHERE rolname='swiftpress_file_analysis_owner'),'owner retains restrictive attributes');
SELECT extensions.ok(NOT has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE'),'temporary schema CREATE removed');
SELECT extensions.ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND roleid='swiftpress_file_analysis_owner'::regrole AND (inherit_option OR set_option)),'temporary SET membership removed');
SELECT extensions.ok(pg_get_functiondef('public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure) !~* 'file_page_analyses','performance invariant no page-table reference');
SELECT extensions.ok(pg_get_functiondef('public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure) !~* 'get_guest_file_analysis_results','performance invariant no generic reader call');
SELECT extensions.ok(pg_get_functiondef('public.get_guest_analysis_overview(uuid,text,uuid)'::regprocedure) ~ 'validate_guest_access_token','existing credential boundary retained');
SET LOCAL ROLE service_role;
SELECT extensions.lives_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'correct Guest reads eligible submission');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'submission_id','00000000-0000-4000-8000-000000205003','submission bound');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'service_code','bw_print','service bound');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','idle','zero files idle');
SELECT extensions.is(jsonb_array_length((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->'files'),0,'empty files array');
SELECT extensions.is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')) k),ARRAY['files','service_code','state','submission_id'],'exact top-level keys');
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('f',64),'00000000-0000-4000-8000-000000205003')$$,'28000',NULL,'wrong token');
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205012',repeat('d',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'wrong Guest foreign submission indistinguishable');
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205099')$$,'P0002',NULL,'missing submission same unavailable error');
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),NULL)$$,'22004',NULL,'NULL submission identifier');
RESET ROLE;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES
('00000000-0000-4000-8000-000000205006','00000000-0000-4000-8000-000000205003',2,'walk_in_temporary','second205.pdf','application/pdf','pdf',1000,repeat('b',64),repeat('b',64),'order-files','walk-in/private205/2',2,'valid'),
('00000000-0000-4000-8000-000000205004','00000000-0000-4000-8000-000000205003',1,'walk_in_temporary','first205.pdf','application/pdf','pdf',1000,repeat('c',64),repeat('c',64),'order-files','walk-in/private205/1',2,'valid');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','idle','files without analysis idle');
SELECT extensions.ok((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>'{files,0,analysis}'='null'::jsonb,'missing analysis remains null');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>>'{files,0,file_id}','00000000-0000-4000-8000-000000205004','first file ordered by sequence');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>>'{files,1,file_id}','00000000-0000-4000-8000-000000205006','second file ordered by sequence');
SELECT extensions.is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>'{files,0}') k),ARRAY['analysis','file_id','file_sequence','original_file_name','validation_status'],'exact file keys');
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>>'{files,0,original_file_name}','first205.pdf','original filename preserved');
RESET ROLE;
INSERT INTO public.file_analyses(id,file_id,service_code,status)
VALUES('00000000-0000-4000-8000-000000205005','00000000-0000-4000-8000-000000205004','bw_print','queued');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','queued','one queued plus missing analysis queued');
SELECT extensions.is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>'{files,0,analysis}') k),ARRAY['status','total_pages'],'exact analysis keys');
SELECT extensions.ok((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>'{files,0,analysis,total_pages}'='null'::jsonb,'queued total_pages null');
RESET ROLE;
UPDATE public.file_analyses SET status='processing',started_at=clock_timestamp() WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','processing','processing plus missing analysis');
RESET ROLE;
UPDATE public.file_analyses SET status='completed',total_pages=2,engine_version='synthetic-test205',completed_at=clock_timestamp() WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','idle','completed plus missing analysis is not completed');
RESET ROLE;
UPDATE public.file_analyses SET status='processing',total_pages=NULL WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
RESET ROLE;
INSERT INTO public.file_analyses(id,file_id,service_code,status) VALUES('00000000-0000-4000-8000-000000205007','00000000-0000-4000-8000-000000205006','bw_print','queued');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','processing','processing wins over queued');
RESET ROLE;
UPDATE public.file_analyses SET status='completed',total_pages=2,engine_version='synthetic-test205',completed_at=clock_timestamp(),summary='{"private_marker":"never-expose205"}',error_message='never-expose205' WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','queued','completed plus queued remains queued');
SELECT extensions.is(((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))#>>'{files,0,analysis,total_pages}')::integer,2,'completed total_pages preserved');
RESET ROLE;
UPDATE public.file_analyses SET status='completed',total_pages=2,engine_version='synthetic-test205',completed_at=clock_timestamp() WHERE file_id='00000000-0000-4000-8000-000000205006';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','completed','all completed');
SELECT extensions.ok((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))::text !~ 'pages":\s*\[|page_number|coverage|tier|logo|visual|summary|engine_version|error_message|storage|object_path|bucket|access_token|token_hash|private205|never-expose205','no page values paths secrets or private analysis fields');
RESET ROLE;
UPDATE public.file_analyses SET status='failed',total_pages=NULL,error_code='synthetic_failure' WHERE file_id='00000000-0000-4000-8000-000000205006';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','failed','any failed wins over completed');
RESET ROLE;
UPDATE public.file_analyses SET status='processing',total_pages=NULL WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','failed','failed wins over processing');
RESET ROLE;
UPDATE public.file_analyses SET status='queued' WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','failed','failed wins over queued');
RESET ROLE;
UPDATE public.file_analyses SET service_code='colored_print' WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000','SwiftPress persisted AFA results are inconsistent','analysis service mismatch fails closed');
RESET ROLE;
UPDATE public.file_analyses SET service_code='bw_print' WHERE file_id='00000000-0000-4000-8000-000000205004'; UPDATE public.order_files SET validation_status='pending' WHERE id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'analysis on pending file fails closed');
RESET ROLE;
UPDATE public.order_files SET validation_status='invalid' WHERE id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'analysis on invalid file fails closed');
RESET ROLE;
UPDATE public.order_files SET validation_status='valid' WHERE id='00000000-0000-4000-8000-000000205004'; UPDATE public.file_analyses SET status='completed',total_pages=NULL WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'completed without total_pages fails closed');
RESET ROLE;
UPDATE public.file_analyses SET status='queued',total_pages=2 WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'queued with completed total_pages fails closed');
RESET ROLE;
UPDATE public.file_analyses SET status='processing' WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'processing with completed total_pages fails closed');
RESET ROLE;
UPDATE public.file_analyses SET status='failed',error_code='synthetic_failure' WHERE file_id='00000000-0000-4000-8000-000000205004';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'failed with completed total_pages fails closed');
RESET ROLE;
UPDATE public.file_analyses SET status='completed',total_pages=2 WHERE file_id IN ('00000000-0000-4000-8000-000000205004','00000000-0000-4000-8000-000000205006');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','completed','overview deliberately independent of absent detailed pages');
SELECT extensions.throws_ok($$SELECT public.get_guest_bw_print_analysis_results('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'55000',NULL,'detailed reader still rejects missing pages');
RESET ROLE;
UPDATE public.order_files SET deleted_at=clock_timestamp(),deletion_reason='synthetic Test 205 removal' WHERE id='00000000-0000-4000-8000-000000205006';
SET LOCAL ROLE service_role;
SELECT extensions.is(jsonb_array_length((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->'files'),1,'deleted files excluded');
RESET ROLE;
UPDATE public.order_files SET deleted_at=NULL,deletion_reason=NULL WHERE id='00000000-0000-4000-8000-000000205006'; UPDATE public.order_submissions SET service_code='colored_print' WHERE id='00000000-0000-4000-8000-000000205003'; UPDATE public.file_analyses SET service_code='colored_print' WHERE file_id IN ('00000000-0000-4000-8000-000000205004','00000000-0000-4000-8000-000000205006');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'service_code','colored_print','Colored supported without page projection');
RESET ROLE;
UPDATE public.order_submissions SET service_code='book_binding' WHERE id='00000000-0000-4000-8000-000000205003'; UPDATE public.file_analyses SET service_code='book_binding' WHERE file_id IN ('00000000-0000-4000-8000-000000205004','00000000-0000-4000-8000-000000205006');
SET LOCAL ROLE service_role;
SELECT extensions.is((public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003'))->>'state','completed','Book Binding supported without page projection');
RESET ROLE;
UPDATE public.order_submissions SET service_code='photo_print' WHERE id='00000000-0000-4000-8000-000000205003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'unsupported service unavailable');
RESET ROLE;
-- Establish both active PDFs through canonical_10_enrich_artifact_snapshot while
-- still unlocked; production computes the bucket + zero byte + path identities.
UPDATE public.order_submissions
SET service_code='bw_print', calculation_snapshot=pg_catalog.jsonb_build_object(
  'files', (
    SELECT pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('file_id',file_record.id)
      ORDER BY file_record.file_sequence
    )
    FROM public.order_files AS file_record
    WHERE file_record.submission_id='00000000-0000-4000-8000-000000205003'
      AND file_record.deleted_at IS NULL
  )
)
WHERE id='00000000-0000-4000-8000-000000205003'
  AND configuration_locked_at IS NULL;
UPDATE public.order_submissions SET configuration_locked_at=clock_timestamp() WHERE id='00000000-0000-4000-8000-000000205003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'locked configuration unavailable');
RESET ROLE;
UPDATE public.order_submissions SET configuration_locked_at=NULL,branch_locked_at=NULL WHERE id='00000000-0000-4000-8000-000000205003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'branch lock required');
RESET ROLE;
UPDATE public.order_submissions SET branch_locked_at=clock_timestamp(),expires_at=clock_timestamp()-interval '1 second' WHERE id='00000000-0000-4000-8000-000000205003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'expired submission unavailable');
RESET ROLE;
UPDATE public.order_submissions SET expires_at=clock_timestamp()+interval '30 minutes',status='expired' WHERE id='00000000-0000-4000-8000-000000205003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'P0002',NULL,'nondraft submission unavailable');
RESET ROLE;
-- Isolate expired credentials with deterministic, constraint-valid timestamp ordering.
WITH fixture_clock AS MATERIALIZED (
  SELECT clock_timestamp() AS observed_at
)
INSERT INTO public.guest_sessions(
  id,branch_id,access_token_hash,status,created_at,submission_expires_at,updated_at
)
SELECT '00000000-0000-4000-8000-000000205022',
       '00000000-0000-4000-8000-000000205001',
       extensions.crypt(repeat('e',64),extensions.gen_salt('bf',4)),
       'open',observed_at-interval '10 minutes',observed_at-interval '5 minutes',observed_at
FROM fixture_clock;
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205022',repeat('e',64),'00000000-0000-4000-8000-000000205003')$$,'28000',NULL,'expired credentials remain credential failure');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'42501',NULL,'anon execution denied at boundary');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok($$SELECT public.get_guest_analysis_overview('00000000-0000-4000-8000-000000205002',repeat('a',64),'00000000-0000-4000-8000-000000205003')$$,'42501',NULL,'authenticated execution denied at boundary');
RESET ROLE;
SELECT * FROM extensions.finish();
ROLLBACK;
