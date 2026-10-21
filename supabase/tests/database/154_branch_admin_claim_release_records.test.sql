BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(84);

SELECT is((SELECT count(*)::integer FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END),'schema count matches the explicit pre-MR04 or integrated stage');
SELECT has_function('public','suppress_registered_notification_for_walk_in_completed',ARRAY[]::text[],'Completed compatibility function exists');
SELECT has_function('public','throttle_branch_admin_claim_verification',ARRAY[]::text[],'claim throttle exists');
SELECT has_function('public','get_branch_admin_release_records',ARRAY['integer'],'release-record reader exists');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.notifications'::regclass AND tgname='suppress_registered_notification_for_walk_in_completed' AND NOT tgisinternal AND (tgtype&2)=2 AND (tgtype&4)=4),'Completed compatibility trigger is BEFORE INSERT');
SELECT is((SELECT attnotnull FROM pg_attribute WHERE attrelid='public.notifications'::regclass AND attname='customer_id'),true,'notification customer remains NOT NULL');

SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_release_records(integer)'::regprocedure),'postgres','reader uses the Human-approved postgres exception');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.get_branch_admin_release_records(integer)'::regprocedure),true,'reader is SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.get_branch_admin_release_records(integer)'::regprocedure),'s','reader is STABLE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_admin_release_records(integer)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'reader has exact safe search path');
SELECT is((SELECT lanname FROM pg_proc p JOIN pg_language l ON l.oid=p.prolang WHERE p.oid='public.get_branch_admin_release_records(integer)'::regprocedure),'plpgsql','reader is PL/pgSQL');
SELECT ok(pg_get_functiondef('public.get_branch_admin_release_records(integer)'::regprocedure) NOT LIKE '%EXECUTE %','reader has no dynamic SQL');
SELECT ok(pg_get_functiondef('public.get_branch_admin_release_records(integer)'::regprocedure) LIKE '%release_record.branch_id = v_branch_id%','reader contains mandatory branch predicate');
SELECT ok(pg_get_functiondef('public.get_branch_admin_release_records(integer)'::regprocedure) NOT LIKE '%token_fingerprint%','reader does not project token fingerprints');
SELECT ok(pg_get_functiondef('public.get_branch_admin_release_records(integer)'::regprocedure) NOT LIKE '%page_record.metadata%','reader does not project metadata');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_release_records(integer)','EXECUTE'),'authenticated may enter reader role gate');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_release_records(integer)','EXECUTE'),'anon cannot execute reader');
SELECT ok(NOT has_function_privilege('service_role','public.get_branch_admin_release_records(integer)','EXECUTE'),'service role cannot execute reader');

SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.suppress_registered_notification_for_walk_in_completed()'::regprocedure),false,'Completed trigger function is SECURITY INVOKER');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.suppress_registered_notification_for_walk_in_completed()'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'Completed trigger has safe search path');
SELECT ok(NOT has_function_privilege('authenticated','public.suppress_registered_notification_for_walk_in_completed()','EXECUTE'),'trigger function has no authenticated execution');
SELECT ok(NOT has_function_privilege('service_role','public.suppress_registered_notification_for_walk_in_completed()','EXECUTE'),'trigger function has no service execution');

SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.throttle_branch_admin_claim_verification()'::regprocedure),false,'throttle is SECURITY INVOKER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.throttle_branch_admin_claim_verification()'::regprocedure),'v','throttle is VOLATILE');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.throttle_branch_admin_claim_verification()'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'throttle has safe search path');
SELECT ok(has_function_privilege('authenticated','public.throttle_branch_admin_claim_verification()','EXECUTE'),'authenticated may enter throttle role gate');
SELECT ok(NOT has_function_privilege('anon','public.throttle_branch_admin_claim_verification()','EXECUTE'),'anon cannot execute throttle');
SELECT ok(pg_get_functiondef('public.throttle_branch_admin_claim_verification()'::regprocedure) LIKE '%pg_try_advisory_xact_lock%','throttle uses a transaction advisory lock');
SELECT ok(pg_get_functiondef('public.throttle_branch_admin_claim_verification()'::regprocedure) LIKE '%:claim-verification%','throttle lock is claim-verification scoped');
SELECT ok(pg_get_functiondef('public.throttle_branch_admin_claim_verification()'::regprocedure) LIKE '%pg_sleep(1%','throttle holds an accepted attempt for about one second');
SELECT ok(pg_get_functiondef('public.throttle_branch_admin_claim_verification()'::regprocedure) NOT SIMILAR TO '%(INSERT|UPDATE|DELETE)[[:space:]]+INTO?%','throttle contains no table DML');

SELECT ok(NOT pg_has_role('postgres','swiftpress_registered_order_owner','SET'),'protected release owner SET relationship remains closed');
SELECT ok(NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected release owner schema CREATE remains closed');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='postgres'::regrole AND roleid='swiftpress_registered_order_owner'::regrole AND admin_option AND grantor<>'supabase_admin'::regrole),'SwiftPress adds no ADMIN OPTION grant for the protected release owner');
SELECT is((SELECT count(*)::integer FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('get_branch_admin_release_records','throttle_branch_admin_claim_verification','suppress_registered_notification_for_walk_in_completed') AND prosecdef AND pg_get_userbyid(proowner)='postgres'),1,'postgres SECURITY DEFINER exception is limited to the reader');

SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.release_bw_print_order(uuid,text,verification_method)'::regprocedure),'swiftpress_registered_order_owner','B&W release owner unchanged');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.release_colored_print_order(uuid,text,verification_method)'::regprocedure),'swiftpress_registered_order_owner','Colored release owner unchanged');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.release_book_binding_order(uuid,text,verification_method)'::regprocedure),'swiftpress_registered_order_owner','Book release owner unchanged');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.release_photo_print_order(uuid,text,verification_method)'::regprocedure),'swiftpress_registered_order_owner','Photo release owner unchanged');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.release_tarpaulin_order(uuid,text,verification_method)'::regprocedure),'swiftpress_registered_order_owner','Tarpaulin release owner unchanged');
SELECT is(md5(pg_get_functiondef('public.release_bw_print_order(uuid,text,verification_method)'::regprocedure)),'94420bb79f10cd30d0b8c78bfdeceb24','B&W release definition unchanged');
SELECT is(md5(pg_get_functiondef('public.release_colored_print_order(uuid,text,verification_method)'::regprocedure)),'4d15a4af3244a0c4a688d8c4aa71c399','Colored release definition unchanged');
SELECT is(md5(pg_get_functiondef('public.release_book_binding_order(uuid,text,verification_method)'::regprocedure)),'04cc38507b3a925a575e992320fba7ce','Book release definition unchanged');
SELECT is(md5(pg_get_functiondef('public.release_photo_print_order(uuid,text,verification_method)'::regprocedure)),'d6cb6a7bc8cc76b92c2a5b633eb6c0df','Photo release definition unchanged');
SELECT is(md5(pg_get_functiondef('public.release_tarpaulin_order(uuid,text,verification_method)'::regprocedure)),'b7065a182c289c2572c310e60a7873a7','Tarpaulin release definition unchanged');
SELECT ok(NOT has_table_privilege('authenticated','public.release_records','SELECT'),'authenticated has no direct release-record SELECT');
SELECT ok(NOT has_table_privilege('authenticated','public.claim_tokens','SELECT'),'authenticated has no direct claim-token SELECT');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.release_records'::regclass AND tgname='prevent_append_only_mutation'),'release records remain append-only');
SELECT has_function('public','suppress_registered_notification_for_walk_in_ready',ARRAY[]::text[],'BA-3 Ready compatibility remains installed');

CREATE TEMP TABLE ba5_fixture(branch_id uuid, admin_id uuid, customer_id uuid, walk_order uuid, registered_order uuid, cross_branch uuid, cross_order uuid, super_admin_id uuid);
GRANT SELECT ON ba5_fixture TO authenticated, swiftpress_registered_order_owner;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;

DO $fixture$
DECLARE b uuid:=gen_random_uuid(); b2 uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); g2 uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); o uuid:=gen_random_uuid(); o2 uuid:=gen_random_uuid(); sa uuid;
BEGIN
  INSERT INTO public.branches(id,name,address,is_active) VALUES(b,'BA5 Branch','Test',true),(b2,'BA5 Other','Test',true);
  UPDATE public.branches SET operating_hours=(
    SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
    FROM generate_series(1,7) day
  ) WHERE id=b OR id=b2;
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
    (a,'authenticated','authenticated','admin@ba5.invalid','',now(),'{}','{}',now(),now()),
    (c,'authenticated','authenticated','customer@ba5.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(a,'BA5 Admin','branch_admin',b,true),(c,'BA5 Customer','customer',NULL,true);
  SELECT id INTO sa FROM public.profiles WHERE role='super_admin' AND is_active;
  IF sa IS NULL THEN
    sa:='00000000-0000-0000-0000-000000154999';
    INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(sa,'authenticated','authenticated','super@ba5.invalid','',now(),'{}','{}',now(),now());
    INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(sa,'BA5 Super','super_admin',NULL,true);
  END IF;
  INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at) VALUES(g,b,'BA5-G','open',now()+interval '1 hour'),(g2,b2,'BA5-G2','open',now()+interval '1 hour');
  INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at) VALUES
    (s,b,g,'bw_print','walk_in','payment_pending','a4',1,1,10,10,'{}',now()),
    (s2,b2,g2,'bw_print','walk_in','payment_pending','a4',1,1,10,10,'{}',now());
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at) VALUES
    (o,'BA5-OWN',s,b,g,'bw_print','walk_in','completed','standard',1,'a4',1,10,'Walk-in','B&W Print','{}',now()-interval '1 hour',now()-interval '50 min',now()-interval '40 min',now()-interval '30 min',now()-interval '20 min'),
    (o2,'BA5-CROSS',s2,b2,g2,'bw_print','walk_in','completed','standard',1,'a4',1,10,'Other Walk-in','B&W Print','{}',now()-interval '1 hour',now()-interval '50 min',now()-interval '40 min',now()-interval '30 min',now()-interval '20 min');
  INSERT INTO ba5_fixture VALUES(b,a,c,o,NULL,b2,o2,sa);
END;$fixture$;

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;

INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
SELECT f.walk_order,f.branch_id,'order_released','pin_entry',f.admin_id,'BA5-OWN','Walk-in','walk_in','fixture-'||n,'{"service_code":"bw_print","secret":"must-not-leak"}',now()-make_interval(secs=>n) FROM ba5_fixture f,generate_series(1,30) n;
INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
SELECT cross_order,cross_branch,'order_released','qr_scan',admin_id,'BA5-CROSS','Other Walk-in','walk_in','cross-secret','{"secret":"must-not-leak"}',now() FROM ba5_fixture;

-- Build the runtime orders before this test first mutates request.jwt.claims.
-- This matches trusted owner-run order materialization while every trigger stays live.
CREATE TEMP TABLE ba5_walkin_runtime(
  service_code text PRIMARY KEY,
  guest_id uuid NOT NULL,
  submission_id uuid NOT NULL,
  order_id uuid NOT NULL,
  claim_pin text NOT NULL,
  verification_method public.verification_method NOT NULL
);
GRANT SELECT ON ba5_walkin_runtime TO authenticated;
INSERT INTO ba5_walkin_runtime(service_code,guest_id,submission_id,order_id,claim_pin,verification_method) VALUES
  ('bw_print','00000000-0000-0000-0000-000000154401','00000000-0000-0000-0000-000000154411','00000000-0000-0000-0000-000000154421','654101','pin_entry'),
  ('colored_print','00000000-0000-0000-0000-000000154402','00000000-0000-0000-0000-000000154412','00000000-0000-0000-0000-000000154422','654102','qr_scan'),
  ('book_binding','00000000-0000-0000-0000-000000154403','00000000-0000-0000-0000-000000154413','00000000-0000-0000-0000-000000154423','654103','pin_entry'),
  ('photo_print','00000000-0000-0000-0000-000000154404','00000000-0000-0000-0000-000000154414','00000000-0000-0000-0000-000000154424','654104','qr_scan');
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
SELECT runtime.guest_id,fixture.branch_id,'BA5-RUNTIME-'||runtime.service_code,'open',now()+interval '1 hour'
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture;
INSERT INTO public.order_submissions(
  id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,
  subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,configuration_locked_at
)
SELECT runtime.submission_id,fixture.branch_id,runtime.guest_id,runtime.service_code,'walk_in','converted',
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,
  1,CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 1 END,10,0,0,10,
  CASE WHEN runtime.service_code='bw_print' THEN pg_catalog.jsonb_build_object(
    'version',4,'service_code','bw_print','algorithm_version','bw-printable-visual-v8',
    'total_pages_per_copy',1,'copies',1,'locked_at',now(),'locked_total_amount','10.00',
    'files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-0000-0000-000000154431','page_count',1)),
    'page_analyses',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'file_id','00000000-0000-0000-0000-000000154431','page_number',1,'tier_code','bw_minimum',
      'black_coverage_pct',5,'analysis_payload',pg_catalog.jsonb_build_object(
        'algorithm_version','bw-printable-visual-v8','is_blank',false))),
    'finishing_items','[]'::jsonb)
  WHEN runtime.service_code='colored_print' THEN pg_catalog.jsonb_build_object(
    'version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5',
    'branch_id',fixture.branch_id,'paper_size','a4','paper_stock',NULL,
    'paper_stock_display_name','Standard Bond','copies',1,
    'locked_at',now(),'locked_total_amount','10.00','source_pages_per_copy',1,
    'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',0,
    'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',1,
    'subtotal_amount',10.00,'finishing_amount',0.00,'total_amount',10.00,
    'files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'file_id','00000000-0000-0000-0000-000000154432',
      'file_sequence',1,'original_file_name','ba5-colored-runtime.pdf',
      'sha256_hex',repeat('c',64),'page_count',1,
      'analysis_id','00000000-0000-0000-0000-000000154442',
      'analysis_engine_version','colored-printable-color-v5',
      'analysis_completed_at',now(),
      'canonical_artifact_contract',1,'canonical_mime_type','application/pdf',
      'canonical_sha256_hex',repeat('c',64),
      'canonical_object_identity_sha256',pg_catalog.encode(extensions.digest(
        pg_catalog.convert_to('order-files','UTF8')||pg_catalog.decode('00','hex')||
        pg_catalog.convert_to('walk-in/ba5/colored-runtime.pdf','UTF8'),'sha256'),'hex'),
      'canonical_page_count',1)),
    'page_analyses',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'file_id','00000000-0000-0000-0000-000000154432',
      'file_sequence',1,'page_number',1,'tier_code','colored_minimum',
      'black_coverage_pct',0,'colored_coverage_pct',5,
      'colored_pricing_coverage_pct',5,
      'analysis_payload',pg_catalog.jsonb_build_object(
        'algorithm_version','colored-printable-color-v5',
        'page_classification','ACTUAL_COLOR','is_blank',false,
        'pricing_family','colored','commercial_coverage_pct',5,
        'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
        'color_detection_state','DETECTED','visual_surcharge_tier',NULL,
        'logo_state','NOT_DETECTED','visual_only',false))),
    'finishing_items','[]'::jsonb)
  WHEN runtime.service_code='book_binding' THEN '{"total_pages_per_copy":1}'::jsonb
  WHEN runtime.service_code='photo_print' THEN pg_catalog.jsonb_build_object(
    'photo_configuration',pg_catalog.jsonb_build_object(
          'mode','package','sets_or_pieces',1,'option_code','package_2x2',
          'total_physical_pieces',4,
          'components',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
            'size_code','2x2','quantity',4,'total_quantity',4))))
  ELSE '{}'::jsonb END,now()
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture;
INSERT INTO public.orders(
  id,order_reference,submission_id,branch_id,guest_session_id,service_code,order_type,status,queue_lane,
  quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,
  customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,
  created_at,confirmed_at,processing_started_at,ready_at
)
SELECT runtime.order_id,'BA5-WALKIN-'||runtime.service_code,runtime.submission_id,fixture.branch_id,runtime.guest_id,
  runtime.service_code,'walk_in','ready_for_claiming','standard',1,
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 1 END,10,
  runtime.service_code='photo_print','Walk-in Customer',
  CASE runtime.service_code WHEN 'bw_print' THEN 'B&W Print' WHEN 'colored_print' THEN 'Colored Print'
    WHEN 'book_binding' THEN 'Book Binding' ELSE 'Photo Print' END,
  CASE runtime.service_code
    WHEN 'bw_print' THEN pg_catalog.jsonb_build_object(
      'version',4,'service_code','bw_print','algorithm_version','bw-printable-visual-v8',
      'total_pages_per_copy',1,'copies',1,'locked_at',now(),'locked_total_amount','10.00',
      'files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-0000-0000-000000154431','page_count',1)),
      'page_analyses',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
        'file_id','00000000-0000-0000-0000-000000154431','page_number',1,'tier_code','bw_minimum',
        'black_coverage_pct',5,'analysis_payload',pg_catalog.jsonb_build_object(
          'algorithm_version','bw-printable-visual-v8','is_blank',false))),
      'finishing_items','[]'::jsonb)
    WHEN 'colored_print' THEN (
      SELECT submission.calculation_snapshot FROM public.order_submissions submission
      WHERE submission.id=runtime.submission_id)
    WHEN 'book_binding' THEN '{"total_pages_per_copy":1}'::jsonb
    WHEN 'photo_print' THEN (
      SELECT pg_catalog.jsonb_build_object(
        'photo_configuration',pg_catalog.jsonb_build_object(
          'mode','package','sets_or_pieces',1,'option_code','package_2x2',
          'total_physical_pieces',4,
          'components',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
            'size_code','2x2','quantity',4,'total_quantity',4))),
        'inventory_usage',pg_catalog.jsonb_build_object(
          'is_provisional',true,'consumption_basis','per_printed_piece',
          'inventory_item_id',item.id,'inventory_item_code',item.code,
          'quantity_per_unit',0.2000,
          'usage_rule_id',(SELECT rule.id FROM public.inventory_usage_rules rule
            WHERE rule.service_code='photo_print' AND rule.inventory_item_id=item.id AND rule.is_active LIMIT 1)))
      FROM public.inventory_items item WHERE item.code='a4_matte_photo_paper' AND item.is_active
    )
    ELSE '{}'::jsonb
  END,
  now()-interval '40 minutes',now()-interval '30 minutes',now()-interval '20 minutes',now()-interval '10 minutes'
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba5_fixture),true); SET LOCAL ROLE authenticated;
SELECT lives_ok('SELECT public.throttle_branch_admin_claim_verification()','active assigned Branch Admin passes the bounded throttle');
SELECT is((public.get_branch_admin_release_records(1)->>'total_count')::integer,30,'reader counts only assigned-branch rows');
SELECT is(jsonb_array_length(public.get_branch_admin_release_records(1)->'items'),25,'reader limits page one to 25 rows');
SELECT is(jsonb_array_length(public.get_branch_admin_release_records(2)->'items'),5,'reader returns remaining rows on page two');
SELECT ok(NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_branch_admin_release_records(1)->'items') x WHERE x->>'order_reference'='BA5-CROSS'),'cross-branch records are absent');
SELECT ok((SELECT bool_and(current_occurred >= next_occurred) FROM (SELECT (x->>'occurred_at')::timestamptz AS current_occurred,lead((x->>'occurred_at')::timestamptz) OVER () AS next_occurred FROM jsonb_array_elements(public.get_branch_admin_release_records(1)->'items') x) ordered WHERE next_occurred IS NOT NULL),'records are newest first');
SELECT ok(NOT (public.get_branch_admin_release_records(1)::text LIKE ANY(ARRAY['%token_fingerprint%','%metadata%','%cross-secret%','%must-not-leak%'])),'reader JSON exposes no secret fields or fixture secrets');
SELECT is((public.get_branch_admin_release_records(0)->>'current_page')::integer,1,'reader normalizes invalid page to page one'); RESET ROLE;

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',customer_id,'role','authenticated')::text FROM ba5_fixture),true); SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.throttle_branch_admin_claim_verification()','42501',NULL,'customer is denied by throttle');
SELECT throws_ok('SELECT public.get_branch_admin_release_records(1)','42501',NULL,'customer is denied'); RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',super_admin_id,'role','authenticated')::text FROM ba5_fixture),true); SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_admin_release_records(1)','42501',NULL,'Super Admin is denied'); RESET ROLE;

CREATE FUNCTION public.ba5_test_walk_in_completed_notification(p_order_id uuid) RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(NULL,p_order_id,'completed','Completed','Completed','{}'); $f$;
GRANT EXECUTE ON FUNCTION public.ba5_test_walk_in_completed_notification(uuid) TO authenticated;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba5_fixture),true); SET LOCAL ROLE authenticated;
SELECT public.ba5_test_walk_in_completed_notification((SELECT walk_order FROM ba5_fixture));
RESET ROLE;
SELECT is((SELECT count(*) FROM public.notifications n,ba5_fixture f WHERE n.order_id=f.walk_order),0::bigint,'canonical Walk-in Completed notification is suppressed');

CREATE FUNCTION public.ba5_test_malformed_completed_notification() RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(NULL,NULL,'completed','Malformed','Malformed','{}'); $f$;
SELECT throws_ok('SELECT public.ba5_test_malformed_completed_notification()','23502',NULL,'malformed NULL-customer Completed notification still fails');

-- Runtime evidence: each canonical Standard Walk-in order crosses its real
-- service release engine while the BA-5 Completed compatibility trigger is live.
CREATE TEMP TABLE IF NOT EXISTS ba5_walkin_runtime(
  service_code text PRIMARY KEY,
  guest_id uuid NOT NULL,
  submission_id uuid NOT NULL,
  order_id uuid NOT NULL,
  claim_pin text NOT NULL,
  verification_method public.verification_method NOT NULL
);
GRANT SELECT ON ba5_walkin_runtime TO authenticated;

INSERT INTO ba5_walkin_runtime(service_code,guest_id,submission_id,order_id,claim_pin,verification_method) VALUES
  ('bw_print','00000000-0000-0000-0000-000000154401','00000000-0000-0000-0000-000000154411','00000000-0000-0000-0000-000000154421','654101','pin_entry'),
  ('colored_print','00000000-0000-0000-0000-000000154402','00000000-0000-0000-0000-000000154412','00000000-0000-0000-0000-000000154422','654102','qr_scan'),
  ('book_binding','00000000-0000-0000-0000-000000154403','00000000-0000-0000-0000-000000154413','00000000-0000-0000-0000-000000154423','654103','pin_entry'),
  ('photo_print','00000000-0000-0000-0000-000000154404','00000000-0000-0000-0000-000000154414','00000000-0000-0000-0000-000000154424','654104','qr_scan')
ON CONFLICT(service_code) DO NOTHING;

SELECT set_config('request.jwt.claims','',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
SELECT runtime.guest_id,fixture.branch_id,'BA5-RUNTIME-'||runtime.service_code,'open',now()+interval '1 hour'
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture
WHERE NOT EXISTS(SELECT 1 FROM public.guest_sessions existing WHERE existing.id=runtime.guest_id);

INSERT INTO public.order_submissions(
  id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,
  subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,configuration_locked_at
)
SELECT runtime.submission_id,fixture.branch_id,runtime.guest_id,runtime.service_code,'walk_in','converted',
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,
  1,CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 1 END,10,0,0,10,
  CASE WHEN runtime.service_code='bw_print' THEN pg_catalog.jsonb_build_object(
    'version',4,'service_code','bw_print','algorithm_version','bw-printable-visual-v8',
    'total_pages_per_copy',1,'copies',1,'locked_at',now(),'locked_total_amount','10.00',
    'files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-0000-0000-000000154431','page_count',1)),
    'page_analyses',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'file_id','00000000-0000-0000-0000-000000154431','page_number',1,'tier_code','bw_minimum',
      'black_coverage_pct',5,'analysis_payload',pg_catalog.jsonb_build_object(
        'algorithm_version','bw-printable-visual-v8','is_blank',false))),
    'finishing_items','[]'::jsonb)
  WHEN runtime.service_code='colored_print' THEN pg_catalog.jsonb_build_object(
    'version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5',
    'branch_id',fixture.branch_id,'paper_size','a4','paper_stock',NULL,'copies',1,
    'locked_at',now(),'locked_total_amount','10.00','source_pages_per_copy',1,
    'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',0,
    'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',1)
  WHEN runtime.service_code='book_binding' THEN '{"total_pages_per_copy":1}'::jsonb
  WHEN runtime.service_code='photo_print' THEN pg_catalog.jsonb_build_object(
    'photo_configuration',pg_catalog.jsonb_build_object(
          'mode','package','sets_or_pieces',1,'option_code','package_2x2',
          'total_physical_pieces',4,
          'components',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
            'size_code','2x2','quantity',4,'total_quantity',4))))
  ELSE '{}'::jsonb END,now()
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture
WHERE NOT EXISTS(SELECT 1 FROM public.order_submissions existing WHERE existing.id=runtime.submission_id);

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.orders(
  id,order_reference,submission_id,branch_id,guest_session_id,service_code,order_type,status,queue_lane,
  quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,
  customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,
  created_at,confirmed_at,processing_started_at,ready_at
)
SELECT runtime.order_id,'BA5-WALKIN-'||runtime.service_code,runtime.submission_id,fixture.branch_id,runtime.guest_id,
  runtime.service_code,'walk_in','ready_for_claiming','standard',1,
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 'a4'::public.paper_size END,
  CASE WHEN runtime.service_code='photo_print' THEN NULL ELSE 1 END,10,
  runtime.service_code='photo_print','Walk-in Customer',
  CASE runtime.service_code WHEN 'bw_print' THEN 'B&W Print' WHEN 'colored_print' THEN 'Colored Print'
    WHEN 'book_binding' THEN 'Book Binding' ELSE 'Photo Print' END,
  CASE runtime.service_code
    WHEN 'bw_print' THEN pg_catalog.jsonb_build_object(
      'version',4,'service_code','bw_print','algorithm_version','bw-printable-visual-v8',
      'total_pages_per_copy',1,'copies',1,'locked_at',now(),'locked_total_amount','10.00',
      'files',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('file_id','00000000-0000-0000-0000-000000154431','page_count',1)),
      'page_analyses',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
        'file_id','00000000-0000-0000-0000-000000154431','page_number',1,'tier_code','bw_minimum',
        'black_coverage_pct',5,'analysis_payload',pg_catalog.jsonb_build_object(
          'algorithm_version','bw-printable-visual-v8','is_blank',false))),
      'finishing_items','[]'::jsonb)
    WHEN 'colored_print' THEN pg_catalog.jsonb_build_object(
      'version',5,'service_code','colored_print','algorithm_version','colored-printable-color-v5',
      'branch_id',fixture.branch_id,'paper_size','a4','paper_stock',NULL,'copies',1,
      'locked_at',now(),'locked_total_amount','10.00','source_pages_per_copy',1,
      'printable_pages_per_copy',1,'blank_pages_skipped_per_copy',0,
      'monochrome_pages_per_copy',0,'actual_color_pages_per_copy',1)
    WHEN 'book_binding' THEN '{"total_pages_per_copy":1}'::jsonb
    WHEN 'photo_print' THEN (
      SELECT pg_catalog.jsonb_build_object(
        'photo_configuration',pg_catalog.jsonb_build_object(
          'mode','package','sets_or_pieces',1,'option_code','package_2x2',
          'total_physical_pieces',4,
          'components',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
            'size_code','2x2','quantity',4,'total_quantity',4))),
        'inventory_usage',pg_catalog.jsonb_build_object(
          'is_provisional',true,'consumption_basis','per_printed_piece',
          'inventory_item_id',item.id,'inventory_item_code',item.code,
          'quantity_per_unit',0.2000,
          'usage_rule_id',(SELECT rule.id FROM public.inventory_usage_rules rule
            WHERE rule.service_code='photo_print' AND rule.inventory_item_id=item.id AND rule.is_active LIMIT 1)))
      FROM public.inventory_items item WHERE item.code='a4_matte_photo_paper' AND item.is_active
    )
    ELSE '{}'::jsonb
  END,
  now()-interval '40 minutes',now()-interval '30 minutes',now()-interval '20 minutes',now()-interval '10 minutes'
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture
WHERE NOT EXISTS(SELECT 1 FROM public.orders existing WHERE existing.id=runtime.order_id);

INSERT INTO public.order_files(
  id,submission_id,order_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
  sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status
)
SELECT '00000000-0000-0000-0000-000000154432',runtime.submission_id,runtime.order_id,1,'walk_in_temporary',
  'ba5-colored-runtime.pdf','application/pdf','pdf',4096,repeat('c',64),repeat('c',64),'order-files',
  'walk-in/ba5/colored-runtime.pdf',1,'valid'
FROM ba5_walkin_runtime runtime WHERE runtime.service_code='colored_print';

INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES('00000000-0000-0000-0000-000000154442','00000000-0000-0000-0000-000000154432',
  'colored_print','completed','colored-printable-color-v5',1,
  '{"algorithm_version":"colored-printable-color-v5"}'::jsonb,now(),now());

INSERT INTO public.file_page_analyses(
  file_analysis_id,page_number,coverage_tier_id,tier_code_snapshot,tier_name_snapshot,has_graphic,
  black_coverage_pct,colored_coverage_pct,colored_pricing_coverage_pct,analysis_payload
)
SELECT '00000000-0000-0000-0000-000000154442',1,tier.id,tier.tier_code,tier.display_name,true,0,5,5,
  pg_catalog.jsonb_build_object(
    'algorithm_version','colored-printable-color-v5','page_classification','ACTUAL_COLOR','is_blank',false,
    'pricing_family','colored','commercial_coverage_pct',5,
    'colored_coverage_pct',5,'colored_pricing_coverage_pct',5,
    'color_detection_state','DETECTED',
    'visual_surcharge_tier',NULL,'logo_state','NOT_DETECTED','visual_only',false)
FROM public.coverage_tiers tier
WHERE tier.service_code='colored_print' AND tier.tier_code='colored_minimum' AND tier.is_active;

INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
SELECT ('00000000-0000-0000-0000-'||pg_catalog.lpad((154450+row_number() OVER(ORDER BY runtime.service_code))::text,12,'0'))::uuid,
  runtime.submission_id,runtime.order_id,fixture.branch_id,'cash','successful',10,
  'ba5-runtime-'||runtime.service_code,now()
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture;

SELECT set_config('app.settings.jwt_secret',repeat('z',64),true);
INSERT INTO public.claim_tokens(
  order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by
)
SELECT runtime.order_id,1,'active',extensions.crypt(runtime.claim_pin,extensions.gen_salt('bf',10)),
  pg_catalog.encode(extensions.pgp_sym_encrypt(runtime.claim_pin,repeat('z',64),'cipher-algo=aes256,compress-algo=0'),'base64'),
  pg_catalog.substr(pg_catalog.encode(extensions.digest(runtime.claim_pin,'sha256'),'hex'),1,12),fixture.admin_id
FROM ba5_walkin_runtime runtime CROSS JOIN ba5_fixture fixture;

INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT fixture.branch_id,item.id,10000,0
FROM ba5_fixture fixture CROSS JOIN public.inventory_items item
WHERE item.is_active
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE SET quantity_on_hand=excluded.quantity_on_hand;

SELECT ok((SELECT count(*)=4 AND bool_and(o.order_type='walk_in' AND o.customer_id IS NULL
  AND o.guest_session_id IS NOT NULL AND o.queue_lane='standard' AND o.service_code=runtime.service_code)
  FROM ba5_walkin_runtime runtime JOIN public.orders o ON o.id=runtime.order_id),
  'all four runtime fixtures are canonical Walk-in Standard orders for their exact service');
SELECT ok((SELECT count(*)=4 AND bool_and(o.status='ready_for_claiming')
  FROM ba5_walkin_runtime runtime JOIN public.orders o ON o.id=runtime.order_id),
  'all four runtime orders start Ready for Claiming');
SELECT ok((SELECT count(*)=4 AND bool_and(payment.status='successful' AND payment.paid_at IS NOT NULL)
  FROM ba5_walkin_runtime runtime JOIN public.payments payment ON payment.order_id=runtime.order_id),
  'all four runtime orders have an actual successful payment fact');
SELECT ok((SELECT count(*)=4 AND bool_and(token.status='active'
    AND extensions.crypt(runtime.claim_pin,token.token_hash)=token.token_hash
    AND extensions.pgp_sym_decrypt(pg_catalog.decode(token.encrypted_token,'base64'),repeat('z',64))=runtime.claim_pin)
  FROM ba5_walkin_runtime runtime JOIN public.claim_tokens token ON token.order_id=runtime.order_id),
  'all four runtime orders have active hash-valid and encryption-valid claim tokens');

SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM ba5_fixture),true);
SET LOCAL ROLE authenticated;
SELECT ok(public.current_user_role()='branch_admin' AND public.current_branch_id()=(SELECT branch_id FROM ba5_fixture),
  'release invocation runs as the active assigned Branch Admin');
RESET ROLE;
SELECT ok((SELECT count(*)>0 FROM public.branch_inventory stock,ba5_fixture fixture
  WHERE stock.branch_id=fixture.branch_id AND stock.quantity_on_hand>0),
  'the assigned branch has sufficient live inventory before release');

SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_bw_print_order(
  (SELECT order_id FROM ba5_walkin_runtime WHERE service_code='bw_print'),
  (SELECT claim_pin FROM ba5_walkin_runtime WHERE service_code='bw_print'),'pin_entry')$$,
  'canonical Walk-in B&W completes through release_bw_print_order');
SELECT lives_ok($$SELECT public.release_colored_print_order(
  (SELECT order_id FROM ba5_walkin_runtime WHERE service_code='colored_print'),
  (SELECT claim_pin FROM ba5_walkin_runtime WHERE service_code='colored_print'),'qr_scan')$$,
  'canonical Walk-in Colored completes through release_colored_print_order');
SELECT lives_ok($$SELECT public.release_book_binding_order(
  (SELECT order_id FROM ba5_walkin_runtime WHERE service_code='book_binding'),
  (SELECT claim_pin FROM ba5_walkin_runtime WHERE service_code='book_binding'),'pin_entry')$$,
  'canonical Walk-in Book Binding completes through release_book_binding_order');
SELECT lives_ok($$SELECT public.release_photo_print_order(
  (SELECT order_id FROM ba5_walkin_runtime WHERE service_code='photo_print'),
  (SELECT claim_pin FROM ba5_walkin_runtime WHERE service_code='photo_print'),'qr_scan')$$,
  'canonical Walk-in Photo completes through release_photo_print_order');
RESET ROLE;

SELECT ok((SELECT count(*)=4 AND bool_and(o.status='completed' AND o.completed_at IS NOT NULL)
  FROM ba5_walkin_runtime runtime JOIN public.orders o ON o.id=runtime.order_id),
  'all four real release RPCs complete their Walk-in orders');
SELECT ok((SELECT count(*)=4 AND bool_and(token.status='invalidated' AND token.encrypted_token IS NULL
    AND token.invalidation_reason='order_completed')
  FROM ba5_walkin_runtime runtime JOIN public.claim_tokens token ON token.order_id=runtime.order_id),
  'all four real release RPCs invalidate and clear their claim tokens');
SELECT ok((SELECT count(*)=4 AND bool_and(records.release_count=1) FROM (
    SELECT runtime.order_id,count(release.id) AS release_count
    FROM ba5_walkin_runtime runtime LEFT JOIN public.release_records release ON release.order_id=runtime.order_id
    GROUP BY runtime.order_id) records),
  'all four real release RPCs insert exactly one release record');
SELECT ok((SELECT count(*)=4 AND bool_and(release.verification_method=runtime.verification_method)
  FROM ba5_walkin_runtime runtime JOIN public.release_records release ON release.order_id=runtime.order_id),
  'all four release records preserve the invoked verification method');
SELECT ok((SELECT count(*)=4 AND bool_and(release.performed_by=fixture.admin_id)
  FROM ba5_walkin_runtime runtime JOIN public.release_records release ON release.order_id=runtime.order_id
  CROSS JOIN ba5_fixture fixture),
  'all four release records identify the assigned Branch Admin');
SELECT ok((SELECT count(*)=4 AND bool_and(inventory.transaction_count>0) FROM (
    SELECT runtime.order_id,count(tx.id) AS transaction_count
    FROM ba5_walkin_runtime runtime LEFT JOIN public.inventory_transactions tx ON tx.order_id=runtime.order_id
    GROUP BY runtime.order_id) inventory),
  'all four service engines perform their expected inventory deductions');
SELECT ok((SELECT bool_and(tx.quantity_delta<0 AND tx.quantity_before+tx.quantity_delta=tx.quantity_after)
  FROM public.inventory_transactions tx JOIN ba5_walkin_runtime runtime ON runtime.order_id=tx.order_id),
  'every runtime inventory ledger row is a reconciled negative deduction');
SELECT ok((SELECT count(*)=4 AND bool_and(history.history_count=1) FROM (
    SELECT runtime.order_id,count(status_row.id) FILTER(WHERE status_row.from_status='ready_for_claiming'
      AND status_row.to_status='completed') AS history_count
    FROM ba5_walkin_runtime runtime LEFT JOIN public.order_status_history status_row ON status_row.order_id=runtime.order_id
    GROUP BY runtime.order_id) history),
  'all four real release RPCs write the Ready-to-Completed status history');
SELECT is((SELECT count(*) FROM public.notifications notification JOIN ba5_walkin_runtime runtime
  ON runtime.order_id=notification.order_id WHERE notification.type='completed'),0::bigint,
  'no Registered-Customer Completed notification is created for any Walk-in release');
SELECT is((SELECT count(*) FROM public.notifications notification JOIN ba5_walkin_runtime runtime
  ON runtime.order_id=notification.order_id),0::bigint,
  'no fake Guest notification is created for any Walk-in release');
SELECT ok((SELECT count(*)=4 AND bool_and(payment.status='successful')
  FROM ba5_walkin_runtime runtime JOIN public.payments payment ON payment.order_id=runtime.order_id),
  'successful payment facts remain intact after all four releases');
SELECT ok((SELECT count(*)=4 AND bool_and(o.status='completed' AND token.status='invalidated'
    AND release.id IS NOT NULL AND inventory.id IS NOT NULL)
  FROM ba5_walkin_runtime runtime
  JOIN public.orders o ON o.id=runtime.order_id
  JOIN public.claim_tokens token ON token.order_id=runtime.order_id
  JOIN public.release_records release ON release.order_id=runtime.order_id
  JOIN LATERAL (SELECT tx.id FROM public.inventory_transactions tx WHERE tx.order_id=runtime.order_id LIMIT 1) inventory ON true),
  'all four release transactions finish atomically with no partial release state');

SELECT * FROM finish();
ROLLBACK;
