BEGIN;
SELECT plan(53);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_analysis_owner'
  ),
  'dedicated file-analysis owner exists'
);
SELECT has_function(
  'public',
  'get_registered_customer_canonical_analysis_artifact',
  ARRAY['uuid'],
  'shared canonical analysis resolver exists with the approved signature'
);
SELECT ok(
  (SELECT prosecdef FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure),
  'resolver is SECURITY DEFINER'
);
SELECT is(
  (SELECT provolatile FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure),
  's'::"char",
  'resolver is STABLE'
);
SELECT is(
  (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure),
  'swiftpress_file_analysis_owner',
  'resolver uses the dedicated file-analysis owner'
);
SELECT is(
  (SELECT proconfig FROM pg_catalog.pg_proc
   WHERE oid = 'public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure),
  ARRAY['search_path=pg_catalog']::text[],
  'resolver has the exact safe search path'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(function_record.proacl, pg_catalog.acldefault('f', function_record.proowner))
    ) AS privilege_record
    WHERE function_record.oid =
      'public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute the resolver'
);
SELECT ok(
  NOT has_function_privilege(
    'anon',
    'public.get_registered_customer_canonical_analysis_artifact(uuid)',
    'EXECUTE'
  ),
  'anon cannot execute the resolver'
);
SELECT ok(
  NOT has_function_privilege(
    'authenticated',
    'public.get_registered_customer_canonical_analysis_artifact(uuid)',
    'EXECUTE'
  ),
  'authenticated cannot execute the resolver'
);
SELECT ok(
  has_function_privilege(
    'service_role',
    'public.get_registered_customer_canonical_analysis_artifact(uuid)',
    'EXECUTE'
  ),
  'service_role can execute the resolver'
);

SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','id','SELECT'),'AFA owner can read required order_files.id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','submission_id','SELECT'),'AFA owner can read required order_files.submission_id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','extension','SELECT'),'AFA owner can read required order_files.extension');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','mime_type','SELECT'),'AFA owner can read required order_files.mime_type');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','validation_status','SELECT'),'AFA owner can read required order_files.validation_status');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','canonical_sha256_hex','SELECT'),'AFA owner can read required order_files.canonical_sha256_hex');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','page_count','SELECT'),'AFA owner can read required order_files.page_count');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','order_id','SELECT'),'AFA owner can read required order_files.order_id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','deleted_at','SELECT'),'AFA owner can read required order_files.deleted_at');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','sha256_hex','SELECT'),'AFA owner can read required order_files.sha256_hex');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','original_bucket','SELECT'),'AFA owner can read required order_files.original_bucket');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','original_object_path','SELECT'),'AFA owner can read required order_files.original_object_path');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','preview_bucket','SELECT'),'AFA owner can read required order_files.preview_bucket');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','preview_object_path','SELECT'),'AFA owner can read required order_files.preview_object_path');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_files','preview_generated_at','SELECT'),'AFA owner can read required order_files.preview_generated_at');
SELECT ok(
  NOT has_table_privilege('swiftpress_file_analysis_owner','public.order_files','SELECT'),
  'AFA owner has no broad order_files SELECT'
);
SELECT ok(
  NOT has_table_privilege('service_role','public.order_files','SELECT'),
  'service_role has no direct broad order_files SELECT'
);
SELECT ok(
  NOT has_table_privilege('authenticated','public.order_files','SELECT'),
  'authenticated has no direct order_files SELECT'
);
SELECT ok(
  NOT has_table_privilege('anon','public.order_files','SELECT'),
  'anon has no direct order_files SELECT'
);
SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class AS table_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(table_record.relacl, pg_catalog.acldefault('r', table_record.relowner))
    ) AS privilege_record
    WHERE table_record.oid = 'public.order_files'::regclass
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'SELECT'
  ),
  'PUBLIC has no direct order_files SELECT'
);

SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.file_analyses','id','SELECT'),'AFA owner can read required file_analyses.id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.file_analyses','file_id','SELECT'),'AFA owner can read required file_analyses.file_id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.file_analyses','status','SELECT'),'AFA owner can read required file_analyses.status');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.file_analyses','service_code','SELECT'),'AFA owner can read required file_analyses.service_code');
SELECT ok(
  NOT has_table_privilege('swiftpress_file_analysis_owner','public.file_analyses','SELECT'),
  'AFA owner has no broad file_analyses SELECT'
);
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_submissions','id','SELECT'),'AFA owner can read required order_submissions.id');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_submissions','status','SELECT'),'AFA owner can read required order_submissions.status');
SELECT ok(has_column_privilege('swiftpress_file_analysis_owner','public.order_submissions','configuration_locked_at','SELECT'),'AFA owner can read required order_submissions.configuration_locked_at');
SELECT ok(
  NOT has_table_privilege('swiftpress_file_analysis_owner','public.order_submissions','SELECT'),
  'AFA owner has no broad order_submissions SELECT'
);

SELECT ok((SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid='public.file_analyses'::regclass),'file_analyses RLS remains enabled');
SELECT ok((SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid='public.order_files'::regclass),'order_files RLS remains enabled');
SELECT ok((SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid='public.order_submissions'::regclass),'order_submissions RLS remains enabled');
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_policy
    WHERE polrelid='public.file_analyses'::regclass
      AND polname='file_analyses_file_analysis_owner_select'
  ),
  'file_analyses retains its narrow AFA-owner SELECT policy'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_policy
    WHERE polrelid='public.order_files'::regclass
      AND polname='order_files_file_analysis_owner_select'
  ),
  'order_files retains its narrow AFA-owner SELECT policy'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_catalog.pg_policy
    WHERE polrelid='public.order_submissions'::regclass
      AND polname='order_submissions_file_analysis_owner_select'
  ),
  'order_submissions retains its narrow AFA-owner SELECT policy'
);

INSERT INTO public.branches (id,name,address,is_active) VALUES
  ('00000000-0000-0000-0000-000000580001','Canonical Analysis Branch 058','Canonical Analysis Address 058',true);
INSERT INTO auth.users (
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES
  ('00000000-0000-0000-0000-000000580011','authenticated','authenticated','canonical-analysis-058@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles (id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-0000-0000-000000580011','Canonical Analysis Customer 058','customer',NULL,true);

INSERT INTO public.order_submissions (
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  book_title_line_count,book_name_count,subtotal_amount,finishing_amount,
  addon_amount,total_amount,branch_locked_at
) VALUES
  ('00000000-0000-0000-0000-000000580101','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','book_binding','registered','draft','short',1,2,1,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580102','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','book_binding','registered','draft','short',1,2,1,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580103','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','bw_print','registered','draft','short',1,0,0,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580104','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','bw_print','registered','draft','short',1,0,0,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580105','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','colored_print','registered','draft','short',1,0,0,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580106','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','photo_print','registered','draft','short',1,0,0,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000580107','00000000-0000-0000-0000-000000580001','00000000-0000-0000-0000-000000580011','tarpaulin_printing','registered','draft','short',1,0,0,0,0,0,0,now());

INSERT INTO public.order_files (
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,
  original_object_path,preview_bucket,preview_object_path,preview_generated_at,
  page_count,validation_status
) VALUES
  ('00000000-0000-0000-0000-000000580201','00000000-0000-0000-0000-000000580101',1,'registered','valid-058.docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document','docx',4096,repeat('a',64),repeat('b',64),'order-files','test/058/valid.docx','order-files','validation-previews/test/058/valid.pdf',now(),7,'valid'),
  ('00000000-0000-0000-0000-000000580202','00000000-0000-0000-0000-000000580102',1,'registered','missing-timestamp-058.docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document','docx',4096,repeat('c',64),repeat('d',64),'order-files','test/058/missing.docx','order-files','validation-previews/test/058/missing.pdf',NULL,5,'valid'),
  ('00000000-0000-0000-0000-000000580203','00000000-0000-0000-0000-000000580103',1,'registered','valid-058.pdf','application/pdf','pdf',2048,repeat('e',64),repeat('e',64),'order-files','test/058/valid.pdf',NULL,NULL,NULL,4,'valid'),
  ('00000000-0000-0000-0000-000000580204','00000000-0000-0000-0000-000000580104',1,'registered','mismatch-058.pdf','application/pdf','pdf',2048,repeat('f',64),repeat('0',64),'order-files','test/058/mismatch.pdf',NULL,NULL,NULL,3,'valid'),
  ('00000000-0000-0000-0000-000000580205','00000000-0000-0000-0000-000000580105',1,'registered','colored-058.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files','test/058/colored.pdf',NULL,NULL,NULL,2,'valid'),
  ('00000000-0000-0000-0000-000000580206','00000000-0000-0000-0000-000000580106',1,'registered','photo-058.pdf','application/pdf','pdf',2048,repeat('2',64),repeat('2',64),'order-files','test/058/photo.pdf',NULL,NULL,NULL,2,'valid'),
  ('00000000-0000-0000-0000-000000580207','00000000-0000-0000-0000-000000580107',1,'registered','tarpaulin-058.pdf','application/pdf','pdf',2048,repeat('3',64),repeat('3',64),'order-files','test/058/tarpaulin.pdf',NULL,NULL,NULL,2,'valid');

INSERT INTO public.file_analyses (id,file_id,service_code,status,engine_version,started_at) VALUES
  ('00000000-0000-0000-0000-000000580301','00000000-0000-0000-0000-000000580201','book_binding','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580302','00000000-0000-0000-0000-000000580202','book_binding','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580303','00000000-0000-0000-0000-000000580203','bw_print','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580304','00000000-0000-0000-0000-000000580204','bw_print','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580305','00000000-0000-0000-0000-000000580205','colored_print','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580306','00000000-0000-0000-0000-000000580206','photo_print','processing','canonical-engine-058',now()),
  ('00000000-0000-0000-0000-000000580307','00000000-0000-0000-0000-000000580207','tarpaulin_printing','processing','canonical-engine-058',now());

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;

SELECT is(
  public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580301'),
  pg_catalog.jsonb_build_object(
    'file_id','00000000-0000-0000-0000-000000580201',
    'extension','docx',
    'canonical_bucket','order-files',
    'canonical_object_path','validation-previews/test/058/valid.pdf',
    'canonical_mime_type','application/pdf',
    'canonical_sha256_hex',repeat('b',64),
    'canonical_page_count',7
  ),
  'valid DOCX resolves exactly to generated canonical PDF metadata'
);
SELECT throws_ok(
  $$SELECT public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580302')$$,
  'P0002','SwiftPress canonical analysis artifact is unavailable',
  'DOCX without preview_generated_at fails closed'
);
SELECT is(
  public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580303'),
  pg_catalog.jsonb_build_object(
    'file_id','00000000-0000-0000-0000-000000580203',
    'extension','pdf',
    'canonical_bucket','order-files',
    'canonical_object_path','test/058/valid.pdf',
    'canonical_mime_type','application/pdf',
    'canonical_sha256_hex',repeat('e',64),
    'canonical_page_count',4
  ),
  'valid direct PDF resolves exactly to original uploaded PDF metadata'
);
SELECT throws_ok(
  $$SELECT public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580304')$$,
  'P0002','SwiftPress canonical analysis artifact is unavailable',
  'direct PDF with mismatched canonical and original hashes fails closed'
);
SELECT lives_ok(
  $$SELECT public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580305')$$,
  'colored_print remains eligible through the shared resolver'
);
SELECT throws_ok(
  $$SELECT public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580306')$$,
  'P0002','SwiftPress canonical analysis artifact is unavailable',
  'photo_print remains outside AFA eligibility'
);
SELECT throws_ok(
  $$SELECT public.get_registered_customer_canonical_analysis_artifact('00000000-0000-0000-0000-000000580307')$$,
  'P0002','SwiftPress canonical analysis artifact is unavailable',
  'tarpaulin_printing remains outside AFA eligibility'
);
SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema='public' AND table_type='BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT * FROM finish();
ROLLBACK;
