BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

-- Rollback-only synthetic fixtures. All production triggers and RLS stay enabled.
CREATE TEMP TABLE evidence_231 AS SELECT
 (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_proc p WHERE pronamespace='public'::regnamespace) functions,
 (SELECT jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor) FROM pg_auth_members m) memberships,
 (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) schema_acl,
 (SELECT jsonb_agg(to_jsonb(p)-'polqual'-'polwithcheck'||jsonb_build_object('qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY oid) FROM pg_policy p) policies;
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43::bigint,'43 application tables including MR04');
SELECT ok((SELECT proowner='swiftpress_registered_order_owner'::regrole AND prosecdef AND provolatile='s'
 AND prorettype='boolean'::regtype AND proconfig=ARRAY['search_path=pg_catalog']::text[]
 FROM pg_proc WHERE oid='public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure),'helper has exact protected metadata');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p,LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
 WHERE p.oid='public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure
 AND (a.grantee NOT IN ('swiftpress_registered_order_owner'::regrole::oid,'swiftpress_file_analysis_owner'::regrole::oid) OR a.is_grantable)),'helper has only owner/internal execution');
SELECT ok(NOT has_any_column_privilege('swiftpress_file_analysis_owner','public.orders','SELECT')
 AND NOT has_any_column_privilege('swiftpress_file_analysis_owner','public.payments','SELECT'),'analysis owner has no order/payment column reads');
SELECT ok((SELECT prosrc !~* 'public\.(order_submissions|order_files|file_analyses|file_page_analyses)\M'
 AND prosrc !~* '\m(insert|update|delete|execute|pg_advisory|40001)\M'
 FROM pg_proc WHERE oid='public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure),'helper is read-only and has no recursive analysis dependency');

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000231001','Release 231','Synthetic test branch',true),
 ('00000000-0000-4000-8000-000000231002','Other 231','Synthetic other branch',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day)
WHERE id IN ('00000000-0000-4000-8000-000000231001','00000000-0000-4000-8000-000000231002');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000023101'||n)::uuid,'authenticated','authenticated','release231-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,4) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000231011','Assigned admin','branch_admin','00000000-0000-4000-8000-000000231001',true),
 ('00000000-0000-4000-8000-000000231012','Other admin','branch_admin','00000000-0000-4000-8000-000000231002',true),
 ('00000000-0000-4000-8000-000000231013','Customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000231014','Inactive admin','branch_admin','00000000-0000-4000-8000-000000231001',false);
CREATE TEMP TABLE cases_231(label text PRIMARY KEY,guest_id uuid,submission_id uuid,order_id uuid,file_id uuid,analysis_id uuid);
INSERT INTO cases_231 SELECT label,gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()
FROM unnest(ARRAY['release','legacy','unpaid','nonready','closed','abandoned','unexpired_colored','unexpired_bw','unexpired_book',
 'cleanup_colored','cleanup_bw','cleanup_book','unrelated','registered','incomplete','failed','wrong_service']) label;
GRANT SELECT ON cases_231 TO authenticated,anon,service_role,swiftpress_file_analysis_owner,swiftpress_registered_order_owner;

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"authenticated"}',true);
DO $fixtures$
DECLARE c record; svc text; st public.submission_status; locked boolean; expiry timestamptz;
 q jsonb; payload jsonb; reg boolean; has_order boolean;
BEGIN
 FOR c IN SELECT * FROM cases_231 LOOP
  reg:=c.label='registered';
  svc:=CASE WHEN c.label IN ('unexpired_bw','cleanup_bw','unrelated') THEN 'bw_print'
    WHEN c.label IN ('unexpired_book','cleanup_book') THEN 'book_binding' ELSE 'colored_print' END;
  st:=CASE WHEN c.label IN ('legacy','registered') THEN 'converted'::public.submission_status
    WHEN c.label LIKE 'cleanup_%' THEN 'expired'::public.submission_status
    WHEN c.label='abandoned' OR c.label LIKE 'unexpired_%' THEN 'draft'::public.submission_status
    ELSE 'payment_pending'::public.submission_status END;
  locked:=st IN ('converted','payment_pending');
  expiry:=CASE WHEN c.label LIKE 'unexpired_%' THEN now()+interval '1 hour' ELSE now()-interval '1 day' END;
  has_order:=c.label IN ('release','legacy','unpaid','nonready','closed','registered','incomplete','failed','wrong_service');
  payload:=jsonb_build_object('algorithm_version','colored-printable-color-v5',
    'page_classification','ACTUAL_COLOR','is_blank',false,'pricing_family','colored',
    'commercial_coverage_pct',5,'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
    'color_detection_state','DETECTED','visual_surcharge_tier',NULL,'logo_state','NOT_DETECTED','visual_only',false);
  q:=jsonb_build_object('version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5',
    'branch_id','00000000-0000-4000-8000-000000231001','paper_size','a4','paper_stock','c2s_glossy_150',
    'copies',1,'locked_at',now(),'locked_total_amount','10.00','source_pages_per_copy',1,
    'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',0,'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',1,
    'subtotal_amount',10.00,'finishing_amount',0.00,'total_amount',10.00,
    'files',jsonb_build_array(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'original_file_name','231.pdf',
      'sha256_hex',repeat('c',64),'page_count',1,'analysis_id',c.analysis_id,
      'analysis_engine_version','colored-printable-color-v5','analysis_completed_at',now(),
      'canonical_artifact_contract',1,'canonical_mime_type','application/pdf','canonical_sha256_hex',repeat('c',64),
      'canonical_object_identity_sha256',encode(digest(convert_to('order-files','UTF8')||decode('00','hex')||
        convert_to('walk-in/231/'||c.file_id||'.pdf','UTF8'),'sha256'),'hex'),'canonical_page_count',1)),
    'page_analyses',jsonb_build_array(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'page_number',1,
      'tier_code','colored_minimum','black_coverage_pct',0,'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
      'analysis_payload',payload)),'finishing_items','[]'::jsonb);
  IF NOT reg THEN
   INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,anchored_at,fallback_expires_at,created_at)
   VALUES(c.guest_id,'00000000-0000-4000-8000-000000231001','synthetic-231-'||c.label,
     'anchored',now()-interval '1 day',now()-interval '2 days',now()+interval '1 day',now()-interval '3 days');
  END IF;
  INSERT INTO public.order_submissions(id,branch_id,guest_session_id,customer_id,service_code,order_type,status,
    paper_size,colored_paper_stock,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,
    calculation_snapshot,branch_locked_at,configuration_locked_at,expires_at,created_at)
  VALUES(c.submission_id,'00000000-0000-4000-8000-000000231001',CASE WHEN reg THEN NULL ELSE c.guest_id END,
    CASE WHEN reg THEN '00000000-0000-4000-8000-000000231013'::uuid END,svc,
    CASE WHEN reg THEN 'registered'::public.order_type ELSE 'walk_in'::public.order_type END,st,
    'a4',CASE WHEN svc='colored_print' THEN 'c2s_glossy_150'::public.colored_paper_stock END,
    1,1,10,0,0,10,CASE WHEN svc='colored_print' THEN q ELSE '{}'::jsonb END,
    now()-interval '2 days',CASE WHEN locked THEN now()-interval '1 day' END,expiry,now()-interval '3 days');
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
    sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
  VALUES(c.file_id,c.submission_id,1,CASE WHEN reg THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,
    '231.pdf','application/pdf','pdf',4096,repeat('c',64),repeat('c',64),'order-files','walk-in/231/'||c.file_id||'.pdf',1,'valid');
  INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
  VALUES(c.analysis_id,c.file_id,svc,CASE WHEN c.label LIKE 'cleanup_%' THEN 'processing'::public.analysis_status ELSE 'completed'::public.analysis_status END,
    'colored-printable-color-v5',1,'{}',now(),CASE WHEN c.label NOT LIKE 'cleanup_%' THEN now() END);
  IF svc='colored_print' THEN
   INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,
     has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
   SELECT c.analysis_id,1,id,tier_code,display_name,true,0,5,5,payload FROM public.coverage_tiers
   WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active;
  END IF;
  IF has_order THEN
   INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,customer_id,service_code,order_type,
     status,queue_lane,paper_size,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,
     pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at)
   VALUES(c.order_id,'RELEASE-231-'||c.label,c.submission_id,'00000000-0000-4000-8000-000000231001',
     CASE WHEN reg THEN NULL ELSE c.guest_id END,CASE WHEN reg THEN '00000000-0000-4000-8000-000000231013'::uuid END,
     'colored_print',CASE WHEN reg THEN 'registered'::public.order_type ELSE 'walk_in'::public.order_type END,
     CASE WHEN c.label='nonready' THEN 'confirmed'::public.order_status ELSE 'ready_for_claiming'::public.order_status END,
     'standard','a4',1,1,10,'Synthetic Customer','Colored Print',q,
     now()-interval '1 hour',now()-interval '50 minutes',
     CASE WHEN c.label<>'nonready' THEN now()-interval '40 minutes' END,
     CASE WHEN c.label<>'nonready' THEN now()-interval '30 minutes' END);
   UPDATE public.order_files SET order_id=c.order_id WHERE id=c.file_id;
   IF c.label NOT IN ('unpaid','registered') THEN
    PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
    EXECUTE 'SET LOCAL ROLE swiftpress_registered_order_owner';
    INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
    VALUES(c.submission_id,c.order_id,'00000000-0000-4000-8000-000000231001','cash','successful',10,'receipt-231-'||c.label,now());
    EXECUTE 'RESET ROLE';
    PERFORM set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"authenticated"}',true);
   END IF;
  END IF;
 END LOOP;
END;
$fixtures$;

-- Extra records exercise effective OR composition, not isolated predicates.
CREATE TEMP TABLE extra_231(label text PRIMARY KEY,file_id uuid,analysis_id uuid);
INSERT INTO extra_231 SELECT label,gen_random_uuid(),gen_random_uuid()
 FROM unnest(ARRAY['unlinked','deleted','invalid','wrong_order','incomplete','failed','wrong_service','legacy_invalid','unexpired_invalid','cleanup_deleted','cleanup_failed']) label;
GRANT SELECT ON extra_231 TO swiftpress_file_analysis_owner;
INSERT INTO public.order_files(id,submission_id,order_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
 sha256_hex,original_bucket,original_object_path,page_count,validation_status,deleted_at,deletion_reason)
SELECT e.file_id,c.submission_id,CASE WHEN e.label='unlinked' THEN NULL
 WHEN e.label='wrong_order' THEN (SELECT order_id FROM cases_231 WHERE label='legacy') ELSE
 CASE WHEN e.label IN ('unexpired_invalid','cleanup_deleted','cleanup_failed') THEN NULL ELSE c.order_id END END,
 1+row_number() OVER(PARTITION BY c.submission_id ORDER BY e.label),'walk_in_temporary','extra.pdf','application/pdf','pdf',100,
 repeat('a',64),'order-files','walk-in/231/'||e.file_id||'.pdf',1,
 CASE WHEN e.label IN ('invalid','legacy_invalid','unexpired_invalid') THEN 'invalid'::public.file_validation_status ELSE 'valid'::public.file_validation_status END,
 CASE WHEN e.label IN ('deleted','cleanup_deleted') THEN now() END,
 CASE WHEN e.label IN ('deleted','cleanup_deleted') THEN 'synthetic_test' END
FROM extra_231 e JOIN cases_231 c ON c.label=CASE e.label WHEN 'legacy_invalid' THEN 'legacy'
 WHEN 'unexpired_invalid' THEN 'unexpired_bw' WHEN 'cleanup_deleted' THEN 'cleanup_bw'
 WHEN 'cleanup_failed' THEN 'cleanup_colored'
 WHEN 'incomplete' THEN 'incomplete' WHEN 'failed' THEN 'failed' WHEN 'wrong_service' THEN 'wrong_service' ELSE 'release' END;
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at,error_code)
SELECT analysis_id,file_id,CASE WHEN label='wrong_service' THEN 'bw_print' ELSE 'colored_print' END,
 CASE WHEN label='incomplete' THEN 'processing'::public.analysis_status WHEN label IN ('failed','cleanup_failed') THEN 'failed'::public.analysis_status ELSE 'completed'::public.analysis_status END,
 'colored-printable-color-v5',1,'{}',now(),CASE WHEN label<>'incomplete' THEN now() END,
 CASE WHEN label='failed' THEN 'synthetic_failure' WHEN label='cleanup_failed' THEN 'canceled' END
FROM extra_231;

-- Public APIs cannot directly enter either internal helper.
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.swiftpress_colored_walkin_release_analysis_eligible(NULL,NULL,NULL,NULL)$$,'42501',NULL::text,'anon cannot execute eligibility helper');
SELECT throws_ok($$SELECT public.swiftpress_colored_release_inventory_metrics(NULL)$$,'42501',NULL::text,'anon cannot execute analysis metrics');
SELECT throws_ok($$SELECT id FROM public.order_files LIMIT 1$$,'42501',NULL::text,'anon cannot directly read order files');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.swiftpress_colored_walkin_release_analysis_eligible(NULL,NULL,NULL,NULL)$$,'42501',NULL::text,'authenticated cannot execute eligibility helper');
SELECT throws_ok($$SELECT public.swiftpress_colored_release_inventory_metrics(NULL)$$,'42501',NULL::text,'authenticated cannot execute analysis metrics');
SELECT throws_ok($$SELECT id FROM public.order_files LIMIT 1$$,'42501',NULL::text,'authenticated cannot directly read order files');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.swiftpress_colored_walkin_release_analysis_eligible(NULL,NULL,NULL,NULL)$$,'42501',NULL::text,'service_role cannot execute eligibility helper');
SELECT throws_ok($$SELECT public.swiftpress_colored_release_inventory_metrics(NULL)$$,'42501',NULL::text,'service_role cannot execute analysis metrics');
SELECT throws_ok($$SELECT id FROM public.order_files LIMIT 1$$,'42501',NULL::text,'service_role cannot directly read order files');
RESET ROLE;

-- Temporary SET memberships enable real owner execution, never BYPASSRLS.
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT USAGE ON SCHEMA extensions TO swiftpress_file_analysis_owner;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_registered_order_owner;
UPDATE public.orders SET closed_at=clock_timestamp(),closure_actor='00000000-0000-4000-8000-000000231011',
 closure_approval_reference='231 synthetic cancellation' WHERE id=(SELECT order_id FROM cases_231 WHERE label='closed');
RESET ROLE;

SELECT set_config('app.settings.jwt_secret',repeat('z',64),true);
INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
SELECT order_id,1,'active',crypt('654231',gen_salt('bf',4)),
 encode(pgp_sym_encrypt('654231',repeat('z',64),'cipher-algo=aes256,compress-algo=0'),'base64'),
 substr(encode(digest('654231','sha256'),'hex'),1,12),'00000000-0000-4000-8000-000000231011'
FROM cases_231 WHERE label='release';

-- Prove the original failure chain on this fixture, then restore all four
-- corrected predicates. No protected function or role attribute is replaced.
CREATE TEMP TABLE corrected_policies_231 AS SELECT polname,polrelid,pg_get_expr(polqual,polrelid) predicate
 FROM pg_policy WHERE polname IN (
 'order_submissions_file_analysis_owner_select_colored_walkin_rel',
 'order_files_file_analysis_owner_select_colored_walkin_release',
 'file_analyses_file_analysis_owner_select_colored_walkin_release',
 'order_files_file_analysis_owner_select_walk_in');
CREATE TEMP TABLE prehotfix_231(printable integer,error_state text,error_message text,historical_visibility jsonb,claim_matched boolean);
GRANT SELECT ON prehotfix_231 TO swiftpress_file_analysis_owner;
ALTER POLICY order_submissions_file_analysis_owner_select_colored_walkin_release ON public.order_submissions USING (
  service_code = 'colored_print'
  AND order_type = 'walk_in'::public.order_type
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'converted'::public.submission_status
  AND configuration_locked_at IS NOT NULL
);
ALTER POLICY order_files_file_analysis_owner_select_colored_walkin_release ON public.order_files USING (
  storage_scope = 'walk_in_temporary'::public.storage_scope
  AND order_id IS NOT NULL
  AND deleted_at IS NULL
  AND validation_status = 'valid'::public.file_validation_status
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);
ALTER POLICY file_analyses_file_analysis_owner_select_colored_walkin_release ON public.file_analyses USING (
  service_code = 'colored_print'
  AND status = 'completed'::public.analysis_status
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
      AND file_record.order_id IS NOT NULL
      AND file_record.deleted_at IS NULL
      AND file_record.validation_status = 'valid'::public.file_validation_status
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);
ALTER POLICY order_files_file_analysis_owner_select_walk_in ON public.order_files USING (storage_scope='walk_in_temporary' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL));

DO $before$
DECLARE n integer; code text; message text; c record; historical jsonb; matched boolean;
BEGIN
 SELECT * INTO c FROM cases_231 WHERE label='release';
 SET LOCAL ROLE swiftpress_file_analysis_owner;
 SELECT jsonb_build_object(
    'files',(SELECT jsonb_agg(id ORDER BY id) FROM public.order_files WHERE id IN (
      SELECT file_id FROM cases_231 WHERE label IN ('legacy','unexpired_colored','unexpired_bw','unexpired_book','cleanup_colored','cleanup_bw','cleanup_book','registered')
      UNION SELECT file_id FROM extra_231 WHERE label IN ('legacy_invalid','unexpired_invalid','cleanup_deleted','cleanup_failed'))),
    'analyses',(SELECT jsonb_agg(id ORDER BY id) FROM public.file_analyses WHERE id IN (
      SELECT analysis_id FROM cases_231 WHERE label IN ('legacy','unexpired_colored','unexpired_bw','unexpired_book','cleanup_colored','cleanup_bw','cleanup_book','registered')
      UNION SELECT analysis_id FROM extra_231 WHERE label='cleanup_failed'))) INTO historical;
 RESET ROLE;
 SET LOCAL ROLE swiftpress_registered_order_owner;
 SELECT printable_pages INTO n FROM public.swiftpress_colored_release_inventory_metrics(c.submission_id);
 RESET ROLE;
 SET LOCAL ROLE authenticated;
 SELECT COALESCE((public.match_branch_admin_claim_credential('654231',c.order_id)->>'matched')::boolean,false) INTO matched;
 RESET ROLE;
 BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM public.release_colored_print_order(c.order_id,'654231','pin_entry');
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS code=RETURNED_SQLSTATE,message=MESSAGE_TEXT;
 END;
 RESET ROLE;
 INSERT INTO prehotfix_231 VALUES(n,code,message,historical,matched);
 FOR c IN SELECT * FROM corrected_policies_231 LOOP
  EXECUTE format('ALTER POLICY %I ON %s USING (%s)',c.polname,c.polrelid::regclass,c.predicate);
 END LOOP;
END;
$before$;
SELECT ok((SELECT claim_matched FROM prehotfix_231),'valid claim credential matches before original release fails');
SELECT is((SELECT printable FROM prehotfix_231),NULL::integer,'old policies hide printable production metrics');
SELECT is((SELECT error_state FROM prehotfix_231),'55000','old real Branch Admin release fails with 55000');
SELECT is((SELECT error_message FROM prehotfix_231),'SwiftPress Colored production analysis is unavailable','old failure is production analysis, not a status transition');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),0::bigint,'old failed release has no partial release record');

SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT (SELECT rolbypassrls OR rolsuper FROM pg_roles WHERE rolname=current_user),'visibility checks run as a real non-bypass analysis owner');
SELECT is(jsonb_build_object(
    'files',(SELECT jsonb_agg(id ORDER BY id) FROM public.order_files WHERE id IN (
      SELECT file_id FROM cases_231 WHERE label IN ('legacy','unexpired_colored','unexpired_bw','unexpired_book','cleanup_colored','cleanup_bw','cleanup_book','registered')
      UNION SELECT file_id FROM extra_231 WHERE label IN ('legacy_invalid','unexpired_invalid','cleanup_deleted','cleanup_failed'))),
    'analyses',(SELECT jsonb_agg(id ORDER BY id) FROM public.file_analyses WHERE id IN (
      SELECT analysis_id FROM cases_231 WHERE label IN ('legacy','unexpired_colored','unexpired_bw','unexpired_book','cleanup_colored','cleanup_bw','cleanup_book','registered')
      UNION SELECT analysis_id FROM extra_231 WHERE label='cleanup_failed'))),(SELECT historical_visibility FROM prehotfix_231),'combined policies preserve exactly the pre-hotfix legacy workflow observation');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='release')),1::bigint,'expired locked payment_pending submission visible');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),1::bigint,'exact valid order-linked file visible');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='release')),1::bigint,'completed Colored analysis visible');
SELECT is((SELECT count(*) FROM public.file_page_analyses WHERE file_analysis_id=(SELECT analysis_id FROM cases_231 WHERE label='release')),1::bigint,'unchanged page policy follows completed analysis');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='unlinked')),0::bigint,'new path excludes unlinked file');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='unlinked')),0::bigint,'new path excludes unlinked analysis');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='deleted')),0::bigint,'new path excludes deleted file');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='deleted')),0::bigint,'new path excludes deleted analysis');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='invalid')),0::bigint,'new path excludes invalid file');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='invalid')),0::bigint,'new path excludes invalid analysis');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='wrong_order')),0::bigint,'new path excludes wrong_order file');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='wrong_order')),0::bigint,'new path excludes wrong_order analysis');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='incomplete')),0::bigint,'new path excludes incomplete analysis');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='failed')),0::bigint,'new path excludes failed analysis');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='wrong_service')),0::bigint,'new path excludes wrong_service analysis');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='unpaid')),0::bigint,'new path denies unpaid submission');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='unpaid')),0::bigint,'new path denies unpaid file');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='nonready')),0::bigint,'new path denies nonready submission');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='nonready')),0::bigint,'new path denies nonready file');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='closed')),0::bigint,'new path denies closed submission');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='closed')),0::bigint,'new path denies closed file');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='abandoned')),0::bigint,'new path denies abandoned submission');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='abandoned')),0::bigint,'new path denies abandoned file');
SELECT is((SELECT count(*) FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='unrelated')),0::bigint,'new path denies unrelated submission');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='unrelated')),0::bigint,'new path denies unrelated file');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='legacy')),1::bigint,'original legacy file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='legacy')),1::bigint,'original legacy analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='unexpired_colored')),1::bigint,'original unexpired_colored file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='unexpired_colored')),1::bigint,'original unexpired_colored analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='unexpired_bw')),1::bigint,'original unexpired_bw file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='unexpired_bw')),1::bigint,'original unexpired_bw analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='unexpired_book')),1::bigint,'original unexpired_book file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='unexpired_book')),1::bigint,'original unexpired_book analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='cleanup_colored')),1::bigint,'original cleanup_colored file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='cleanup_colored')),1::bigint,'original cleanup_colored analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='cleanup_bw')),1::bigint,'original cleanup_bw file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='cleanup_bw')),1::bigint,'original cleanup_bw analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='cleanup_book')),1::bigint,'original cleanup_book file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='cleanup_book')),1::bigint,'original cleanup_book analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='registered')),1::bigint,'original registered file visibility preserved');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM cases_231 WHERE label='registered')),1::bigint,'original registered analysis visibility preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='legacy_invalid')),1::bigint,'original legacy_invalid file observation preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='unexpired_invalid')),1::bigint,'original unexpired_invalid file observation preserved');
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM extra_231 WHERE label='cleanup_deleted')),1::bigint,'original cleanup_deleted file observation preserved');

SELECT is((SELECT count(*) FROM public.file_analyses WHERE id=(SELECT analysis_id FROM extra_231 WHERE label='cleanup_failed')),1::bigint,'original cancelled failed-analysis cleanup observation preserved');
SELECT ok(public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'exact linked Ready order eligible') FROM cases_231 WHERE label='release';
SELECT ok(public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,NULL),'submission-only lookup retains exact triple') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible('ffffffff-ffff-4fff-8fff-ffffffffffff'::uuid,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'mismatched submission_id denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001','ffffffff-ffff-4fff-8fff-ffffffffffff'::uuid,order_id),'mismatched guest_id denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,'ffffffff-ffff-4fff-8fff-ffffffffffff'::uuid),'mismatched order_id denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'ffffffff-ffff-4fff-8fff-ffffffffffff'::uuid,guest_id,order_id),'mismatched branch_id denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(NULL,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'NULL submission denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,NULL,guest_id,order_id),'NULL branch denied') FROM cases_231 WHERE label='release';
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',NULL,order_id),'NULL Guest denied') FROM cases_231 WHERE label='release';

SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'Registered order never admitted as Guest') FROM cases_231 WHERE label='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231012","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'cross-branch admin denied by protected helper') FROM cases_231 WHERE label='release';
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),0::bigint,'cross-branch admin gains no new file visibility');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231013","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'customer denied by protected helper') FROM cases_231 WHERE label='release';
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),0::bigint,'customer gains no new file visibility');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231014","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'inactive admin denied by protected helper') FROM cases_231 WHERE label='release';
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),0::bigint,'inactive admin gains no new file visibility');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"service_role"}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'service request denied by protected helper') FROM cases_231 WHERE label='release';
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),0::bigint,'service request gains no new file visibility');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"anon"}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'anonymous request denied by protected helper') FROM cases_231 WHERE label='release';
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT file_id FROM cases_231 WHERE label='release')),0::bigint,'anonymous request gains no new file visibility');
RESET ROLE;

SELECT set_config('request.jwt.claims','{}',true);
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT ok(NOT public.swiftpress_colored_walkin_release_analysis_eligible(submission_id,'00000000-0000-4000-8000-000000231001',guest_id,order_id),'missing request identity denied') FROM cases_231 WHERE label='release';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_231 WHERE label='release'),'654231','pin_entry')$$,'55000','SwiftPress order is unavailable','real cross-branch release denied at protected order lookup');
RESET ROLE;

-- Explicit synthetic physical calibration, using the existing protected cutover.
-- Reuse an existing active Super Admin without changing its profile.
CREATE TEMP TABLE super_231(id uuid);
DO $super$
DECLARE uid uuid;
BEGIN
 SELECT id INTO uid FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
 IF uid IS NULL THEN
  uid:='00000000-0000-4000-8000-000000231015';
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
  VALUES(uid,'authenticated','authenticated','super231@example.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(uid,'Synthetic Super Admin','super_admin',true);
 END IF;
 INSERT INTO super_231 VALUES(uid);
END;
$super$;
CREATE TEMP TABLE calibration_231 AS SELECT
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',65,'minimum_threshold_ml',1))
 FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code) configuration,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',100,'cyan_ink',100,'magenta_ink',100,'yellow_ink',100)) FROM public.branches) openings;
GRANT SELECT ON calibration_231 TO authenticated;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',id,'role','authenticated')::text FROM super_231),true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',configuration,openings,'00000000-0000-4000-8000-000000231901') FROM calibration_231$$,'protected physical cutover supplies all four channels');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=100 WHERE branch_id='00000000-0000-4000-8000-000000231001'
 AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_c2s_glossy_150_paper');
SELECT is((SELECT count(*) FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id
 WHERE r.service_code='colored_print' AND r.is_active AND i.is_active AND i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink')),4::bigint,'four active physical Colored ink rules');

CREATE TEMP TABLE immutable_231 AS SELECT
 (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.id) FROM public.payments p) payments,
 (SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='release')) quote,
 (SELECT pricing_snapshot FROM public.orders WHERE id=(SELECT order_id FROM cases_231 WHERE label='release')) pricing,
 (SELECT to_jsonb(s)-'updated_at' FROM public.order_submissions s WHERE id=(SELECT submission_id FROM cases_231 WHERE label='release')) submission,
 (SELECT to_jsonb(o)-'status'-'completed_at'-'updated_at' FROM public.orders o WHERE id=(SELECT order_id FROM cases_231 WHERE label='release')) nonrelease_order;
CREATE TEMP TABLE stock_231 AS SELECT inventory_item_id,quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000231001';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000231011","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT is((SELECT printable_pages FROM public.swiftpress_colored_release_inventory_metrics((SELECT submission_id FROM cases_231 WHERE label='release'))),1,'real metrics helper sees exactly one printable page');
SELECT is((SELECT source_pages FROM public.swiftpress_colored_release_inventory_metrics((SELECT submission_id FROM cases_231 WHERE label='release'))),1,'metrics exclude newly unrelated/invalid files');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT ok((public.match_branch_admin_claim_credential('654231',(SELECT order_id FROM cases_231 WHERE label='release'))->>'matched')::boolean,'real claim PIN verification succeeds');
SELECT lives_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_231 WHERE label='release'),'654231','pin_entry')$$,'real authorized paid payment_pending Walk-in release succeeds');
SELECT ok((public.release_colored_print_order((SELECT order_id FROM cases_231 WHERE label='release'),'654231','pin_entry')->>'already_released')::boolean,'duplicate release is idempotent');
SELECT ok(NOT COALESCE((public.match_branch_admin_claim_credential('654231',(SELECT order_id FROM cases_231 WHERE label='release'))->>'matched')::boolean,false),'completed credential no longer matches');
RESET ROLE;
SELECT ok((SELECT status='completed' AND completed_at IS NOT NULL FROM public.orders WHERE id=(SELECT order_id FROM cases_231 WHERE label='release')),'order completed exactly once');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),1::bigint,'one release record after replay');
SELECT ok((SELECT performed_by='00000000-0000-4000-8000-000000231011' AND verification_method='pin_entry' AND action_type='order_released'
 FROM public.release_records WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),'release audit records exact actor and method');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release') AND from_status='ready_for_claiming' AND to_status='completed'),1::bigint,'exactly one Ready-to-Completed history event');
SELECT ok((SELECT status='invalidated' AND encrypted_token IS NULL AND invalidated_at IS NOT NULL AND invalidation_reason='order_completed'
 FROM public.claim_tokens WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),'claim invalidated and ciphertext removed');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),5::bigint,'one paper and four ink deductions, no duplicate consumption');
SELECT ok((SELECT bool_and(t.quantity_delta=CASE WHEN i.category='paper' THEN -1::numeric ELSE -0.0087::numeric END
 AND t.transaction_type='automatic_deduction' AND t.quantity_before+t.quantity_delta=t.quantity_after
 AND t.performed_by='00000000-0000-4000-8000-000000231011' AND t.release_record_id=r.id)
 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id
 JOIN public.release_records r ON r.order_id=t.order_id WHERE t.order_id=(SELECT order_id FROM cases_231 WHERE label='release')),'exact paper/channel quantities and linked ledger audit');
SELECT ok(NOT EXISTS(SELECT 1 FROM stock_231 b JOIN public.branch_inventory a USING(inventory_item_id)
 WHERE a.branch_id='00000000-0000-4000-8000-000000231001' AND a.quantity_on_hand IS DISTINCT FROM b.quantity_on_hand+
 COALESCE((SELECT sum(quantity_delta) FROM public.inventory_transactions t WHERE t.inventory_item_id=a.inventory_item_id
 AND t.order_id=(SELECT order_id FROM cases_231 WHERE label='release')),0)),'all stock balances reconcile including untouched items');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT order_id FROM cases_231 WHERE label='release')),0::bigint,'Walk-in persistent customer notifications suppressed');
SELECT ok((SELECT status='terminated' AND sanitized_at IS NOT NULL AND termination_reason='order_completed'
 AND access_token_hash='sanitized:'||id::text FROM public.guest_sessions WHERE id=(SELECT guest_id FROM cases_231 WHERE label='release')),'existing completion trigger sanitizes Guest session');
SELECT is((SELECT jsonb_agg(to_jsonb(p) ORDER BY p.id) FROM public.payments p),(SELECT payments FROM immutable_231),'all receipts unchanged');
SELECT is((SELECT calculation_snapshot FROM public.order_submissions WHERE id=(SELECT submission_id FROM cases_231 WHERE label='release')),(SELECT quote FROM immutable_231),'locked quote unchanged');
SELECT is((SELECT pricing_snapshot FROM public.orders WHERE id=(SELECT order_id FROM cases_231 WHERE label='release')),(SELECT pricing FROM immutable_231),'locked order pricing unchanged');
SELECT is((SELECT to_jsonb(s)-'updated_at' FROM public.order_submissions s WHERE id=(SELECT submission_id FROM cases_231 WHERE label='release')),(SELECT submission FROM immutable_231),'submission stays payment_pending with historical expiry');
SELECT is((SELECT to_jsonb(o)-'status'-'completed_at'-'updated_at' FROM public.orders o WHERE id=(SELECT order_id FROM cases_231 WHERE label='release')),(SELECT nonrelease_order FROM immutable_231),'nonrelease order data unchanged');
REVOKE swiftpress_file_analysis_owner,swiftpress_registered_order_owner FROM postgres;
REVOKE USAGE ON SCHEMA extensions FROM swiftpress_file_analysis_owner;
SELECT is((SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_proc p WHERE pronamespace='public'::regnamespace),(SELECT functions FROM evidence_231),'all public function bodies, hashes, owners and ACLs unchanged by test');
SELECT is((SELECT jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor) FROM pg_auth_members m),(SELECT memberships FROM evidence_231),'temporary owner memberships removed');
SELECT is((SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace),(SELECT schema_acl FROM evidence_231),'schema CREATE authority unchanged');
SELECT is((SELECT jsonb_agg(to_jsonb(p)-'polqual'-'polwithcheck'||jsonb_build_object('qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY oid) FROM pg_policy p),(SELECT policies FROM evidence_231),'all corrected policies restored after pre-hotfix comparison');
SELECT * FROM finish();
ROLLBACK;
