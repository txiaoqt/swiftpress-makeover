BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT extensions.plan(8);

INSERT INTO public.branches(id,name,address,is_active)
VALUES('00000000-0000-4000-8000-000000173001','Guest Book 173','QA',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000173001';
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
VALUES
 ('00000000-0000-4000-8000-000000173002','00000000-0000-4000-8000-000000173001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes'),
 ('00000000-0000-4000-8000-000000173006','00000000-0000-4000-8000-000000173001',extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),'open',clock_timestamp()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,expires_at,status,branch_locked_at,configuration_locked_at,quantity,paper_size,book_title_line_count,book_name_count)
VALUES('00000000-0000-4000-8000-000000173003','00000000-0000-4000-8000-000000173001','00000000-0000-4000-8000-000000173002','book_binding','walk_in',clock_timestamp()+interval '30 minutes','draft',clock_timestamp(),NULL,1,NULL,0,0);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000173004','00000000-0000-4000-8000-000000173003',1,'walk_in_temporary','Book-523-173.pdf','application/pdf','pdf',523000,repeat('b',64),repeat('b',64),'order-files','walk-in/173/1',523,'valid');
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000173005','00000000-0000-4000-8000-000000173004','book_binding','completed','swiftpress-afa-v1',523,'{"processor":"book_binding","page_count":523}',clock_timestamp()-interval '10 seconds',clock_timestamp());

SELECT extensions.ok(
  has_function_privilege('service_role','public.get_guest_book_binding_configuration(uuid,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.get_guest_book_binding_configuration(uuid,text,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.get_guest_book_binding_configuration(uuid,text,uuid)','EXECUTE'),
  'Book Binding Guest wrapper retains service-role-only execution'
);
SET LOCAL ROLE service_role;
SELECT extensions.lives_ok($$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173002',repeat('a',64),'00000000-0000-4000-8000-000000173003')$$,'actual Guest wrapper accepts the valid 523-page state');
SELECT pg_catalog.set_config('swiftpress.test173.result',public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173002',repeat('a',64),'00000000-0000-4000-8000-000000173003')::text,true);
RESET ROLE;
SELECT extensions.ok(current_setting('swiftpress.test173.result')::jsonb=jsonb_build_object('submission_id','00000000-0000-4000-8000-000000173003','service_code','book_binding','paper_size',NULL,'quantity',1,'book_title_line_count',0,'book_name_count',0),'wrapper preserves the exact nullable/default configuration contract');

GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT extensions.ok(
  (SELECT count(*)=1 FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000173003')
  AND (SELECT count(*)=1 FROM public.order_files WHERE submission_id='00000000-0000-4000-8000-000000173003')
  AND (SELECT count(*)=1 FROM public.file_analyses WHERE file_id='00000000-0000-4000-8000-000000173004'),
  'engine owner RLS exposes the eligible submission, file, and analysis'
);
RESET ROLE;

UPDATE public.guest_sessions
SET created_at=clock_timestamp()-interval '2 minutes',
    submission_expires_at=clock_timestamp()-interval '1 minute'
WHERE id='00000000-0000-4000-8000-000000173002';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173002',repeat('a',64),'00000000-0000-4000-8000-000000173003')$$,'28000','SwiftPress Guest credentials are invalid or expired','expired Guest session fails closed');
RESET ROLE;
UPDATE public.guest_sessions SET submission_expires_at=clock_timestamp()+interval '30 minutes' WHERE id='00000000-0000-4000-8000-000000173002';

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173006',repeat('c',64),'00000000-0000-4000-8000-000000173003')$$,'P0002','SwiftPress Book Binding configuration is unavailable','mismatched Guest session fails closed');
RESET ROLE;

DELETE FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000173005';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173002',repeat('a',64),'00000000-0000-4000-8000-000000173003')$$,'55000','SwiftPress Book Binding analysis is incomplete','incomplete analysis fails closed');
RESET ROLE;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-4000-8000-000000173005','00000000-0000-4000-8000-000000173004','book_binding','completed','swiftpress-afa-v1',522,'{"processor":"book_binding","page_count":522}',clock_timestamp()-interval '10 seconds',clock_timestamp());
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok($$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000173002',repeat('a',64),'00000000-0000-4000-8000-000000173003')$$,'55000','SwiftPress Book Binding analysis is incomplete','analysis/file page-count mismatch fails closed');
RESET ROLE;

SELECT * FROM extensions.finish();
ROLLBACK;
