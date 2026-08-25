BEGIN;
SELECT plan(28);

SELECT has_column('public','order_files','canonical_sha256_hex','canonical PDF fingerprint is durable on order_files');
SELECT col_type_is('public','order_files','canonical_sha256_hex','text','canonical fingerprint uses lowercase SHA-256 text');
SELECT col_is_null('public','order_files','canonical_sha256_hex','historical locked files remain compatible and nullable');
SELECT ok(EXISTS(SELECT 1 FROM pg_constraint WHERE conname='order_files_canonical_sha256_check'),'canonical fingerprint format is constrained');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'canonical contract creates no table 41');

SELECT ok(to_regprocedure('public.get_registered_customer_canonical_artifact_state(uuid)') IS NOT NULL,'validator canonical state RPC exists');
SELECT ok(to_regprocedure('public.record_registered_customer_canonical_artifact(uuid,text,text)') IS NOT NULL,'trusted canonical completion RPC exists');
SELECT ok(to_regprocedure('public.get_registered_customer_canonical_analysis_artifact(uuid)') IS NOT NULL,'shared analyzer canonical resolver RPC exists');
SELECT ok(to_regprocedure('public.can_view_canonical_artifact(uuid)') IS NOT NULL,'opaque viewer authorization RPC exists');
SELECT ok(to_regprocedure('public.get_branch_order_canonical_files(uuid)') IS NOT NULL,'branch-safe canonical file list RPC exists');

SELECT ok(has_function_privilege('service_role','public.record_registered_customer_canonical_artifact(uuid,text,text)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.record_registered_customer_canonical_artifact(uuid,text,text)','EXECUTE'),'only the trusted validator records canonical fingerprints');
SELECT ok(has_function_privilege('service_role','public.get_registered_customer_canonical_analysis_artifact(uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.get_registered_customer_canonical_analysis_artifact(uuid)','EXECUTE'),'canonical object metadata remains server-only');
SELECT ok(has_function_privilege('authenticated','public.can_view_canonical_artifact(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.can_view_canonical_artifact(uuid)','EXECUTE'),'viewer authorization is authenticated and opaque');
SELECT ok(NOT has_column_privilege('authenticated','public.order_files','canonical_sha256_hex','SELECT')
  AND NOT has_column_privilege('authenticated','public.order_files','canonical_sha256_hex','UPDATE'),'browser roles receive no canonical base-table authority');

SELECT is((SELECT count(*) FROM pg_trigger WHERE tgrelid='public.order_submissions'::regclass AND tgname='canonical_10_enrich_artifact_snapshot' AND NOT tgisinternal),1::bigint,'cost snapshots are enriched once with canonical identity');
SELECT is((SELECT count(*) FROM pg_trigger WHERE tgrelid='public.order_submissions'::regclass AND tgname='canonical_20_enforce_artifact_lock' AND NOT tgisinternal),1::bigint,'Proceed has one canonical lock guard');
SELECT is((SELECT count(*) FROM pg_trigger WHERE tgrelid='public.order_files'::regclass AND tgname='prevent_locked_canonical_artifact_mutation' AND NOT tgisinternal),1::bigint,'post-lock canonical substitution is guarded');

SELECT ok(pg_get_functiondef('public.record_registered_customer_canonical_artifact(uuid,text,text)'::regprocedure) LIKE '%extension=''pdf''%canonical_sha256_hex<>v_file.sha256_hex%','direct PDF canonical identity is its uploaded PDF hash');
SELECT ok(pg_get_functiondef('public.record_registered_customer_canonical_artifact(uuid,text,text)'::regprocedure) LIKE '%extension=''docx''%preview_bucket IS NOT NULL%','DOCX canonical identity requires its generated PDF object');
SELECT ok(pg_get_functiondef('public.get_registered_customer_canonical_analysis_artifact(uuid)'::regprocedure) LIKE '%CASE file_record.extension%original_bucket%preview_bucket%','AFA resolves PDF original and DOCX generated PDF through one format rule');
SELECT ok(pg_get_functiondef('public.enrich_canonical_artifact_snapshot()'::regprocedure) LIKE '%canonical_object_identity_sha256%canonical_mime_type%canonical_page_count%','snapshot carries object identity digest, MIME, fingerprint, and page count');
SELECT ok(pg_get_functiondef('public.enforce_canonical_artifact_lock()'::regprocedure) LIKE '%canonical_sha256_hex%canonical_page_count%','Proceed re-proves fingerprint and page count');
SELECT ok(pg_get_functiondef('public.prevent_locked_canonical_artifact_mutation()'::regprocedure) LIKE '%configuration_locked_at IS NOT NULL%order_id IS NOT NULL%','locked and finalized canonical artifacts reject mutation');
SELECT ok(pg_get_functiondef('public.can_view_canonical_artifact(uuid)'::regprocedure) LIKE '%current_user_role()%branch_admin%current_branch_id()%','staff viewer preserves assigned-branch authorization');

INSERT INTO public.branches (id,name,address,is_active) VALUES
  ('00000000-0000-0000-0000-000000560001','Canonical Branch 056','Canonical Address 056',true);

INSERT INTO auth.users (
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES
  ('00000000-0000-0000-0000-000000560011','authenticated','authenticated','canonical-customer-056@example.invalid','',now(),'{}','{}',now(),now());

INSERT INTO public.profiles (id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-0000-0000-000000560011','Canonical Customer 056','customer',NULL,true);

INSERT INTO public.order_submissions (
  id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,
  book_title_line_count,book_name_count,subtotal_amount,finishing_amount,addon_amount,total_amount,branch_locked_at
) VALUES
  ('00000000-0000-0000-0000-000000560101','00000000-0000-0000-0000-000000560001','00000000-0000-0000-0000-000000560011','book_binding','registered','draft','short',1,2,1,0,0,0,0,now()),
  ('00000000-0000-0000-0000-000000560102','00000000-0000-0000-0000-000000560001','00000000-0000-0000-0000-000000560011','book_binding','registered','draft','short',1,2,1,0,0,0,0,now());

INSERT INTO public.order_files (
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,
  size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,
  page_count,validation_status
) VALUES
  ('00000000-0000-0000-0000-000000560201','00000000-0000-0000-0000-000000560101',1,'registered','canonical-056.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/056/canonical',12,'valid'),
  ('00000000-0000-0000-0000-000000560202','00000000-0000-0000-0000-000000560102',1,'registered','tamper-056.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','test/056/tamper-original',12,'valid');

INSERT INTO public.file_analyses (
  id,file_id,service_code,status,engine_version,total_pages,started_at,completed_at
) VALUES
  ('00000000-0000-0000-0000-000000560301','00000000-0000-0000-0000-000000560201','book_binding','completed','canonical-engine-056',12,now(),now()),
  ('00000000-0000-0000-0000-000000560302','00000000-0000-0000-0000-000000560202','book_binding','completed','canonical-engine-056',12,now(),now());

SELECT set_config('app.settings.jwt_secret',repeat('x',64),true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000560011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;

SELECT lives_ok($$
  SELECT public.calculate_registered_customer_book_binding_cost('00000000-0000-0000-0000-000000560101')
$$,'snapshot enrichment accepts the bytea zero-byte canonical identity separator');

RESET ROLE;
SELECT matches(
  (SELECT calculation_snapshot->'files'->0->>'canonical_object_identity_sha256'
   FROM public.order_submissions WHERE id='00000000-0000-0000-0000-000000560101'),
  '^[0-9a-f]{64}$',
  'snapshot enrichment produces a 64-character canonical object SHA-256 identity'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok($$
  SELECT public.proceed_registered_customer_book_binding_submission('00000000-0000-0000-0000-000000560101')
$$,'Proceed recomputes and accepts the same canonical object identity');

DO $fixture$
BEGIN
  PERFORM public.calculate_registered_customer_book_binding_cost('00000000-0000-0000-0000-000000560102');
END;
$fixture$;

RESET ROLE;
UPDATE public.order_files SET original_object_path='test/056/tamper-substituted'
WHERE id='00000000-0000-0000-0000-000000560202';
SET LOCAL ROLE authenticated;

SELECT throws_ok($$
  SELECT public.proceed_registered_customer_book_binding_submission('00000000-0000-0000-0000-000000560102')
$$,'55000','SwiftPress Proceed canonical artifact identity is inconsistent','Proceed fails closed when canonical object identity is substituted after approval');

SELECT * FROM finish();
ROLLBACK;
