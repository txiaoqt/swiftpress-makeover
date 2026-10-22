-- Test 206: final embedded hours contract, rollback-safe fixtures only.
-- Execute only after the Human releases the shared local Supabase instance.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

INSERT INTO public.branches(id,name,address,is_active,standard_processing_capacity)
VALUES('e7c10000-0000-4000-8000-202610069001','Hours Test Branch','Local only',true,10),
      ('e7c10000-0000-4000-8000-202610069002','Inactive Hours Branch','Local only',false,10);
SELECT ok((SELECT public.swiftpress_valid_branch_operating_hours(operating_hours)
  FROM public.branches WHERE id='e7c10000-0000-4000-8000-202610069001'),
  'a new branch receives a validated seven-day schedule');
SELECT ok(has_function_privilege('swiftpress_super_admin_branch_owner',
  'public.swiftpress_valid_branch_operating_hours(jsonb)','EXECUTE'),
  'protected branch creation can validate its default operating schedule');
SELECT ok(has_function_privilege('swiftpress_function_owner',
  'public.swiftpress_valid_branch_operating_hours(jsonb)','EXECUTE'),
  'protected branch activation can validate its existing operating schedule');
SELECT is((SELECT count(*) FROM pg_catalog.generate_series(1,6) day
  WHERE (SELECT operating_hours->day::text FROM public.branches
    WHERE id='e7c10000-0000-4000-8000-202610069001')
    ='{"open":"06:00","close":"19:00"}'::jsonb),6::bigint,
  'Monday through Saturday are 06:00-19:00');
SELECT ok((SELECT pg_catalog.jsonb_typeof(operating_hours->'7')='null'
  FROM public.branches WHERE id='e7c10000-0000-4000-8000-202610069001'),
  'Sunday is closed');

SELECT ok(NOT public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069001','2026-10-06 21:59:59+00'),
  '05:59:59 Manila is closed');
SELECT ok(public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069001','2026-10-06 22:00:00+00'),
  '06:00 Manila is open');
SELECT ok(public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069001','2026-10-07 10:59:59+00'),
  'before 19:00 Manila is open');
SELECT ok(NOT public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069001','2026-10-07 11:00:00+00'),
  '19:00 Manila is closed');
SELECT ok(NOT public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069001','2026-10-10 22:00:00+00'),
  'Sunday Manila is closed');
SELECT ok(NOT public.swiftpress_branch_is_open('e7c10000-0000-4000-8000-202610069002','2026-10-07 02:00:00+00'),
  'deactivated branch stays unavailable during nominal office hours');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('e7c10000-0000-4000-8000-202610069012','authenticated','authenticated',
  'hours-admin@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role)
SELECT 'e7c10000-0000-4000-8000-202610069012','Hours Test Super Admin','super_admin'
WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
SELECT lives_ok($$
  UPDATE public.branches SET queue_paused=true,queue_paused_at=now(),queue_paused_by=(
    SELECT id FROM public.profiles WHERE role='super_admin' AND is_active
    ORDER BY created_at,id LIMIT 1)
  WHERE id='e7c10000-0000-4000-8000-202610069002'
$$,'inactive branch queue pause executes its estimate trigger without requiring a productive opening');
SELECT ok((SELECT queue_paused AND NOT is_active FROM public.branches
  WHERE id='e7c10000-0000-4000-8000-202610069002'),
  'queue pause preserves the inactive branch state');
SELECT is(public.swiftpress_branch_next_opening('e7c10000-0000-4000-8000-202610069001','2026-10-10 12:00:00+00'),
  '2026-10-11 22:00:00+00'::timestamptz,'Saturday after close skips Sunday');
SELECT is(public.swiftpress_branch_advance_productive_seconds('e7c10000-0000-4000-8000-202610069001','2026-10-07 02:00:00+00',600),
  '2026-10-07 02:10:00+00'::timestamptz,'weekday open job keeps normal duration');
SELECT is(public.swiftpress_branch_advance_productive_seconds('e7c10000-0000-4000-8000-202610069001','2026-10-06 20:00:00+00',600),
  '2026-10-06 22:10:00+00'::timestamptz,'before opening waits until 06:00 Manila');
SELECT is(public.swiftpress_branch_advance_productive_seconds('e7c10000-0000-4000-8000-202610069001','2026-10-07 10:50:00+00',1800),
  '2026-10-07 22:20:00+00'::timestamptz,'weekday 18:50 plus 30 productive minutes ends next day 06:20');
SELECT is(public.swiftpress_branch_advance_productive_seconds('e7c10000-0000-4000-8000-202610069001','2026-10-10 10:50:00+00',1800),
  '2026-10-11 22:20:00+00'::timestamptz,'Saturday 18:50 plus 30 productive minutes ends Monday 06:20');
SELECT is(public.swiftpress_branch_advance_productive_seconds('e7c10000-0000-4000-8000-202610069001','2026-10-10 11:00:00+00',600),
  '2026-10-11 22:10:00+00'::timestamptz,'exact Saturday closing starts Monday');

SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.guest_sessions'::regclass
  AND tgname='guard_guest_session_operating_hours' AND tgenabled='O'),
  'Guest session creation has database-side hours enforcement');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.order_submissions'::regclass
  AND tgname='guard_walk_in_submission_operating_hours' AND tgenabled='O'),
  'new Walk-in drafts have database-side hours enforcement');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass
  AND tgname='guard_walk_in_order_operating_hours' AND tgenabled='O'),
  'new Walk-in orders have database-side hours enforcement');

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('e7c10000-0000-4000-8000-202610069011','authenticated','authenticated','hours-test@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('e7c10000-0000-4000-8000-202610069011','Hours Test Customer','customer',NULL,true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,subtotal_amount,total_amount,configuration_locked_at,calculation_snapshot)
SELECT ('e7c10000-0000-4000-8000-2026100691'||LPAD(n::text,2,'0'))::uuid,
  'e7c10000-0000-4000-8000-202610069001','e7c10000-0000-4000-8000-202610069011',
  'photo_print','registered','converted',1,1,1,now(),
  pg_catalog.jsonb_build_object('service_code','photo_print','photo_configuration',
    pg_catalog.jsonb_build_object('etc_seconds',seconds))
-- Fill the production-mandated ten slots; only slot two finishes earlier.
FROM (VALUES(1,1800),(2,1200),(3,600),(4,600),
 (21,1800),(22,1800),(23,1800),(24,1800),(25,1800),(26,1800),(27,1800),(28,1800)) AS jobs(n,seconds);
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at)
SELECT ('e7c10000-0000-4000-8000-2026100692'||LPAD(n::text,2,'0'))::uuid,
  'HOURS-206-'||n,('e7c10000-0000-4000-8000-2026100691'||LPAD(n::text,2,'0'))::uuid,
  'e7c10000-0000-4000-8000-202610069001','e7c10000-0000-4000-8000-202610069011',
  'photo_print','registered',
  CASE WHEN n NOT IN (3,4) THEN 'processing' ELSE 'confirmed' END::public.order_status,
  'standard',1,1,'Photo Print',
  pg_catalog.jsonb_build_object('service_code','photo_print','photo_configuration',
    pg_catalog.jsonb_build_object('etc_seconds',seconds)),
  '2026-10-10 10:40:00+00'::timestamptz,
  '2026-10-10 10:40:00+00'::timestamptz,
  CASE WHEN n NOT IN (3,4) THEN '2026-10-10 10:50:00+00'::timestamptz END
-- Fill the production-mandated ten slots; only slot two finishes earlier.
FROM (VALUES(1,1800),(2,1200),(3,600),(4,600),
 (21,1800),(22,1800),(23,1800),(24,1800),(25,1800),(26,1800),(27,1800),(28,1800)) AS jobs(n,seconds);
INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
SELECT ('e7c10000-0000-4000-8000-2026100692'||LPAD(n::text,2,'0'))::uuid,
  'e7c10000-0000-4000-8000-202610069001','standard',n-2,
  '2026-10-10 10:50:00+00'::timestamptz
FROM pg_catalog.generate_series(3,4) n;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object('role','service_role')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT public.swiftpress_recalculate_standard_estimates_at(
  'e7c10000-0000-4000-8000-202610069001','2026-10-10 10:50:00+00');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069201'),
  '2026-10-11 22:20:00+00'::timestamptz,'processing slot one carries 20 minutes to Monday');
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069202'),
  '2026-10-11 22:10:00+00'::timestamptz,'processing slot two carries 10 minutes to Monday');
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069203'),
  '2026-10-11 22:20:00+00'::timestamptz,'queued Photo uses first available overnight slot');
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069204'),
  '2026-10-11 22:30:00+00'::timestamptz,'second queued Photo respects ten occupied slots');
SELECT is((SELECT queue_wait_seconds FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069203'),127200,
  'queue wait includes elapsed closed time until Monday 06:10');
SELECT is((SELECT calculation_snapshot->>'virtual_slot' FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069203'),'2',
  'virtual slot allocation remains capacity aware');
SELECT is((SELECT job_duration_seconds FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069203'),600,
  'locked Photo duration remains 600 productive seconds');
SELECT is((SELECT job_duration_seconds FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069204'),600,
  'scheduler does not change configured duration');
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object('role','service_role')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT public.swiftpress_recalculate_standard_estimates_at(
  'e7c10000-0000-4000-8000-202610069001','2026-10-11 22:00:00+00');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069201'),
  '2026-10-11 22:20:00+00'::timestamptz,
  'Monday recalculation preserves Processing work consumed Saturday');

INSERT INTO public.branches(id,name,address,is_active,standard_processing_capacity)
VALUES('e7c10000-0000-4000-8000-202610069003','Finishing Hours Branch','Local only',true,10);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,configuration_locked_at,calculation_snapshot)
VALUES('e7c10000-0000-4000-8000-202610069105','e7c10000-0000-4000-8000-202610069003',
  'e7c10000-0000-4000-8000-202610069011','bw_print','registered','converted','a4',1,1,1,1,now(),
  '{"version":4,"service_code":"bw_print","algorithm_version":"bw-printable-visual-v8","total_pages_per_copy":1,"copies":1,"files":[{"file_id":"e7c10000-0000-4000-8000-202610069305"}],"page_analyses":[{"file_id":"e7c10000-0000-4000-8000-202610069305","page_number":1,"black_coverage_pct":10,"tier_code":"bw_minimum","analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false}}],"finishing_items":[{"finishing_code":"lamination","target_file_id":"e7c10000-0000-4000-8000-202610069305","target_page_number":1,"quantity":1}],"locked_at":"2026-10-10T09:57:00Z","locked_total_amount":"1.00"}'::jsonb);
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at)
SELECT 'e7c10000-0000-4000-8000-202610069205','HOURS-206-FINISH',id,branch_id,customer_id,service_code,
  'registered','confirmed','standard',quantity,paper_size,total_pages,total_amount,'B&W Print',
  calculation_snapshot,'2026-10-10 10:58:00+00'::timestamptz,'2026-10-10 10:58:00+00'::timestamptz
FROM public.order_submissions WHERE id='e7c10000-0000-4000-8000-202610069105';
INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
VALUES('e7c10000-0000-4000-8000-202610069205','e7c10000-0000-4000-8000-202610069003',
  'standard',1,'2026-10-10 10:58:00+00');
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT public.swiftpress_recalculate_standard_estimates_at(
  'e7c10000-0000-4000-8000-202610069003','2026-10-10 10:58:00+00');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT is((SELECT job_duration_seconds FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069205'),246,
  'B&W finishing duration remains 60 setup + 6 page + 180 lamination');
SELECT is((SELECT earliest_ready_at FROM public.order_estimates
  WHERE order_id='e7c10000-0000-4000-8000-202610069205'),
  '2026-10-11 22:02:06+00'::timestamptz,
  'finishing work crossing Saturday close completes Monday 06:02:06');

-- Exercise the real authorization paths without depending on the test runner's
-- current weekday or time. The branch schedule changes roll back with this test.
UPDATE public.branches SET operating_hours=(
  SELECT pg_catalog.jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM pg_catalog.generate_series(1,7) day)
WHERE id='e7c10000-0000-4000-8000-202610069001';
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object('role','service_role')::text,true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE hours_guest_session AS
  SELECT * FROM public.create_guest_session('e7c10000-0000-4000-8000-202610069001');
SELECT is((SELECT count(*) FROM hours_guest_session),1::bigint,
  'Guest session creation succeeds during branch hours');
CREATE TEMP TABLE hours_guest_draft AS
  SELECT public.create_guest_submission((SELECT session_id FROM hours_guest_session),
    (SELECT access_token FROM hours_guest_session),'photo_print') AS submission_id;
SELECT throws_ok(
  $$SELECT public.create_guest_session('e7c10000-0000-4000-8000-202610069002')$$,
  '22023',NULL::text,'deactivated branch rejects Guest even during nominal hours');
RESET ROLE;
UPDATE public.branches SET operating_hours=(
  SELECT pg_catalog.jsonb_object_agg(day::text,'null'::jsonb)
  FROM pg_catalog.generate_series(1,7) day)
WHERE id='e7c10000-0000-4000-8000-202610069001';
SET LOCAL ROLE service_role;
SELECT throws_ok(
  $$SELECT public.create_guest_session('e7c10000-0000-4000-8000-202610069001')$$,
  '55000',NULL::text,'Guest session creation is blocked while closed');
SELECT throws_ok(
  $$SELECT public.create_guest_submission((SELECT session_id FROM hours_guest_session),(SELECT access_token FROM hours_guest_session),'bw_print')$$,
  '55000',NULL::text,'pre-existing Guest session cannot create a new order draft while closed');
RESET ROLE;
SELECT set_config('request.jwt.claims',pg_catalog.jsonb_build_object(
  'sub','e7c10000-0000-4000-8000-202610069011','role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.create_registered_customer_submission('e7c10000-0000-4000-8000-202610069001','bw_print')$$,
  'Registered customer may create a draft at an active branch while closed');
SELECT throws_ok(
  $$SELECT public.create_registered_customer_submission('e7c10000-0000-4000-8000-202610069002','bw_print')$$,
  '55000',NULL::text,'deactivated branch rejects Registered customer');
RESET ROLE;

-- Closed hours do not terminate existing Guest authority or read access.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok($$
  SELECT public.validate_guest_access_token((SELECT session_id FROM hours_guest_session),
    (SELECT access_token FROM hours_guest_session))
$$,'an existing Guest access token remains valid after branch closing');
SELECT lives_ok($$
  SELECT public.get_guest_submission((SELECT session_id FROM hours_guest_session),
    (SELECT access_token FROM hours_guest_session),(SELECT submission_id FROM hours_guest_draft))
$$,'existing Guest draft reads remain available while closed');
RESET ROLE;
SELECT ok((SELECT status='open' AND sanitized_at IS NULL FROM public.guest_sessions
  WHERE id=(SELECT session_id FROM hours_guest_session)),
  'closing leaves the existing Guest session intact');

-- Give the closed-hours order guard a valid existing Walk-in submission.
UPDATE public.order_submissions SET status='converted',quantity=1,
  subtotal_amount=1,total_amount=1,configuration_locked_at=now(),
  calculation_snapshot='{"service_code":"photo_print","photo_configuration":{"etc_seconds":600}}'::jsonb
WHERE id=(SELECT submission_id FROM hours_guest_draft);
SELECT throws_ok($$
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,
    service_code,order_type,status,queue_lane,quantity,total_amount,
    service_display_name_snapshot,pricing_snapshot,confirmed_at)
  SELECT 'e7c10000-0000-4000-8000-202610069206','HOURS-206-CLOSED',id,branch_id,guest_session_id,
    service_code,'walk_in','confirmed','standard',1,1,'Photo Print',calculation_snapshot,now()
  FROM public.order_submissions WHERE id=(SELECT submission_id FROM hours_guest_draft)
$$,'55000','SwiftPress Guest ordering is unavailable outside branch operating hours',
  'new Walk-in order creation is rejected while closed');

SELECT is((SELECT count(*) FROM information_schema.tables
  WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END)::bigint,
  'public application base-table contract includes two MR04 transfer tables');
SELECT ok(pg_catalog.to_regclass('public.branch_operating_hours') IS NULL,
  'hours do not introduce a separate application table');
SELECT col_not_null('public','branches','operating_hours','every branch requires a schedule');
SELECT col_type_is('public','branches','operating_hours','jsonb','schedule is embedded JSON');

-- Validator rejects malformed present contracts, including SQL and JSON null.
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours(NULL),'SQL null schedule is invalid');
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours('null'::jsonb),'JSON null schedule is invalid');
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours('[]'::jsonb),'array schedule is invalid');
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours('{}'::jsonb),'missing weekdays are invalid');
WITH hours AS (SELECT operating_hours AS h FROM public.branches
  WHERE id='e7c10000-0000-4000-8000-202610069003')
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours(h||'{"8":null}'::jsonb),
  'extra weekday is invalid') FROM hours;
WITH hours AS (SELECT operating_hours AS h FROM public.branches
  WHERE id='e7c10000-0000-4000-8000-202610069003')
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours((h-'7')||'{"8":null}'::jsonb),
  'seven keys must be the ISO weekday keys') FROM hours;
WITH hours AS (SELECT operating_hours AS h FROM public.branches
  WHERE id='e7c10000-0000-4000-8000-202610069003'),
invalid(entry) AS (VALUES
  ('true'::jsonb),('[]'::jsonb),('{"open":null,"close":"18:00"}'::jsonb),
  ('{"open":800,"close":"18:00"}'::jsonb),('{"open":"08:00"}'::jsonb),
  ('{"open":"08:00","close":"18:00","extra":true}'::jsonb),
  ('{"open":"8:00","close":"18:00"}'::jsonb),
  ('{"open":"08:00","close":"24:01"}'::jsonb),
  ('{"open":"08:60","close":"18:00"}'::jsonb),
  ('{"open":"18:00","close":"18:00"}'::jsonb),
  ('{"open":"19:00","close":"18:00"}'::jsonb))
SELECT ok(NOT public.swiftpress_valid_branch_operating_hours(pg_catalog.jsonb_set(h,'{1}',entry)),
  'invalid day interval rejected: '||entry::text) FROM hours CROSS JOIN invalid;
SELECT ok(public.swiftpress_valid_branch_operating_hours((
  SELECT pg_catalog.jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM pg_catalog.generate_series(1,7) day)),
  'valid PostgreSQL end-of-day endpoint supports deterministic synthetic fixtures');
SELECT throws_ok($$UPDATE public.branches SET operating_hours='{}'::jsonb
  WHERE id='e7c10000-0000-4000-8000-202610069003'$$,'23514',NULL::text,
  'the branch CHECK constraint rejects an invalid schedule');
SELECT throws_ok($$SELECT public.swiftpress_branch_next_opening(
  'e7c10000-0000-4000-8000-202610069002','2026-10-07 02:00:00+00')$$,
  '55000',NULL::text,'inactive branch has no productive opening');
SELECT throws_ok($$SELECT public.swiftpress_branch_advance_productive_seconds(
  'e7c10000-0000-4000-8000-202610069003','2026-10-07 02:00:00+00',-1)$$,
  '22023',NULL::text,'negative productive duration fails');
SELECT is(public.swiftpress_branch_advance_productive_seconds(
  'e7c10000-0000-4000-8000-202610069003','2026-10-10 10:59:59.5+00',1),
  '2026-10-11 22:00:00.5+00'::timestamptz,
  'subsecond closing boundary consumes exactly the requested productive seconds');

SELECT ok((SELECT proowner='swiftpress_registered_order_owner'::regrole AND prosecdef
  AND proconfig=ARRAY['search_path=pg_catalog'] AND provolatile='v'
  FROM pg_catalog.pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates(uuid)'::regprocedure),
  'normal scheduler retains canonical protected metadata');
SELECT ok((SELECT proowner='swiftpress_registered_order_owner'::regrole AND prosecdef
  AND proconfig=ARRAY['search_path=pg_catalog'] AND provolatile='v'
  FROM pg_catalog.pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure),
  'deterministic scheduler shares the canonical protected owner');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc p CROSS JOIN LATERAL
  pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) a
  WHERE p.oid IN ('public.swiftpress_valid_branch_operating_hours(jsonb)'::regprocedure,
    'public.swiftpress_branch_is_open(uuid,timestamptz)'::regprocedure,
    'public.swiftpress_branch_next_opening(uuid,timestamptz)'::regprocedure,
    'public.swiftpress_branch_advance_productive_seconds(uuid,timestamptz,integer)'::regprocedure,
    'public.swiftpress_guard_new_walk_in_during_hours()'::regprocedure,
    'public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure)
    AND a.privilege_type='EXECUTE' AND a.grantee IN
      (0,'anon'::regrole::oid,'authenticated'::regrole::oid,'service_role'::regrole::oid)),
  'new internal functions have no PUBLIC or application role execution grants');
SELECT ok(NOT pg_catalog.has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
  AND NOT EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members
    WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole
      AND (grantor='postgres'::regrole OR inherit_option OR set_option)),
  'temporary scheduler owner authority is removed without altering ADMIN-only membership');
SELECT * FROM finish();
ROLLBACK;
