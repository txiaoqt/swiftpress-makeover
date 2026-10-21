BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(46);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,'public application base-table count includes two MR04 transfer tables');
SELECT is((SELECT count(*) FROM public.services),5::bigint,'exactly five SwiftPress services remain');
SELECT is((SELECT array_agg(code ORDER BY code) FROM public.services WHERE is_active AND allows_walk_in_orders),ARRAY['book_binding','bw_print','colored_print','photo_print']::text[],'Guest sees exactly four eligible services');
SELECT ok((SELECT allows_registered_orders AND NOT allows_walk_in_orders AND NOT requires_afa FROM public.services WHERE code='tarpaulin_printing'),'Tarpaulin remains registered-only and unavailable to Guest');
SELECT is((SELECT array_agg(code ORDER BY code) FROM public.services WHERE is_active AND requires_afa),ARRAY['book_binding','bw_print','colored_print']::text[],'AFA eligibility is exactly B&W, Colored, and Book Binding');
SELECT ok((SELECT NOT requires_afa FROM public.services WHERE code='photo_print'),'Photo remains validation-only without AFA');

SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.create_guest_session(uuid)'::regprocedure,
 'public.validate_guest_access_token(uuid,text)'::regprocedure,
 'public.anchor_guest_session(uuid)'::regprocedure,
 'public.sanitize_guest_session(uuid,public.guest_session_termination_reason)'::regprocedure,
 'public.terminate_expired_guest_sessions()'::regprocedure)),5::bigint,'all Guest session lifecycle functions exist');

SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.create_guest_session(uuid)'::regprocedure,
 'public.validate_guest_access_token(uuid,text)'::regprocedure,
 'public.anchor_guest_session(uuid)'::regprocedure,
 'public.sanitize_guest_session(uuid,public.guest_session_termination_reason)'::regprocedure,
 'public.terminate_expired_guest_sessions()'::regprocedure,
 'public.create_guest_submission(uuid,text,text)'::regprocedure,
 'public.get_guest_submission(uuid,text,uuid)'::regprocedure,
 'public.get_guest_upload_context(uuid,text,uuid)'::regprocedure,
 'public.register_guest_staged_file(uuid,text,text,text)'::regprocedure,
 'public.get_guest_canonical_preview_artifact(uuid,text,uuid)'::regprocedure)
 AND pg_get_userbyid(proowner)='swiftpress_function_owner'
 AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog']),10::bigint,'Guest application RPC owner and search_path are protected');

SELECT is((SELECT count(*) FROM (VALUES
 ('public.create_guest_session(uuid)'::regprocedure),
 ('public.validate_guest_access_token(uuid,text)'::regprocedure),
 ('public.anchor_guest_session(uuid)'::regprocedure),
 ('public.sanitize_guest_session(uuid,public.guest_session_termination_reason)'::regprocedure),
 ('public.terminate_expired_guest_sessions()'::regprocedure),
 ('public.create_guest_submission(uuid,text,text)'::regprocedure),
 ('public.get_guest_submission(uuid,text,uuid)'::regprocedure),
 ('public.get_guest_upload_context(uuid,text,uuid)'::regprocedure),
 ('public.register_guest_staged_file(uuid,text,text,text)'::regprocedure),
 ('public.get_guest_canonical_preview_artifact(uuid,text,uuid)'::regprocedure)
 ) required(signature) WHERE has_function_privilege('service_role',signature,'EXECUTE')),10::bigint,'service_role retains required Guest application RPC execution');

SELECT ok(NOT EXISTS(
 SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl
 WHERE p.oid IN('public.create_guest_session(uuid)'::regprocedure,'public.validate_guest_access_token(uuid,text)'::regprocedure,
 'public.create_guest_submission(uuid,text,text)'::regprocedure,'public.get_guest_upload_context(uuid,text,uuid)'::regprocedure,
 'public.register_guest_staged_file(uuid,text,text,text)'::regprocedure)
 AND acl.grantee=0 AND acl.privilege_type='EXECUTE'),'Guest server RPCs expose no PUBLIC execution fallback');

SELECT ok(NOT has_function_privilege('anon','public.create_guest_session(uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.create_guest_session(uuid)','EXECUTE')
 AND NOT has_function_privilege('anon','public.get_guest_upload_context(uuid,text,uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.get_guest_upload_context(uuid,text,uuid)','EXECUTE'),'anon/authenticated cannot execute server-only Guest RPCs');

SELECT ok(NOT EXISTS(
 SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND p.proname ~ '^(create|get|set|calculate|proceed|queue|claim|complete|release|anchor|sanitize|terminate|validate|register|record)_guest'
 AND (has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE'))
),'all integrated Guest RPC families remain closed to browser roles');

SELECT ok(NOT EXISTS(
 SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) acl
 WHERE n.nspname='public' AND p.proname ~ '^(create|get|set|calculate|proceed|queue|claim|complete|release|anchor|sanitize|terminate|validate|register|record)_guest'
 AND acl.grantee=0 AND acl.privilege_type='EXECUTE'
),'all integrated Guest RPC families remain closed to PUBLIC');

SELECT ok(NOT has_table_privilege('anon','public.guest_sessions','SELECT')
 AND NOT has_table_privilege('anon','public.order_submissions','INSERT')
 AND NOT has_table_privilege('anon','public.order_files','INSERT')
 AND NOT has_table_privilege('authenticated','public.guest_sessions','SELECT')
 AND NOT has_table_privilege('authenticated','public.order_submissions','UPDATE')
 AND NOT has_table_privilege('authenticated','public.order_files','INSERT'),'browser roles retain no direct Guest application-table authority');

SELECT is((SELECT proargnames FROM pg_proc WHERE oid='public.get_guest_upload_context(uuid,text,uuid)'::regprocedure),ARRAY['p_session_id','p_access_token','p_submission_id']::text[],'upload context has final PostgREST argument names');
SELECT is((SELECT proargnames FROM pg_proc WHERE oid='public.register_guest_staged_file(uuid,text,text,text)'::regprocedure),ARRAY['p_session_id','p_access_token','p_object_name','p_original_file_name']::text[],'staged registration has final PostgREST argument names');

SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.get_guest_file_validation_context(uuid)'::regprocedure,
 'public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz)'::regprocedure,
 'public.get_guest_canonical_artifact_state(uuid)'::regprocedure,
 'public.record_guest_canonical_artifact(uuid,text,text)'::regprocedure)
 AND pg_get_userbyid(proowner)='swiftpress_file_validation_owner'
 AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog']),4::bigint,'validation/canonical RPCs retain the protected validation owner');

SELECT ok(has_function_privilege('service_role','public.get_guest_file_validation_context(uuid)','EXECUTE')
 AND has_function_privilege('service_role','public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz)','EXECUTE')
 AND has_function_privilege('service_role','public.record_guest_canonical_artifact(uuid,text,text)','EXECUTE')
 AND NOT has_function_privilege('anon','public.record_guest_canonical_artifact(uuid,text,text)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.record_guest_canonical_artifact(uuid,text,text)','EXECUTE'),'validation and canonical mutation remain service-only');

SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.queue_guest_file_analysis(uuid)'::regprocedure,
 'public.get_guest_file_analysis_state(uuid)'::regprocedure,
 'public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure,
 'public.get_guest_canonical_analysis_artifact(uuid)'::regprocedure,
 'public.get_guest_file_analysis_results(uuid,text,uuid)'::regprocedure,
 'public.complete_guest_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)'::regprocedure,
 'public.release_guest_file_analysis_attempt(uuid,text)'::regprocedure)
 AND pg_get_userbyid(proowner)='swiftpress_file_analysis_owner'
 AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog']),7::bigint,'Guest queue/read/completion/release RPCs retain the protected AFA owner');

SELECT ok(has_function_privilege('service_role','public.queue_guest_file_analysis(uuid)','EXECUTE')
 AND has_function_privilege('service_role','public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)','EXECUTE')
 AND has_function_privilege('service_role','public.complete_guest_file_analysis_attempt(uuid,text,integer,jsonb,jsonb)','EXECUTE')
 AND has_function_privilege('service_role','public.release_guest_file_analysis_attempt(uuid,text)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.complete_guest_file_analysis(uuid,integer,jsonb,jsonb)','EXECUTE'),'worker completion remains behind the attempt-token RPC');

SELECT ok(position('GREATEST(attempt_count - 1, 0)' IN (SELECT prosrc FROM pg_proc WHERE oid='public.release_guest_file_analysis_attempt(uuid,text)'::regprocedure))>0
 AND (SELECT pg_get_userbyid(proowner)='swiftpress_file_analysis_owner' AND prosecdef AND proconfig @> ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.release_registered_customer_file_analysis_attempt(uuid,text)'::regprocedure),'Guest durable release uses safe retry accounting while the Registered release boundary remains protected');
SELECT ok(position('bw-printable-visual-v8' IN (SELECT prosrc FROM pg_proc WHERE oid='public.get_guest_bw_print_analysis_results(uuid,text,uuid)'::regprocedure))>0,'Guest B&W detail read requires bw-printable-visual-v8');
SELECT ok(position('colored-printable-color-v5' IN (SELECT prosrc FROM pg_proc WHERE oid='public.get_guest_colored_print_analysis_results(uuid,text,uuid)'::regprocedure))>0,'Guest Colored detail read requires colored-printable-color-v5');
SELECT ok(position('colored-printable-color-v5' IN (SELECT prosrc FROM pg_proc WHERE oid='public.get_colored_print_configuration_engine(uuid,uuid,uuid)'::regprocedure))>0
 AND position('colored-printable-color-v5' IN (SELECT prosrc FROM pg_proc WHERE oid='public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure))>0,'Colored configuration engines require the frozen v5 identity');

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_function_owner;

SELECT throws_ok(
 $$SELECT public.book_binding_submission_engine('preview','00000000-0000-4000-8000-000000160901','00000000-0000-4000-8000-000000160902',NULL,NULL)$$,
 '22023','SwiftPress Book Binding engine input is invalid',
 'Book Binding internal engine rejects a Registered actor shape before row access');
SELECT throws_ok(
 $$SELECT public.get_bw_print_configuration_engine('00000000-0000-4000-8000-000000160901','00000000-0000-4000-8000-000000160902',NULL)$$,
 '22023','SwiftPress B&W engine input is invalid',
 'B&W internal engine rejects a Registered actor shape before row access');
SELECT throws_ok(
 $$SELECT public.get_colored_print_configuration_engine('00000000-0000-4000-8000-000000160901','00000000-0000-4000-8000-000000160902',NULL)$$,
 '22023','SwiftPress Colored engine input is invalid',
 'Colored internal engine rejects a Registered actor shape before row access');
SELECT throws_ok(
 $$SELECT public.get_photo_print_configuration_engine('00000000-0000-4000-8000-000000160901','00000000-0000-4000-8000-000000160902',NULL,NULL)$$,
 '22023','SwiftPress Photo engine input is invalid',
 'Photo internal engine rejects a Registered actor shape before row access');

RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

SELECT is((SELECT count(*) FROM pg_policy p
 JOIN pg_class c ON c.oid=p.polrelid
 WHERE p.polname ~ '(book_binding_engine|bw_configuration_engine|bw_cost_engine|bw_engine|colored_configuration_engine|colored_cost_engine|photo_actor_engine|photo_cost_engine)'
   AND lower(COALESCE(pg_get_expr(p.polqual,p.polrelid),'')||' '||COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'')) LIKE '%walk_in%'
   AND lower(COALESCE(pg_get_expr(p.polqual,p.polrelid),'')||' '||COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'')) LIKE '%customer_id%'
   AND lower(COALESCE(pg_get_expr(p.polqual,p.polrelid),'')||' '||COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'')) LIKE '%guest_session_id%'
   AND lower(COALESCE(pg_get_expr(p.polqual,p.polrelid),'')||' '||COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'')) NOT LIKE '%registered%'),32::bigint,
 'all 32 commercial-engine policies are Walk-In scoped and expose no Registered-row predicate');

SELECT is((SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname=ANY(ARRAY[
 'get_guest_book_binding_configuration','set_guest_book_binding_configuration','calculate_guest_book_binding_cost','get_guest_book_binding_cost_preview','proceed_guest_book_binding_submission',
 'get_guest_bw_print_configuration','set_guest_bw_print_configuration','calculate_guest_bw_print_cost','get_guest_bw_print_cost_preview','proceed_guest_bw_print_submission',
 'get_guest_colored_print_configuration','set_guest_colored_print_configuration','calculate_guest_colored_print_cost','get_guest_colored_print_cost_preview','proceed_guest_colored_print_submission',
 'get_guest_photo_print_configuration','set_guest_photo_print_configuration','calculate_guest_photo_print_cost','get_guest_photo_print_cost_preview','proceed_guest_photo_print_submission'
 ]) AND pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef
 AND proconfig @> ARRAY['search_path=pg_catalog'] AND has_function_privilege('service_role',oid,'EXECUTE')),20::bigint,'all Guest configuration/cost/Proceed wrappers have the protected owner and service-only gateway');

SELECT is((SELECT count(*) FROM (VALUES
 ('public.get_registered_customer_book_binding_configuration(uuid)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.set_registered_customer_book_binding_configuration(uuid,public.paper_size,integer,smallint,smallint)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_book_binding_cost_preview(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.proceed_registered_customer_book_binding_submission(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_bw_print_configuration(uuid)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.calculate_registered_customer_bw_print_cost(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_bw_print_cost_preview(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.proceed_registered_customer_bw_print_submission(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_colored_print_configuration(uuid)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.calculate_registered_customer_colored_print_cost(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_colored_print_cost_preview(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.proceed_registered_customer_colored_print_submission(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_photo_print_configuration(uuid)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text)'::regprocedure,'swiftpress_customer_configuration_owner'),
 ('public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.get_registered_customer_photo_print_cost_preview(uuid)'::regprocedure,'swiftpress_registered_order_owner'),
 ('public.proceed_registered_customer_photo_print_submission(uuid)'::regprocedure,'swiftpress_registered_order_owner')
 ) expected(signature,owner_name)
 JOIN pg_proc p ON p.oid=expected.signature
 WHERE pg_get_userbyid(p.proowner)=expected.owner_name
   AND p.prosecdef AND p.proconfig @> ARRAY['search_path=pg_catalog']
   AND has_function_privilege('authenticated',p.oid,'EXECUTE')
   AND NOT has_function_privilege('anon',p.oid,'EXECUTE')
   AND NOT has_function_privilege('service_role',p.oid,'EXECUTE')),20::bigint,'all Registered service wrappers retain baseline ownership, security, and ACLs');

SELECT ok((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.get_registered_customer_tarpaulin_configuration(uuid)'::regprocedure,
 'public.calculate_registered_customer_tarpaulin_cost(uuid)'::regprocedure,
 'public.proceed_registered_customer_tarpaulin_submission(uuid)'::regprocedure))=3
 AND NOT EXISTS (
   SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname=ANY(ARRAY[
     'prepare_payment_engine','get_payment_state_engine','attach_paymongo_checkout_engine',
     'confirm_paymongo_payment_engine'
   ])
 ),'Registered Tarpaulin behavior remains present and rejected actor-neutral Guest payment engines remain absent');

SELECT ok(NOT has_table_privilege('service_role','public.file_analyses','SELECT')
 AND NOT has_table_privilege('service_role','public.file_analyses','INSERT')
 AND NOT has_table_privilege('service_role','public.file_analyses','UPDATE')
 AND NOT has_table_privilege('service_role','public.file_analyses','DELETE'),'Branch Admin AFA closure remains intact on file_analyses');
SELECT ok(NOT has_table_privilege('service_role','public.file_page_analyses','SELECT')
 AND NOT has_table_privilege('service_role','public.file_page_analyses','INSERT')
 AND NOT has_table_privilege('service_role','public.file_page_analyses','UPDATE')
 AND NOT has_table_privilege('service_role','public.file_page_analyses','DELETE'),'Branch Admin AFA closure remains intact on file_page_analyses');

SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE')
 AND NOT has_schema_privilege('swiftpress_file_validation_owner','public','CREATE')
 AND NOT has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE')
 AND NOT has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE')
 AND NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'temporary protected-owner schema CREATE privileges are revoked');

SELECT ok(NOT EXISTS(
 SELECT 1 FROM pg_auth_members m
 WHERE m.roleid IN(
   'swiftpress_function_owner'::regrole,'swiftpress_file_validation_owner'::regrole,
   'swiftpress_file_analysis_owner'::regrole,'swiftpress_customer_configuration_owner'::regrole,
   'swiftpress_registered_order_owner'::regrole)
 AND (
   m.inherit_option
   OR m.set_option
   OR (m.admin_option AND m.grantor<>'supabase_admin'::regrole)
   OR m.member IN('anon'::regrole,'authenticated'::regrole,'service_role'::regrole)
 )
),'protected-owner memberships are non-inheritable and non-settable, creator ADMIN is Supabase-granted, and browser/app roles are excluded');

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000160001','Guest Integration 160','QA',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000160001';
CREATE TEMP TABLE guest_160(session_id uuid,access_token text,expires_at timestamptz);
INSERT INTO guest_160 SELECT * FROM public.create_guest_session('00000000-0000-4000-8000-000000160001');

CREATE TEMP TABLE guest_release_160(submission_id uuid,file_id uuid,analysis_id uuid,response jsonb);
DO $release_fixture$
DECLARE g record;s uuid;f uuid;a uuid;object_path text;
BEGIN
 SELECT * INTO g FROM guest_160;
 s:=public.create_guest_submission(g.session_id,g.access_token,'book_binding');
 object_path:=format('walk-in/%s/%s/1',g.session_id,s);
 f:=gen_random_uuid();
 INSERT INTO public.order_files(
   id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
   extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,
   original_object_path,page_count,validation_status
 ) VALUES(
   f,s,1,'walk_in_temporary','Release-160.pdf','application/pdf','pdf',1024,
   repeat('a',64),repeat('a',64),'order-files',object_path,1,'valid'
 );
 a:=gen_random_uuid();
 INSERT INTO public.file_analyses(id,file_id,service_code,status)
 VALUES(a,f,'book_binding','queued');
 UPDATE public.file_analyses SET status='processing',engine_version='release-160',started_at=clock_timestamp(),error_code='retryable',error_message='Prior retry',worker_id='release-160',lease_expires_at=clock_timestamp()+interval '120 seconds',attempt_count=2 WHERE id=a;
 INSERT INTO guest_release_160 VALUES(s,f,a,NULL);
END;
$release_fixture$;

SELECT lives_ok($$UPDATE guest_release_160 SET response=public.release_guest_file_analysis_attempt(analysis_id,' release-160 ')$$,'Guest normal durable release executes');
SELECT ok((SELECT status='queued' AND worker_id IS NULL AND lease_expires_at IS NULL AND engine_version IS NULL AND started_at IS NULL AND completed_at IS NULL AND error_code IS NULL AND error_message IS NULL AND attempt_count=1 FROM public.file_analyses WHERE id=(SELECT analysis_id FROM guest_release_160)),'Guest normal release clears worker ownership, lease, and transient attempt state');
UPDATE public.order_submissions SET status='expired' WHERE id=(SELECT submission_id FROM guest_release_160);
UPDATE public.file_analyses SET status='processing',worker_id='release-160',lease_expires_at=clock_timestamp()+interval '120 seconds',engine_version='terminal-release-160',started_at=clock_timestamp(),completed_at=NULL,error_code=NULL,error_message=NULL WHERE id=(SELECT analysis_id FROM guest_release_160);
SELECT lives_ok($$UPDATE guest_release_160 SET response=public.release_guest_file_analysis_attempt(analysis_id,'release-160')$$,'Guest expired durable release executes');
SELECT ok((SELECT status='failed' AND error_code='canceled' AND error_message='Active order canceled by customer.' AND completed_at IS NOT NULL AND worker_id IS NULL AND lease_expires_at IS NULL AND engine_version='terminal-release-160' AND started_at IS NOT NULL AND attempt_count=1 FROM public.file_analyses WHERE id=(SELECT analysis_id FROM guest_release_160)),'Guest expired release clears ownership and lease while preserving terminal engine/start evidence');

SELECT ok((SELECT expires_at BETWEEN clock_timestamp()+interval '29 minutes' AND clock_timestamp()+interval '31 minutes' FROM guest_160),'new OPEN Guest session has a 30-minute ordering window');
SELECT ok((SELECT s.access_token_hash<>g.access_token AND s.access_token_hash=extensions.crypt(g.access_token,s.access_token_hash) FROM public.guest_sessions s JOIN guest_160 g ON g.session_id=s.id),'Guest bearer token is stored only as an adaptive hash');
SELECT is((SELECT public.validate_guest_access_token(session_id,access_token)->>'branch_id' FROM guest_160),'00000000-0000-4000-8000-000000160001','server token validation resolves the branch-fixed session');

CREATE TEMP TABLE guest_anchor_160(session_id uuid,access_token text,expires_at timestamptz);
INSERT INTO guest_anchor_160 SELECT * FROM public.create_guest_session('00000000-0000-4000-8000-000000160001');
DO $setup$
DECLARE v_session_id uuid;
BEGIN
 SELECT session_id INTO v_session_id FROM guest_anchor_160;
 PERFORM public.anchor_guest_session(v_session_id);
END;
$setup$;
SELECT ok((SELECT s.fallback_expires_at BETWEEN s.anchored_at+interval '71 hours 59 minutes' AND s.anchored_at+interval '72 hours 1 minute'
 FROM public.guest_sessions s JOIN guest_anchor_160 g ON g.session_id=s.id),'ANCHORED lifecycle establishes a 72-hour fallback');

SELECT lives_ok($$SELECT public.create_guest_submission(session_id,access_token,service_code)
 FROM guest_160 CROSS JOIN(VALUES('bw_print'),('colored_print'),('book_binding'),('photo_print')) eligible(service_code)$$,'all four eligible Guest services create drafts');

SELECT throws_ok($$SELECT public.create_guest_submission(session_id,access_token,'tarpaulin_printing') FROM guest_160$$,'55000','SwiftPress service is unavailable for Guest ordering','Guest Tarpaulin creation is explicitly rejected');

SELECT * FROM finish();
ROLLBACK;
