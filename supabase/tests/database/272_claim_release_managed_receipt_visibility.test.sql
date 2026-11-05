-- SP-CR-01. Rollback-only synthetic managed receipts, never production evidence.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000272001','Release 272','Synthetic test branch',true),
 ('00000000-0000-4000-8000-000000272002','Other 272','Synthetic other branch',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day)
WHERE id IN ('00000000-0000-4000-8000-000000272001','00000000-0000-4000-8000-000000272002');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000027201'||n)::uuid,'authenticated','authenticated','release272-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,4) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000272011','Assigned admin','branch_admin','00000000-0000-4000-8000-000000272001',true),
 ('00000000-0000-4000-8000-000000272012','Other admin','branch_admin','00000000-0000-4000-8000-000000272002',true),
 ('00000000-0000-4000-8000-000000272013','Customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000272014','Inactive admin','branch_admin','00000000-0000-4000-8000-000000272001',false);
GRANT swiftpress_super_admin_branch_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches SET staff_onboarding=jsonb_build_object('state','pending','current',
 jsonb_build_object('profile_id',CASE WHEN id='00000000-0000-4000-8000-000000272001'::uuid
 THEN '00000000-0000-4000-8000-000000272011' ELSE '00000000-0000-4000-8000-000000272012' END,
 'invitation_required',true,'generation',gen_random_uuid()))
 WHERE id IN ('00000000-0000-4000-8000-000000272001','00000000-0000-4000-8000-000000272002');
RESET ROLE;
CREATE TEMP TABLE onboarding_272 AS SELECT id,staff_onboarding FROM public.branches WHERE id IN
 ('00000000-0000-4000-8000-000000272001','00000000-0000-4000-8000-000000272002');
GRANT SELECT ON onboarding_272 TO service_role;
SET LOCAL ROLE service_role;
DO $onboard$ DECLARE b record; p uuid; g uuid; s uuid;
BEGIN
 FOR b IN SELECT * FROM onboarding_272 LOOP
  p:=(b.staff_onboarding->'current'->>'profile_id')::uuid;
  g:=(b.staff_onboarding->'current'->>'generation')::uuid; s:=gen_random_uuid();
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'accepted');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'setup');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'signout');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,gen_random_uuid(),'login');
 END LOOP;
END $onboard$;
RESET ROLE;
CREATE TEMP TABLE cases_272(label text PRIMARY KEY,submission_id uuid,order_id uuid,file_id uuid,analysis_id uuid,
 attempt_id uuid DEFAULT gen_random_uuid(),object_id uuid DEFAULT gen_random_uuid());
INSERT INTO cases_272(label,submission_id,order_id,file_id,analysis_id) SELECT label,gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()
FROM unnest(ARRAY['release','unpaid','nonready','closed','missing_object','wrong_id','wrong_version','unaccepted','blocked','wrong_path','wrong_bucket','unrelated']) label;
GRANT SELECT ON cases_272 TO authenticated,anon,service_role,swiftpress_function_owner,swiftpress_registered_order_owner;
INSERT INTO storage.buckets(id,name,public) VALUES ('order-files','order-files',false),
 ('validation-previews','validation-previews',false) ON CONFLICT(id) DO NOTHING;

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272013","role":"authenticated"}',true);
DO $fixtures$
DECLARE c record; q jsonb; payload jsonb;
BEGIN
 FOR c IN SELECT * FROM cases_272 LOOP
  payload:=jsonb_build_object('algorithm_version','colored-printable-color-v5',
    'page_classification','ACTUAL_COLOR','is_blank',false,'pricing_family','colored',
    'commercial_coverage_pct',5,'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
    'color_detection_state','DETECTED','visual_surcharge_tier',NULL,'logo_state','NOT_DETECTED','visual_only',false);
  q:=jsonb_build_object('version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5',
    'branch_id','00000000-0000-4000-8000-000000272001','paper_size','a4','paper_stock','c2s_glossy_150',
    'copies',1,'locked_at',now(),'locked_total_amount','15.00','source_pages_per_copy',3,
    'printable_pages_per_copy',3,'blank_pages_skipped_per_copy',0,'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',3,
    'subtotal_amount',15.00,'finishing_amount',0.00,'total_amount',15.00,
    'files',jsonb_build_array(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'original_file_name','272.pdf',
      'sha256_hex',repeat('c',64),'page_count',3,'analysis_id',c.analysis_id,
      'analysis_engine_version','colored-printable-color-v5','analysis_completed_at',now(),
      'canonical_artifact_contract',1,'canonical_mime_type','application/pdf','canonical_sha256_hex',repeat('c',64),
      'canonical_object_identity_sha256',encode(digest(convert_to('order-files','UTF8')||decode('00','hex')||
        convert_to('registered/00000000-0000-4000-8000-000000272013/'||c.submission_id||'/1/'||c.file_id||'.pdf','UTF8'),'sha256'),'hex'),'canonical_page_count',3)),
    'page_analyses',(SELECT jsonb_agg(jsonb_build_object('file_id',c.file_id,'file_sequence',1,'page_number',n,
      'tier_code','colored_minimum','black_coverage_pct',0,'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
      'analysis_payload',payload) ORDER BY n) FROM generate_series(1,3)n),'finishing_items','[]'::jsonb);
  INSERT INTO public.order_submissions(id,branch_id,guest_session_id,customer_id,service_code,order_type,status,
    paper_size,colored_paper_stock,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,
    calculation_snapshot,branch_locked_at,configuration_locked_at,expires_at,created_at)
  VALUES(c.submission_id,'00000000-0000-4000-8000-000000272001',NULL,
    '00000000-0000-4000-8000-000000272013','colored_print','registered','converted',
    'a4','c2s_glossy_150',1,3,15,0,0,15,q,
    now()-interval '2 hours',now()-interval '1 hour',now()+interval '21 hours',now()-interval '3 hours');
  INSERT INTO storage.objects(id,bucket_id,name,version,owner_id,metadata)
   VALUES(c.object_id,'order-files','registered/00000000-0000-4000-8000-000000272013/'||c.submission_id||'/1/'||c.file_id||'.pdf','sp-cr01-version',NULL,
    '{"size":4096,"mimetype":"application/pdf"}'::jsonb);
  EXECUTE 'SET LOCAL ROLE swiftpress_function_owner';
  INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_id,
   logical_file_sequence,bucket,object_path,writer,managed,ticket_digest,slot_generation,
   writer_phase,storage_object_id,storage_version,storage_accepted_at)
   VALUES(c.attempt_id,c.submission_id,c.file_id,1,'order-files','registered/00000000-0000-4000-8000-000000272013/'||c.submission_id||'/1/'||c.file_id||'.pdf',
    'registered_direct',true,decode(repeat('ab',32),'hex'),gen_random_uuid(),
    'storage_accepted',c.object_id,'sp-cr01-version',clock_timestamp());
  EXECUTE 'RESET ROLE';
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
    sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
  VALUES(c.file_id,c.submission_id,1,'registered',
    '272.pdf','application/pdf','pdf',4096,repeat('c',64),repeat('c',64),'order-files','registered/00000000-0000-4000-8000-000000272013/'||c.submission_id||'/1/'||c.file_id||'.pdf',3,'valid');
  INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
  VALUES(c.analysis_id,c.file_id,'colored_print','completed',
    'colored-printable-color-v5',3,'{}',now(),now());
   INSERT INTO public.file_page_analyses(file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,
     has_graphic,black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload)
   SELECT c.analysis_id,n,id,tier_code,display_name,true,0,5,5,payload FROM public.coverage_tiers CROSS JOIN generate_series(1,3)n
   WHERE service_code='colored_print' AND tier_code='colored_minimum' AND is_active;
   INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,customer_id,service_code,order_type,
     status,queue_lane,paper_size,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,
     pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at)
   VALUES(c.order_id,'RELEASE-272-'||c.label,c.submission_id,'00000000-0000-4000-8000-000000272001',
     NULL,'00000000-0000-4000-8000-000000272013','colored_print','registered',
     CASE WHEN c.label='nonready' THEN 'confirmed'::public.order_status ELSE 'ready_for_claiming'::public.order_status END,
     'standard','a4',1,3,15,'Synthetic Customer','Colored Print',q,
     now()-interval '1 hour',now()-interval '50 minutes',
     CASE WHEN c.label<>'nonready' THEN now()-interval '40 minutes' END,
     CASE WHEN c.label<>'nonready' THEN now()-interval '30 minutes' END);
   UPDATE public.order_files SET order_id=c.order_id WHERE id=c.file_id;
   IF c.label <> 'unpaid' THEN
    PERFORM set_config('request.jwt.claims','{"role":"service_role"}',true);
    EXECUTE 'SET LOCAL ROLE swiftpress_registered_order_owner';
    INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
    VALUES(c.submission_id,c.order_id,'00000000-0000-4000-8000-000000272001','gcash_online','successful',15,'receipt-272-'||c.label,now());
    EXECUTE 'RESET ROLE';
    PERFORM set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272013","role":"authenticated"}',true);
   END IF;
 END LOOP;
END;
$fixtures$;

-- Exercise the deferred adoption checks under the owning customer's context,
-- then keep the same receipt trigger immediate during release negative cases.
SET CONSTRAINTS ALL IMMEDIATE;

SELECT set_config('app.settings.jwt_secret',repeat('z',64),true);
INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
 SELECT order_id,1,'active',crypt('654272',gen_salt('bf',4)),
 encode(pgp_sym_encrypt('654272',repeat('z',64),'cipher-algo=aes256,compress-algo=0'),'base64'),
 substr(encode(digest('654272','sha256'),'hex'),1,12),'00000000-0000-4000-8000-000000272011'
 FROM cases_272;
UPDATE public.branch_inventory SET quantity_on_hand=100
 WHERE branch_id='00000000-0000-4000-8000-000000272001';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272011","role":"authenticated"}',true);
SET LOCAL ROLE swiftpress_registered_order_owner;
UPDATE public.orders SET closed_at=clock_timestamp(),closure_actor='00000000-0000-4000-8000-000000272011',
 closure_approval_reference='SP-CR-01 synthetic closed order'
 WHERE id=(SELECT order_id FROM cases_272 WHERE label='closed');
RESET ROLE;

-- The actual provider row and exact receipt agree even though the shared
-- non-BYPASSRLS owner sees no row in the legitimate Branch Admin context.
SELECT ok((SELECT bool_and(o.id=c.object_id AND o.version='sp-cr01-version' AND o.owner_id IS NULL)
 FROM cases_272 c JOIN storage.objects o ON o.id=c.object_id),'synthetic exact receipts exist with NULL owner_id');
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.storage_probe_272(p_id uuid) RETURNS bigint LANGUAGE sql
 SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT count(*) FROM storage.objects WHERE id=p_id
$f$;
REVOKE ALL ON FUNCTION pg_temp.storage_probe_272(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.storage_probe_272(uuid) TO authenticated,service_role,postgres;
SELECT ok(NOT (SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname=current_user),
 'receipt visibility is tested under the real non-bypass shared owner');
SELECT is(public.current_profile_id(),'00000000-0000-4000-8000-000000272011'::uuid,
 'SECURITY DEFINER retains the Branch Admin JWT subject');
SELECT is((SELECT count(*) FROM storage.objects WHERE id IN (SELECT object_id FROM cases_272)),0::bigint,
 'unrelated protected-owner code still cannot browse these Storage objects');
SELECT is(swiftpress_abandoned_drafts.release_receipt_matches((SELECT attempt_id FROM cases_272 WHERE label='release')),
 false,'receipt helper rejects non-trigger calls even from shared owner');
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.assert_storage_receipt(attempt_id) FROM cases_272 WHERE label='release'$$,
 '55000','Managed Storage receipt identity or version changed','exact receipt is hidden outside authorized release trigger');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(pg_temp.storage_probe_272((SELECT object_id FROM cases_272 WHERE label='release')),0::bigint,
 'other Branch Admin gains no Storage visibility through unrelated protected-owner function');
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'654272','pin_entry')$$,
 '55000',NULL::text,'wrong branch cannot release');
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.release_receipt_matches(NULL)$$,'42501',NULL::text,
 'Branch Admin cannot execute private receipt helper');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(pg_temp.storage_probe_272((SELECT object_id FROM cases_272 WHERE label='release')),1::bigint,
 'customer retains only existing managed-registration visibility');
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'654272','pin_entry')$$,
 '42501',NULL::text,'customer cannot release');
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.release_receipt_matches(NULL)$$,'42501',NULL::text,
 'customer cannot execute private receipt helper');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE swiftpress_function_owner;
SELECT lives_ok($$SELECT swiftpress_abandoned_drafts.assert_storage_receipt(attempt_id) FROM cases_272 WHERE label='release'$$,
 'existing service-authorized receipt maintenance still works');
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.assert_storage_receipt('ffffffff-ffff-4fff-8fff-ffffffffffff')$$,
 '55000','Exact managed Storage receipt unavailable','missing receipt rejected');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT is(pg_temp.storage_probe_272((SELECT object_id FROM cases_272 WHERE label='release')),1::bigint,
 'service maintenance retains existing exact-object visibility');
SELECT throws_ok($$SELECT swiftpress_abandoned_drafts.release_receipt_matches(NULL)$$,'42501',NULL::text,
 'service role gains no helper execution');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'654272','pin_entry')$$,
 '55000',NULL::text,'inactive Branch Admin cannot release');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.release_colored_print_order(NULL,'654272','pin_entry')$$,
 '42501',NULL::text,'anonymous caller has no release execution');
RESET ROLE;

-- Provider mismatches are created only in rollback fixtures; recorded receipts
-- remain immutable and every real file/release trigger stays enabled.
-- Move the synthetic row away from its expected identity. The exact object is
-- absent without bypassing the provider's direct-delete protection trigger.
UPDATE storage.objects SET name='sp-cr01-absent/'||id
 WHERE id=(SELECT object_id FROM cases_272 WHERE label='missing_object');
UPDATE storage.objects SET id=gen_random_uuid() WHERE id=(SELECT object_id FROM cases_272 WHERE label='wrong_id');
UPDATE storage.objects SET version='changed' WHERE id=(SELECT object_id FROM cases_272 WHERE label='wrong_version');
UPDATE storage.objects SET name=name||'.changed' WHERE id=(SELECT object_id FROM cases_272 WHERE label='wrong_path');
UPDATE storage.objects SET bucket_id='validation-previews' WHERE id=(SELECT object_id FROM cases_272 WHERE label='wrong_bucket');
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='uncertain' WHERE attempt_id=(SELECT attempt_id FROM cases_272 WHERE label='unaccepted');
UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=clock_timestamp()
 WHERE attempt_id=(SELECT attempt_id FROM cases_272 WHERE label='blocked');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000272011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'000000','pin_entry')$$,
 '28000',NULL::text,'invalid credential rejected');
SELECT throws_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'000000','qr_scan')$$,
 '28000',NULL::text,'invalid QR credential rejected');
SELECT throws_ok(format('SELECT public.release_colored_print_order(%L::uuid,''654272'',''pin_entry'')',order_id),
 '55000',CASE WHEN label IN ('missing_object','wrong_id','wrong_version','wrong_path','wrong_bucket')
 THEN 'Managed Storage receipt identity or version changed' ELSE NULL::text END,label||' rejected atomically') FROM cases_272
 WHERE label IN ('unpaid','nonready','closed','missing_object','wrong_id','wrong_version','wrong_path','wrong_bucket','unaccepted','blocked');
SELECT lives_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'654272','pin_entry')$$,
 'authorized exact managed Colored release succeeds through real RLS and triggers');
SELECT is(pg_temp.storage_probe_272((SELECT object_id FROM cases_272 WHERE label='release')),0::bigint,
 'successful release does not enable unrelated protected-owner Storage reads');
SELECT ok(NOT (public.match_branch_admin_claim_credential('654272',
 (SELECT order_id FROM cases_272 WHERE label='release'))->>'matched')::boolean,
 'used claim credential cannot match for another release');
RESET ROLE;
SELECT ok((SELECT status='completed' FROM public.orders WHERE id=(SELECT order_id FROM cases_272 WHERE label='release')),'order completes');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id=(SELECT order_id FROM cases_272 WHERE label='release')),1::bigint,'exactly one release');
SELECT ok((SELECT status='invalidated' AND encrypted_token IS NULL FROM public.claim_tokens
 WHERE order_id=(SELECT order_id FROM cases_272 WHERE label='release')),'claim invalidates');
SELECT ok((SELECT f.retention_delete_at=o.completed_at+interval '1 hour' FROM public.order_files f
 JOIN public.orders o ON o.id=f.order_id WHERE f.id=(SELECT file_id FROM cases_272 WHERE label='release')),'retention uses accepted one-hour contract');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.release_records WHERE order_id IN
 (SELECT order_id FROM cases_272 WHERE label<>'release')),'all rejected releases roll back audit writes');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE order_id IN
 (SELECT order_id FROM cases_272 WHERE label<>'release')),'all rejected releases roll back inventory');
SELECT ok((SELECT bool_and(t.status='active' AND o.status=CASE WHEN c.label='nonready'
 THEN 'confirmed'::public.order_status ELSE 'ready_for_claiming'::public.order_status END)
 FROM cases_272 c JOIN public.orders o ON o.id=c.order_id JOIN public.claim_tokens t ON t.order_id=o.id
 WHERE c.label<>'release'),'rejected releases preserve order status and active credentials');
SELECT ok((SELECT count(*)>0 AND bool_and(quantity_before+quantity_delta=quantity_after)
 FROM public.inventory_transactions WHERE order_id=(SELECT order_id FROM cases_272 WHERE label='release')),'real inventory ledger reconciles');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id=
 (SELECT order_id FROM cases_272 WHERE label='release')),2::bigint,'one paper and one nonzero legacy color deduction');
SELECT ok((SELECT bool_and(t.quantity_delta=-3 AND t.quantity_before=100 AND t.quantity_after=97
 AND i.code IN ('a4_c2s_glossy_150_paper','colored_toner_yield'))
 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id
 WHERE t.order_id=(SELECT order_id FROM cases_272 WHERE label='release')),'three ACTUAL_COLOR pages deduct exact unchanged physical quantities');
CREATE TEMP TABLE deductions_272 AS SELECT to_jsonb(t) AS row FROM public.inventory_transactions t
 WHERE order_id=(SELECT order_id FROM cases_272 WHERE label='release');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='release'),'654272','qr_scan')$$,
 'used credential replay retains existing idempotent completion contract');
RESET ROLE;
SELECT is((SELECT jsonb_agg(to_jsonb(t) ORDER BY id) FROM public.inventory_transactions t
 WHERE order_id=(SELECT order_id FROM cases_272 WHERE label='release')),
 (SELECT jsonb_agg(row ORDER BY (row->>'id')::bigint) FROM deductions_272),'replay never deducts twice');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_abandoned_drafts.release_receipt_matches(uuid)','EXECUTE')
 AND NOT pg_has_role('swiftpress_function_owner','swiftpress_release_receipt_owner','MEMBER'),'new owner is isolated from shared owner and API users');
SET LOCAL ROLE swiftpress_function_owner;
SELECT is(swiftpress_abandoned_drafts.release_receipt_matches((SELECT attempt_id FROM cases_272 WHERE label='release')),
 false,'even an exact completed release in this transaction gives no non-trigger assertion authority');
RESET ROLE;
SELECT ok(NOT has_column_privilege('swiftpress_release_receipt_owner','storage.objects','metadata','SELECT')
 AND NOT has_column_privilege('swiftpress_release_receipt_owner','storage.objects','owner_id','SELECT'),
 'isolated checker cannot read unrelated Storage metadata columns');
INSERT INTO storage.objects(id,bucket_id,name,version,owner_id) VALUES
 ('00000000-0000-4000-8000-000000272999','order-files','sp-cr01-unrelated','unrelated-version',NULL);
GRANT swiftpress_release_receipt_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
CREATE TEMP TABLE isolated_probe_272(label text,value text);
GRANT INSERT ON isolated_probe_272 TO swiftpress_release_receipt_owner;
SET LOCAL ROLE swiftpress_release_receipt_owner;
INSERT INTO isolated_probe_272 SELECT 'unrelated',count(*)::text FROM storage.objects
 WHERE id='00000000-0000-4000-8000-000000272999';
DO $metadata$ BEGIN
 BEGIN
  PERFORM metadata FROM storage.objects WHERE id='00000000-0000-4000-8000-000000272999';
  INSERT INTO isolated_probe_272 VALUES('metadata','unexpected permission');
 EXCEPTION WHEN insufficient_privilege THEN
  INSERT INTO isolated_probe_272 VALUES('metadata',SQLSTATE);
 END;
END $metadata$;
RESET ROLE;
SELECT is((SELECT value FROM isolated_probe_272 WHERE label='unrelated'),'0',
 'even the isolated RLS owner cannot read an unrelated object without managed provenance');
SELECT is((SELECT value FROM isolated_probe_272 WHERE label='metadata'),'42501',
 'isolated owner has no metadata-column grant');
REVOKE swiftpress_release_receipt_owner FROM postgres GRANTED BY postgres;
-- Verify the default deferred transaction-end guard as well as the immediate
-- failure cases above. This separate eligible order uses the real QR method.
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SET CONSTRAINTS cp03a_receipt_at_transaction_end DEFERRED;
 SELECT public.release_colored_print_order((SELECT order_id FROM cases_272 WHERE label='unrelated'),'654272','qr_scan');
 SET CONSTRAINTS cp03a_receipt_at_transaction_end IMMEDIATE$$,
 'valid QR release also passes the deferred transaction-end receipt guard');
RESET ROLE;
SELECT ok((SELECT o.status='completed' AND r.verification_method='qr_scan' FROM public.orders o
 JOIN public.release_records r ON r.order_id=o.id WHERE o.id=(SELECT order_id FROM cases_272 WHERE label='unrelated')),
 'deferred QR release has its exact completed audit record');
-- Hosted SQL uses CRLF; local replay uses LF. The normalized complete body and
-- definition hashes match. Preserve the complete definition assertion.
SELECT is(md5(replace(pg_get_functiondef('public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure),E'\r\n',E'\n')),
 '176abb8ac7dc043821b2e11a8bcf83e6','accepted release implementation unchanged (line endings normalized)');
SELECT is(md5(pg_get_functiondef('public.cp03a_guard_managed_file_identity()'::regprocedure)),
 '4a221facf6810d910b80f6af3407b5ae','all existing CP03A trigger protections unchanged');
SELECT * FROM finish();
ROLLBACK;
