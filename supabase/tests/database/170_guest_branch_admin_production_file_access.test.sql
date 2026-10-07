BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(45);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'production-file bridge creates no application table 41'
);
SELECT extensions.is(
  (SELECT pg_catalog.array_agg(enum_record.enumlabel::text ORDER BY enum_record.enumsortorder)
   FROM pg_catalog.pg_enum AS enum_record
   WHERE enum_record.enumtypid = 'public.storage_scope'::regtype),
  ARRAY['registered', 'walk_in_temporary']::text[],
  'resolver uses only the two established storage origins'
);
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     CASE
       WHEN function_record.oid IN (
         'public.can_view_canonical_artifact(uuid)'::regprocedure,
         'public.can_access_photo_original(uuid,uuid)'::regprocedure
       ) THEN pg_catalog.pg_get_userbyid(function_record.proowner)
              = 'swiftpress_secure_file_authorization_owner'
       ELSE pg_catalog.pg_get_userbyid(function_record.proowner)
              = 'swiftpress_registered_order_owner'
     END
   ) FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.can_view_canonical_artifact(uuid)'::regprocedure,
     'public.get_branch_order_canonical_files(uuid)'::regprocedure,
     'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure,
     'public.can_access_photo_original(uuid,uuid)'::regprocedure,
     'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure
   )),
  'authorization and resolver functions retain separate isolated owners'
);
SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_auth_members AS membership
   JOIN pg_catalog.pg_roles AS granted_role
     ON granted_role.oid = membership.roleid
   JOIN pg_catalog.pg_roles AS member_role
     ON member_role.oid = membership.member
   WHERE granted_role.rolname = 'swiftpress_secure_file_authorization_owner'
     AND member_role.rolname = 'postgres'
     AND (membership.inherit_option OR membership.set_option)),
  0::bigint,
  'postgres cannot inherit or SET ROLE to the authorization owner'
);
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     function_record.prosecdef
     AND function_record.proconfig @> ARRAY['search_path=pg_catalog']
   ) FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.can_view_canonical_artifact(uuid)'::regprocedure,
     'public.get_branch_order_canonical_files(uuid)'::regprocedure,
     'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure,
     'public.can_access_photo_original(uuid,uuid)'::regprocedure,
     'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure
   )),
  'production-file functions remain SECURITY DEFINER with safe search paths'
);
SELECT extensions.ok(
  NOT pg_catalog.has_function_privilege(
    'authenticated',
    'public.get_canonical_artifact_for_secure_viewer(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'authenticated',
    'public.get_photo_original_for_secure_download(uuid,uuid)',
    'EXECUTE'
  )
  AND pg_catalog.has_function_privilege(
    'service_role',
    'public.get_canonical_artifact_for_secure_viewer(uuid)',
    'EXECUTE'
  )
  AND pg_catalog.has_function_privilege(
    'service_role',
    'public.get_photo_original_for_secure_download(uuid,uuid)',
    'EXECUTE'
  ),
  'trusted resolvers remain service-role only'
);
SELECT extensions.ok(
  pg_catalog.has_function_privilege(
    'authenticated', 'public.can_view_canonical_artifact(uuid)', 'EXECUTE'
  )
  AND pg_catalog.has_function_privilege(
    'authenticated', 'public.can_access_photo_original(uuid,uuid)', 'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon', 'public.can_view_canonical_artifact(uuid)', 'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon', 'public.can_access_photo_original(uuid,uuid)', 'EXECUTE'
  ),
  'authorization RPCs remain authenticated-only'
);
SELECT extensions.ok(
  NOT pg_catalog.has_table_privilege('anon', 'public.order_files', 'SELECT')
  AND NOT pg_catalog.has_table_privilege(
    'authenticated', 'public.order_files', 'SELECT'
  ),
  'browser roles receive no direct protected-file table access'
);
SELECT extensions.ok(
  pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure
    ),
    'walk_in_temporary'
  ) > 0
  AND pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.get_canonical_artifact_for_secure_viewer(uuid)'::regprocedure
    ),
    'pricing_snapshot'
  ) > 0,
  'canonical resolver explicitly binds Guest origin to order snapshot identity'
);
SELECT extensions.ok(
  pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure
    ),
    'walk-in/%s/%s/%s'
  ) > 0
  AND pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.get_photo_original_for_secure_download(uuid,uuid)'::regprocedure
    ),
    'registered/%s/%s/%s'
  ) > 0,
  'Photo resolver validates both and only established object-path contracts'
);

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000170001','Production Access Branch 170 A','Address A',true),
 ('00000000-0000-4000-8000-000000170002','Production Access Branch 170 B','Address B',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000170001';

INSERT INTO auth.users(
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
) VALUES
 ('00000000-0000-4000-8000-000000170011','authenticated','authenticated','admin-a-170@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000170012','authenticated','authenticated','admin-b-170@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000170013','authenticated','authenticated','customer-170@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000170014','authenticated','authenticated','unrelated-170@example.invalid','',now(),'{}','{}',now(),now());

INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000170011','Branch Admin A 170','branch_admin','00000000-0000-4000-8000-000000170001',true),
 ('00000000-0000-4000-8000-000000170012','Branch Admin B 170','branch_admin','00000000-0000-4000-8000-000000170002',true),
 ('00000000-0000-4000-8000-000000170013','Customer 170','customer',NULL,true),
 ('00000000-0000-4000-8000-000000170014','Unrelated Customer 170','customer',NULL,true);

INSERT INTO public.guest_sessions(
  id,branch_id,access_token_hash,status,submission_expires_at,
  anchored_at,fallback_expires_at
) VALUES
 ('00000000-0000-4000-8000-000000170021','00000000-0000-4000-8000-000000170001',repeat('1',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170022','00000000-0000-4000-8000-000000170001',repeat('2',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170023','00000000-0000-4000-8000-000000170001',repeat('3',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170024','00000000-0000-4000-8000-000000170001',repeat('4',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170025','00000000-0000-4000-8000-000000170001',repeat('5',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170026','00000000-0000-4000-8000-000000170001',repeat('6',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170027','00000000-0000-4000-8000-000000170001',repeat('7',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170028','00000000-0000-4000-8000-000000170001',repeat('8',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours'),
 ('00000000-0000-4000-8000-000000170029','00000000-0000-4000-8000-000000170001',repeat('9',64),'anchored',now()+interval '72 hours',now(),now()+interval '72 hours');

INSERT INTO public.order_submissions(
  id,branch_id,customer_id,guest_session_id,service_code,order_type,status,
  paper_size,quantity,total_pages,total_amount,subtotal_amount,
  branch_locked_at,configuration_locked_at,expires_at,calculation_snapshot
) VALUES
 ('00000000-0000-4000-8000-000000170101','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170021','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170102','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170022','colored_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170103','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170023','book_binding','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170104','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170024','photo_print','walk_in','payment_pending',NULL,1,NULL,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170105','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170025','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170106','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170026','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170107','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170027','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170108','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170028','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170109','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170029','bw_print','walk_in','payment_pending','a4',1,1,1,1,now(),now(),now()+interval '72 hours','{}'),
 ('00000000-0000-4000-8000-000000170110','00000000-0000-4000-8000-000000170001','00000000-0000-4000-8000-000000170013',NULL,'bw_print','registered','payment_pending','a4',1,1,1,1,now(),now(),NULL,'{}'),
 ('00000000-0000-4000-8000-000000170111','00000000-0000-4000-8000-000000170001','00000000-0000-4000-8000-000000170013',NULL,'photo_print','registered','payment_pending',NULL,1,NULL,1,1,now(),now(),NULL,'{}');

INSERT INTO public.orders(
  id,order_reference,submission_id,branch_id,customer_id,guest_session_id,
  service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,
  total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,
  processing_started_at,ready_at,completed_at
) VALUES
 ('00000000-0000-4000-8000-000000170301','FILE-BW-170','00000000-0000-4000-8000-000000170101','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170021','bw_print','walk_in','confirmed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170201','canonical_sha256_hex',repeat('a',64)))),now(),NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170302','FILE-COLOR-170','00000000-0000-4000-8000-000000170102','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170022','colored_print','walk_in','processing','standard',1,'a4',1,1,'Colored Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170202','canonical_sha256_hex',repeat('b',64)))),now(),now(),NULL,NULL),
 ('00000000-0000-4000-8000-000000170303','FILE-BOOK-170','00000000-0000-4000-8000-000000170103','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170023','book_binding','walk_in','ready_for_claiming','standard',1,'a4',1,1,'Book Binding',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170203','canonical_sha256_hex',repeat('d',64)))),now(),now(),now(),NULL),
 ('00000000-0000-4000-8000-000000170304','FILE-PHOTO-170','00000000-0000-4000-8000-000000170104','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170024','photo_print','walk_in','completed','standard',1,NULL,NULL,1,'Photo Print',pg_catalog.jsonb_build_object('file',pg_catalog.jsonb_build_object('id','00000000-0000-4000-8000-000000170204','sha256_hex',repeat('e',64))),now(),now(),now(),now()),
 ('00000000-0000-4000-8000-000000170305','FILE-PENDING-170','00000000-0000-4000-8000-000000170105','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170025','bw_print','walk_in','pending','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170205','canonical_sha256_hex',repeat('f',64)))),NULL,NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170306','FILE-MISMATCH-170','00000000-0000-4000-8000-000000170106','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170026','bw_print','walk_in','confirmed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170206','canonical_sha256_hex',repeat('0',64)))),now(),NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170307','FILE-ABSENT-170','00000000-0000-4000-8000-000000170107','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170027','bw_print','walk_in','confirmed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files','[]'::jsonb),now(),NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170308','FILE-DELETED-170','00000000-0000-4000-8000-000000170108','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170028','bw_print','walk_in','confirmed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170208','canonical_sha256_hex',repeat('8',64)))),now(),NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170309','FILE-COMPLETED-170','00000000-0000-4000-8000-000000170109','00000000-0000-4000-8000-000000170001',NULL,'00000000-0000-4000-8000-000000170029','bw_print','walk_in','completed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170211','canonical_sha256_hex',repeat('1',64)))),now(),now(),now(),now()),
 ('00000000-0000-4000-8000-000000170310','FILE-REG-170','00000000-0000-4000-8000-000000170110','00000000-0000-4000-8000-000000170001','00000000-0000-4000-8000-000000170013',NULL,'bw_print','registered','confirmed','standard',1,'a4',1,1,'B&W Print',pg_catalog.jsonb_build_object('files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-4000-8000-000000170209','canonical_sha256_hex',repeat('9',64)))),now(),NULL,NULL,NULL),
 ('00000000-0000-4000-8000-000000170311','FILE-REG-PHOTO-170','00000000-0000-4000-8000-000000170111','00000000-0000-4000-8000-000000170001','00000000-0000-4000-8000-000000170013',NULL,'photo_print','registered','completed','standard',1,NULL,NULL,1,'Photo Print',pg_catalog.jsonb_build_object('file',pg_catalog.jsonb_build_object('id','00000000-0000-4000-8000-000000170210','sha256_hex',repeat('2',64))),now(),now(),now(),now());

INSERT INTO public.order_files(
  id,submission_id,order_id,file_sequence,storage_scope,original_file_name,
  mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,
  original_bucket,original_object_path,preview_bucket,preview_object_path,
  preview_generated_at,page_count,validation_status,deleted_at,deletion_reason
) VALUES
 ('00000000-0000-4000-8000-000000170201','00000000-0000-4000-8000-000000170101','00000000-0000-4000-8000-000000170301',1,'walk_in_temporary','guest-bw.pdf','application/pdf','pdf',100,repeat('a',64),repeat('a',64),'order-files','walk-in/00000000-0000-4000-8000-000000170021/00000000-0000-4000-8000-000000170101/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170202','00000000-0000-4000-8000-000000170102','00000000-0000-4000-8000-000000170302',1,'walk_in_temporary','guest-colored.pdf','application/pdf','pdf',100,repeat('b',64),repeat('b',64),'order-files','walk-in/00000000-0000-4000-8000-000000170022/00000000-0000-4000-8000-000000170102/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170203','00000000-0000-4000-8000-000000170103','00000000-0000-4000-8000-000000170303',1,'walk_in_temporary','guest-book.docx','application/vnd.openxmlformats-officedocument.wordprocessingml.document','docx',100,repeat('c',64),repeat('d',64),'order-files','walk-in/00000000-0000-4000-8000-000000170023/00000000-0000-4000-8000-000000170103/1','order-files','validation-previews/registered/00000000-0000-4000-8000-000000170103/00000000-0000-4000-8000-000000170203.pdf',now(),1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170204','00000000-0000-4000-8000-000000170104','00000000-0000-4000-8000-000000170304',1,'walk_in_temporary','guest-photo.jpg','image/jpeg','jpg',100,repeat('e',64),repeat('e',64),'order-files','walk-in/00000000-0000-4000-8000-000000170024/00000000-0000-4000-8000-000000170104/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170205','00000000-0000-4000-8000-000000170105','00000000-0000-4000-8000-000000170305',1,'walk_in_temporary','guest-pending.pdf','application/pdf','pdf',100,repeat('f',64),repeat('f',64),'order-files','walk-in/00000000-0000-4000-8000-000000170025/00000000-0000-4000-8000-000000170105/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170206','00000000-0000-4000-8000-000000170106','00000000-0000-4000-8000-000000170306',1,'walk_in_temporary','guest-mismatch.pdf','application/pdf','pdf',100,repeat('6',64),repeat('6',64),'order-files','walk-in/00000000-0000-4000-8000-000000170026/00000000-0000-4000-8000-000000170106/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170207','00000000-0000-4000-8000-000000170107','00000000-0000-4000-8000-000000170307',1,'walk_in_temporary','guest-absent.pdf','application/pdf','pdf',100,repeat('7',64),repeat('7',64),'order-files','walk-in/00000000-0000-4000-8000-000000170027/00000000-0000-4000-8000-000000170107/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170208','00000000-0000-4000-8000-000000170108','00000000-0000-4000-8000-000000170308',1,'walk_in_temporary','guest-deleted.pdf','application/pdf','pdf',100,repeat('8',64),repeat('8',64),'order-files','walk-in/00000000-0000-4000-8000-000000170028/00000000-0000-4000-8000-000000170108/1',NULL,NULL,NULL,1,'valid',now(),'test-deleted'),
 ('00000000-0000-4000-8000-000000170211','00000000-0000-4000-8000-000000170109','00000000-0000-4000-8000-000000170309',1,'walk_in_temporary','guest-completed.pdf','application/pdf','pdf',100,repeat('1',64),repeat('1',64),'order-files','walk-in/00000000-0000-4000-8000-000000170029/00000000-0000-4000-8000-000000170109/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170209','00000000-0000-4000-8000-000000170110','00000000-0000-4000-8000-000000170310',1,'registered','registered.pdf','application/pdf','pdf',100,repeat('9',64),repeat('9',64),'order-files','registered/00000000-0000-4000-8000-000000170013/00000000-0000-4000-8000-000000170110/1',NULL,NULL,NULL,1,'valid',NULL,NULL),
 ('00000000-0000-4000-8000-000000170210','00000000-0000-4000-8000-000000170111','00000000-0000-4000-8000-000000170311',1,'registered','registered-photo.png','image/png','png',100,repeat('2',64),repeat('2',64),'order-files','registered/00000000-0000-4000-8000-000000170013/00000000-0000-4000-8000-000000170111/1',NULL,NULL,NULL,1,'valid',NULL,NULL);

CREATE TEMP TABLE results_170(
  label text PRIMARY KEY,
  bool_value boolean,
  json_value jsonb,
  error_state text,
  error_message text
);
GRANT INSERT ON TABLE results_170 TO authenticated, anon, service_role;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000170011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
INSERT INTO results_170(label,bool_value) VALUES
 ('bw_authorized',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170201')),
 ('colored_authorized',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170202')),
 ('book_authorized',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170203')),
 ('completed_authorized',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170211')),
 ('photo_authorized',public.can_access_photo_original('00000000-0000-4000-8000-000000170304','00000000-0000-4000-8000-000000170204')),
 ('pending_denied',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170205')),
 ('mismatch_denied',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170206')),
 ('absent_denied',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170207')),
 ('deleted_denied',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170208')),
 ('registered_pdf_authorized',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170209')),
 ('registered_photo_authorized',public.can_access_photo_original('00000000-0000-4000-8000-000000170311','00000000-0000-4000-8000-000000170210'));
INSERT INTO results_170(label,json_value)
SELECT 'branch_projection',public.get_branch_order_canonical_files('00000000-0000-4000-8000-000000170301');
RESET ROLE;

SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='bw_authorized'),'Guest B&W Confirmed artifact is authorized');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='colored_authorized'),'Guest Colored Processing artifact is authorized');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='book_authorized'),'Guest Book Binding Ready artifact is authorized');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='completed_authorized'),'Guest completed canonical artifact remains authorized');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='photo_authorized'),'Guest Photo completed original is authorized');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='pending_denied'),'Pending Guest production access is denied');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='mismatch_denied'),'canonical snapshot hash mismatch fails closed');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='absent_denied'),'file absent from order snapshot fails closed');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='deleted_denied'),'deleted production file fails closed');
SELECT extensions.is((SELECT json_value->0->>'id' FROM results_170 WHERE label='branch_projection'),'00000000-0000-4000-8000-000000170201','branch projection returns the exact Guest canonical file');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='registered_pdf_authorized'),'Registered canonical PDF authorization still passes');
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='registered_photo_authorized'),'Registered Photo authorization still passes');

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000170012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO results_170(label,bool_value) VALUES
 ('wrong_branch_pdf',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170201')),
 ('wrong_branch_photo',public.can_access_photo_original('00000000-0000-4000-8000-000000170304','00000000-0000-4000-8000-000000170204'));
RESET ROLE;
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='wrong_branch_pdf'),'wrong-branch admin cannot view Guest PDF');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='wrong_branch_photo'),'wrong-branch admin cannot view Guest Photo');

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000170013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO results_170(label,bool_value) VALUES
 ('customer_guest_pdf',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170201')),
 ('customer_guest_photo',public.can_access_photo_original('00000000-0000-4000-8000-000000170304','00000000-0000-4000-8000-000000170204'));
RESET ROLE;
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='customer_guest_pdf'),'customer role cannot use Guest Branch Admin PDF access');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='customer_guest_photo'),'customer role cannot use Guest Branch Admin Photo access');

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000170014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO results_170(label,bool_value) VALUES
 ('unrelated_pdf',public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170209')),
 ('unrelated_photo',public.can_access_photo_original('00000000-0000-4000-8000-000000170311','00000000-0000-4000-8000-000000170210'));
RESET ROLE;
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='unrelated_pdf'),'unrelated authenticated user cannot view Registered PDF');
SELECT extensions.ok(NOT (SELECT bool_value FROM results_170 WHERE label='unrelated_photo'),'unrelated authenticated user cannot view Registered Photo');

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"anon"}',true);
SET LOCAL ROLE anon;
DO $capture$
BEGIN
  PERFORM public.can_view_canonical_artifact('00000000-0000-4000-8000-000000170201');
  INSERT INTO results_170(label,error_state) VALUES('anon_pdf',NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO results_170(label,error_state,error_message)
  VALUES('anon_pdf',SQLSTATE,SQLERRM);
END;
$capture$;
DO $capture$
BEGIN
  PERFORM public.can_access_photo_original('00000000-0000-4000-8000-000000170304','00000000-0000-4000-8000-000000170204');
  INSERT INTO results_170(label,error_state) VALUES('anon_photo',NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO results_170(label,error_state,error_message)
  VALUES('anon_photo',SQLSTATE,SQLERRM);
END;
$capture$;
RESET ROLE;
SELECT extensions.is((SELECT error_state FROM results_170 WHERE label='anon_pdf'),'42501','anon cannot execute canonical authorization');
SELECT extensions.is((SELECT error_state FROM results_170 WHERE label='anon_photo'),'42501','anon cannot execute Photo authorization');

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO results_170(label,json_value) VALUES
 ('resolver_bw',public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170201')),
 ('resolver_colored',public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170202')),
 ('resolver_book',public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170203')),
 ('resolver_completed',public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170211')),
 ('resolver_photo',public.get_photo_original_for_secure_download('00000000-0000-4000-8000-000000170304','00000000-0000-4000-8000-000000170204')),
 ('resolver_registered_pdf',public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170209')),
 ('resolver_registered_photo',public.get_photo_original_for_secure_download('00000000-0000-4000-8000-000000170311','00000000-0000-4000-8000-000000170210'));
DO $capture$
BEGIN
  PERFORM public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170206');
  INSERT INTO results_170(label,error_state) VALUES('resolver_mismatch',NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO results_170(label,error_state,error_message)
  VALUES('resolver_mismatch',SQLSTATE,SQLERRM);
END;
$capture$;
DO $capture$
BEGIN
  PERFORM public.get_canonical_artifact_for_secure_viewer('00000000-0000-4000-8000-000000170207');
  INSERT INTO results_170(label,error_state) VALUES('resolver_absent',NULL);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO results_170(label,error_state,error_message)
  VALUES('resolver_absent',SQLSTATE,SQLERRM);
END;
$capture$;
RESET ROLE;

SELECT extensions.is((SELECT json_value->>'original_object_path' FROM results_170 WHERE label='resolver_bw'),'walk-in/00000000-0000-4000-8000-000000170021/00000000-0000-4000-8000-000000170101/1','Guest B&W resolver returns exact original PDF');
SELECT extensions.is((SELECT json_value->>'canonical_sha256_hex' FROM results_170 WHERE label='resolver_colored'),repeat('b',64),'Guest Colored resolver returns exact canonical hash');
SELECT extensions.is((SELECT json_value->>'preview_object_path' FROM results_170 WHERE label='resolver_book'),'validation-previews/registered/00000000-0000-4000-8000-000000170103/00000000-0000-4000-8000-000000170203.pdf','Guest DOCX resolves only its generated PDF');
SELECT extensions.is((SELECT json_value->>'canonical_sha256_hex' FROM results_170 WHERE label='resolver_book'),repeat('d',64),'Guest DOCX resolver returns generated-PDF canonical hash');
SELECT extensions.is((SELECT json_value->>'original_object_path' FROM results_170 WHERE label='resolver_completed'),'walk-in/00000000-0000-4000-8000-000000170029/00000000-0000-4000-8000-000000170109/1','completed Guest artifact remains resolvable');
SELECT extensions.is((SELECT json_value->>'storage_scope' FROM results_170 WHERE label='resolver_photo'),'walk_in_temporary','Guest Photo resolver returns explicit approved origin');
SELECT extensions.is((SELECT json_value->>'sha256_hex' FROM results_170 WHERE label='resolver_photo'),repeat('e',64),'Guest Photo resolver retains exact snapshot hash');
SELECT extensions.is((SELECT error_state FROM results_170 WHERE label='resolver_mismatch'),'P0002','canonical resolver rejects hash mismatch');
SELECT extensions.is((SELECT error_state FROM results_170 WHERE label='resolver_absent'),'P0002','canonical resolver rejects file absent from snapshot');
SELECT extensions.is((SELECT json_value->>'canonical_sha256_hex' FROM results_170 WHERE label='resolver_registered_pdf'),repeat('9',64),'Registered canonical resolver remains compatible');
SELECT extensions.is((SELECT json_value->>'storage_scope' FROM results_170 WHERE label='resolver_registered_photo'),'registered','Registered Photo resolver remains compatible');

SELECT extensions.throws_ok(
  $$INSERT INTO public.order_submissions(
    id,branch_id,customer_id,guest_session_id,service_code,order_type,status,
    quantity,total_amount,subtotal_amount
  ) VALUES(
    '00000000-0000-4000-8000-000000170199',
    '00000000-0000-4000-8000-000000170001',NULL,
    '00000000-0000-4000-8000-000000170021','tarpaulin_printing',
    'walk_in','draft',1,0,0
  )$$,
  '23514',
  NULL,
  'Guest Tarpaulin remains impossible at the table contract'
);

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO results_170(label,bool_value)
SELECT 'cleanup_excludes_anchored',NOT EXISTS(
  SELECT 1 FROM public.claim_guest_abandoned_file_cleanup(100)
  WHERE file_id IN (
    '00000000-0000-4000-8000-000000170201',
    '00000000-0000-4000-8000-000000170202',
    '00000000-0000-4000-8000-000000170203',
    '00000000-0000-4000-8000-000000170204'
  )
);
RESET ROLE;
SELECT extensions.ok((SELECT bool_value FROM results_170 WHERE label='cleanup_excludes_anchored'),'cleanup does not claim active anchored canonical files');
SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     order_id IS NOT NULL AND deleted_at IS NULL AND cleanup_claim_id IS NULL
   ) FROM public.order_files
   WHERE id IN (
     '00000000-0000-4000-8000-000000170201',
     '00000000-0000-4000-8000-000000170202',
     '00000000-0000-4000-8000-000000170203',
     '00000000-0000-4000-8000-000000170204'
   )),
  'active canonical Guest files remain linked, live, and unclaimed'
);
SELECT extensions.ok(
  pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.claim_guest_abandoned_file_cleanup(integer)'::regprocedure
    ),
    'file_record.order_id IS NULL'
  ) > 0
  AND pg_catalog.strpos(
    pg_catalog.pg_get_functiondef(
      'public.claim_guest_abandoned_file_cleanup(integer)'::regprocedure
    ),
    'NOT EXISTS'
  ) > 0,
  'cleanup claim retains both canonical-order exclusions'
);

SELECT * FROM extensions.finish();
ROLLBACK;
