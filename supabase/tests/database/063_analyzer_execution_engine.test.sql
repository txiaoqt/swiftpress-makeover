BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema='public' AND table_type='BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);
SELECT columns_are(
  'public',
  'file_analyses',
  ARRAY['id','file_id','service_code','status','engine_version','total_pages','summary','error_code','error_message','started_at','completed_at','created_at','updated_at','worker_id','lease_expires_at','attempt_count'],
  'execution lanes reuse the Package 3 file_analyses authority without columns'
);
SELECT has_function(
  'public',
  'claim_next_registered_customer_file_analysis_lane',
  ARRAY['text','text','text','integer','integer','integer','integer'],
  'lane-aware atomic claim RPC exists'
);
SELECT ok(
  has_column_privilege(
    'swiftpress_file_analysis_owner',
    'public.order_files',
    'size_bytes',
    'SELECT'
  ),
  'analysis owner receives only the validated byte-size input required by classification'
);
SELECT ok(
  (SELECT pg_get_userbyid(proowner)='swiftpress_file_analysis_owner'
          AND prosecdef
          AND 'search_path=pg_catalog'=ANY(COALESCE(proconfig,ARRAY[]::text[]))
   FROM pg_proc
   WHERE oid='public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure),
  'lane claim uses the isolated owner, SECURITY DEFINER, and hardened search_path'
);
SELECT ok(
  has_function_privilege(
    'service_role',
    'public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)',
    'EXECUTE'
  ),
  'service_role can execute the lane claim'
);
SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)',
    'EXECUTE'
  )
  AND NOT has_function_privilege(
    'authenticated',
    'public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)',
    'EXECUTE'
  ),
  'browser roles cannot execute the lane claim'
);
SELECT is(
  (SELECT count(*)
   FROM pg_proc AS function_record
   CROSS JOIN LATERAL aclexplode(
     COALESCE(function_record.proacl,acldefault('f',function_record.proowner))
   ) AS acl
   WHERE function_record.oid='public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure
     AND acl.grantee=0
     AND acl.privilege_type='EXECUTE'),
  0::bigint,
  'PUBLIC has no lane-claim execution grant'
);
SELECT is(
  (SELECT count(*) FROM pg_auth_members
   WHERE (roleid='swiftpress_file_analysis_owner'::regrole
       OR member='swiftpress_file_analysis_owner'::regrole)
     AND (inherit_option OR set_option)),
  0::bigint,
  'temporary protected-owner membership is fully removed'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%p_workload_class NOT IN (''interactive'', ''general'')%',
  'claim accepts only the two process-isolated workload lanes'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%file_record.page_count <= p_interactive_max_pages%'
  AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%file_record.size_bytes <= p_interactive_max_bytes%'
  AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%p_workload_class = ''interactive''%'
  AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    NOT LIKE '%OR analysis_record.service_code = ''book_binding''%',
  'interactive classification uses validated immutable page and byte metadata'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%p_workload_class = ''general''%'
  AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%ORDER BY analysis_record.created_at, analysis_record.id%',
  'general capacity can claim every eligible service in deterministic queue-age order'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%active_file.submission_id = file_record.submission_id%',
  'a submission with active analysis cannot monopolize another worker'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%FOR UPDATE OF analysis_record, submission_record SKIP LOCKED%',
  'lane claim remains one atomic unique-claim boundary'
);
SELECT ok(
  pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%submission_record.status = ''draft''%'
  AND pg_get_functiondef('public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)
    LIKE '%submission_record.configuration_locked_at IS NULL%',
  'Package 2 canceled and Proceed-locked submissions remain ineligible'
);
SELECT throws_ok(
  $$SELECT public.claim_next_registered_customer_file_analysis_lane(
       'test-worker','test-engine','identity-priority',120,3,10,10485760
     )$$,
  '22023',
  NULL::text,
  'customer identity cannot be used as a workload lane'
);

INSERT INTO public.branches(id,name,address,is_active)
VALUES ('00000000-0000-0000-0000-000000630001','Execution Engine Branch 063','Test Address 063',true);
INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES (
  '00000000-0000-0000-0000-000000630011','authenticated','authenticated',
  'execution-engine-063@example.invalid','',now(),'{}','{}',now(),now()
);
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES ('00000000-0000-0000-0000-000000630011','Execution Engine Customer 063','customer',true);
INSERT INTO public.order_submissions(
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000630101',
  '00000000-0000-0000-0000-000000630001',
  '00000000-0000-0000-0000-000000630011',
  'colored_print','registered','draft','a4',1,0,0,0,0,now()
);
INSERT INTO public.order_files(
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,
  original_object_path,page_count,validation_status
) VALUES (
  '00000000-0000-0000-0000-000000630201',
  '00000000-0000-0000-0000-000000630101',1,'registered','heavy-063.pdf',
  'application/pdf','pdf',59509898,repeat('a',64),repeat('a',64),
  'order-files','test/063/heavy.pdf',24,'valid'
);
INSERT INTO public.file_analyses(
  id,file_id,service_code,status,engine_version,started_at,worker_id,
  lease_expires_at,attempt_count
) VALUES (
  '00000000-0000-0000-0000-000000630301',
  '00000000-0000-0000-0000-000000630201','colored_print','processing',
  'test-engine',now()-interval '3 minutes','dead-general-worker',
  now()-interval '1 second',1
);

CREATE TEMP TABLE recovery_063 AS
SELECT public.recover_stale_registered_customer_file_analyses(3,25) AS result;
SELECT is(
  (SELECT result->>'requeued' FROM recovery_063),
  '1',
  'genuinely expired heavy work remains recoverable'
);
SELECT is(
  public.claim_next_registered_customer_file_analysis_lane(
    'interactive-063','test-engine','interactive',120,3,10,10485760
  ),
  NULL::jsonb,
  'interactive capacity cannot claim a recovered heavy analysis'
);
CREATE TEMP TABLE general_claim_063 AS
SELECT public.claim_next_registered_customer_file_analysis_lane(
  'general-063','test-engine','general',120,3,10,10485760
) AS result;
SELECT is(
  (SELECT result->>'analysis_id' FROM general_claim_063),
  '00000000-0000-0000-0000-000000630301',
  'general capacity claims the recovered heavy analysis'
);
SELECT is(
  (SELECT (result->>'attempt_count')::integer FROM general_claim_063),
  2,
  'recovered heavy analysis increments its attempt exactly once'
);

SELECT * FROM finish();
ROLLBACK;
