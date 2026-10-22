-- CP-PM-01 / CP-02. Run only on an explicitly authorized isolated local DB.
-- Clock boundaries are explicit Manila timestamps. Authorization guards use
-- rollback-only always-open/always-closed fixture schedules, never wall time.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

CREATE TEMP TABLE cp231_schedule AS SELECT
  '{"1":{"open":"06:00","close":"19:00"},"2":{"open":"06:00","close":"19:00"},"3":{"open":"06:00","close":"19:00"},"4":{"open":"06:00","close":"19:00"},"5":{"open":"06:00","close":"19:00"},"6":{"open":"06:00","close":"19:00"},"7":null}'::jsonb AS hours;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branches
  WHERE operating_hours IS DISTINCT FROM (SELECT hours FROM cp231_schedule)),
  'migration normalizes every persisted branch including inactive/alternate schedules');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branches
  WHERE NOT public.swiftpress_valid_branch_operating_hours(operating_hours)),
  'all migrated schedules pass the existing canonical validator');

INSERT INTO public.branches(id,name,address,is_active,standard_processing_capacity)
VALUES('00000000-0000-4000-8000-000000231001','CP231 Active','Local fixture',true,10),
      ('00000000-0000-4000-8000-000000231002','CP231 Inactive','Local fixture',false,10);
SELECT is(operating_hours,(SELECT hours FROM cp231_schedule),
  'new branch default is universal, branch '||id::text)
FROM public.branches WHERE id IN ('00000000-0000-4000-8000-000000231001','00000000-0000-4000-8000-000000231002') ORDER BY id;
SELECT ok((SELECT NOT is_active FROM public.branches WHERE id='00000000-0000-4000-8000-000000231002'),
  'storing the universal schedule never activates an inactive branch');

WITH boundaries(local_time,expected) AS (VALUES
  ('05:59:59'::time,false),('06:00:00'::time,true),('18:59:59'::time,true),('19:00:00'::time,false))
SELECT is(public.swiftpress_branch_is_open('00000000-0000-4000-8000-000000231001',
  ((date '2026-10-12'+day)+local_time) AT TIME ZONE 'Asia/Manila'),expected,
  'weekday '||(day+1)||' at '||local_time||' Manila has correct half-open state')
FROM generate_series(0,5) day CROSS JOIN boundaries ORDER BY day,local_time;
SELECT ok(NOT public.swiftpress_branch_is_open('00000000-0000-4000-8000-000000231001',
  (date '2026-10-18'+local_time) AT TIME ZONE 'Asia/Manila'),
  'Sunday is closed at '||local_time||' Manila')
FROM (VALUES ('00:00:00'::time),('05:59:59'::time),('06:00:00'::time),
  ('18:59:59'::time),('19:00:00'::time),('23:59:59'::time)) times(local_time);
SELECT ok(NOT public.swiftpress_branch_is_open('00000000-0000-4000-8000-000000231002',
  '2026-10-12 06:00:00+08'), 'inactive branch is inaccessible at the nominal opening');
SELECT is(public.swiftpress_branch_next_opening('00000000-0000-4000-8000-000000231001',
  '2026-10-17 19:00:00+08'),'2026-10-19 06:00:00+08'::timestamptz,
  'Saturday closing skips all Sunday and opens Monday at six');
SELECT is(public.swiftpress_branch_next_opening('00000000-0000-4000-8000-000000231001',
  '2026-10-18 06:00:00+08'),'2026-10-19 06:00:00+08'::timestamptz,
  'Sunday six AM does not count as an opening');
SELECT is(public.swiftpress_branch_advance_productive_seconds('00000000-0000-4000-8000-000000231001',
  '2026-10-12 05:59:59+08',60),'2026-10-12 06:01:00+08'::timestamptz,
  'productive time starts at six');
SELECT is(public.swiftpress_branch_advance_productive_seconds('00000000-0000-4000-8000-000000231001',
  '2026-10-12 18:59:59+08',2),'2026-10-13 06:00:01+08'::timestamptz,
  'productive time stops exactly at nineteen');
SELECT is(public.swiftpress_branch_advance_productive_seconds('00000000-0000-4000-8000-000000231001',
  '2026-10-17 18:50:00+08',1800),'2026-10-19 06:20:00+08'::timestamptz,
  'remaining Saturday work resumes Monday without accumulating Sunday time');
SELECT is(public.swiftpress_branch_advance_productive_seconds('00000000-0000-4000-8000-000000231001',
  '2026-10-18 06:00:00+08',60),'2026-10-19 06:01:00+08'::timestamptz,
  'Sunday contributes zero productive time');
SELECT throws_ok($$SELECT public.swiftpress_branch_next_opening(
  '00000000-0000-4000-8000-000000231002','2026-10-12 06:00:00+08')$$,
  '55000',NULL::text,'inactive branch has no productive opening');

-- Real protected RPCs; schedules force a deterministic open/closed condition.
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,
  '{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id='00000000-0000-4000-8000-000000231001';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE cp231_guest AS SELECT * FROM public.create_guest_session('00000000-0000-4000-8000-000000231001');
CREATE TEMP TABLE cp231_draft AS SELECT public.create_guest_submission(
  (SELECT session_id FROM cp231_guest),(SELECT access_token FROM cp231_guest),'photo_print') AS id;
CREATE TEMP TABLE cp231_other_guest AS SELECT * FROM public.create_guest_session('00000000-0000-4000-8000-000000231001');
CREATE TEMP TABLE cp231_order_draft AS SELECT public.create_guest_submission(
  (SELECT session_id FROM cp231_other_guest),(SELECT access_token FROM cp231_other_guest),'photo_print') AS id;
SELECT is((SELECT count(*) FROM cp231_guest),1::bigint,'secure session creation succeeds when open');
SELECT throws_ok($$SELECT public.create_guest_session('00000000-0000-4000-8000-000000231002')$$,
  '22023',NULL::text,'inactive branch rejects session creation independently of schedule');
RESET ROLE;

-- A pre-existing pending order and payment are fixtures, not provider calls.
UPDATE public.order_submissions SET status='payment_pending',quantity=1,
  subtotal_amount=1,total_amount=1,configuration_locked_at=now(),expires_at=now()+interval '30 minutes',
  calculation_snapshot='{"service_code":"photo_print","photo_configuration":{"etc_seconds":600}}'::jsonb
WHERE id=(SELECT id FROM cp231_draft);
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,
  service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot)
SELECT '00000000-0000-4000-8000-000000231101','CP231-PENDING',id,branch_id,guest_session_id,
  service_code,'walk_in','pending','standard',1,1,'Photo Print',calculation_snapshot
FROM public.order_submissions WHERE id=(SELECT id FROM cp231_draft);
-- Use the existing financial owner for its protected invoker helpers.
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
INSERT INTO public.payments(id,submission_id,order_id,branch_id,method,amount,idempotency_key)
SELECT '00000000-0000-4000-8000-000000231201',id,'00000000-0000-4000-8000-000000231101',branch_id,
  'cash',1,'cp231-local-pending' FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.orders WHERE id='00000000-0000-4000-8000-000000231101');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'null'::jsonb)
  FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000231001';
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.create_guest_session('00000000-0000-4000-8000-000000231001')$$,
  '55000','SwiftPress Guest ordering is unavailable outside branch operating hours',
  'closed session creation retains the exact reliable error identity');
SELECT throws_ok($$SELECT public.create_guest_submission(
  (SELECT session_id FROM cp231_guest),(SELECT access_token FROM cp231_guest),'bw_print')$$,
  '55000','SwiftPress Guest ordering is unavailable outside branch operating hours',
  'an existing session cannot create a fresh draft while closed');
SELECT lives_ok($$SELECT public.validate_guest_access_token(
  (SELECT session_id FROM cp231_guest),(SELECT access_token FROM cp231_guest))$$,
  'closing does not expire an existing session');
SELECT is(public.get_guest_payment_state((SELECT session_id FROM cp231_guest),
  (SELECT access_token FROM cp231_guest),(SELECT id FROM cp231_draft))->>'payment_status',
  'pending','existing pending order/payment continuation remains readable after closing');
SELECT throws_ok($$SELECT public.get_guest_payment_state((SELECT session_id FROM cp231_guest),
  repeat('0',64),(SELECT id FROM cp231_draft))$$,'28000',NULL::text,
  'post-closing continuation still rejects invalid credentials');
RESET ROLE;

-- A distinct valid submission lets INSERT reach the hours guard directly.
UPDATE public.order_submissions SET status='converted',quantity=1,
  subtotal_amount=1,total_amount=1,configuration_locked_at=now(),
  calculation_snapshot='{"service_code":"photo_print","photo_configuration":{"etc_seconds":600}}'::jsonb
WHERE id=(SELECT id FROM cp231_order_draft);
SELECT throws_ok($$INSERT INTO public.orders(id,order_reference,submission_id,branch_id,guest_session_id,
  service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot)
SELECT '00000000-0000-4000-8000-000000231102','CP231-CLOSED',id,branch_id,guest_session_id,
  service_code,'walk_in','confirmed','standard',1,1,'Photo Print',calculation_snapshot
FROM public.order_submissions WHERE id=(SELECT id FROM cp231_order_draft)$$,
  '55000','SwiftPress Guest ordering is unavailable outside branch operating hours',
  'new Walk-in order creation is rejected after closing');

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000231011','authenticated','authenticated',
  'cp231@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-4000-8000-000000231011','CP231 Customer','customer',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000231011"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.create_registered_customer_submission(
  '00000000-0000-4000-8000-000000231001','bw_print')$$,
  'Registered ordering remains independently available at a closed active branch');
SELECT throws_ok($$SELECT public.create_registered_customer_submission(
  '00000000-0000-4000-8000-000000231002','bw_print')$$,'55000',NULL::text,
  'Registered ordering still rejects inactive branches');
SELECT throws_ok($$UPDATE public.branches SET is_active=true
  WHERE id='00000000-0000-4000-8000-000000231002'$$,'42501',NULL::text,
  'customer cannot activate branches');
RESET ROLE;

SELECT ok(NOT EXISTS(SELECT 1 FROM pg_trigger WHERE NOT tgisinternal
  AND tgfoid='public.swiftpress_guard_new_walk_in_during_hours()'::regprocedure
  AND ((tgtype::integer & 16)<>0 OR tgrelid='public.payments'::regclass)),
  'hours guards do not intercept existing order updates or payment continuation');
SELECT is((SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgenabled='O'
  AND tgfoid='public.swiftpress_guard_new_walk_in_during_hours()'::regprocedure
  AND tgtype=7 AND tgrelid IN ('public.guest_sessions'::regclass,
    'public.order_submissions'::regclass,'public.orders'::regclass)),3::bigint,
  'all three original BEFORE INSERT guards remain active');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_branch_is_open(uuid,timestamptz)','EXECUTE')
  AND NOT has_function_privilege('anon','public.swiftpress_branch_is_open(uuid,timestamptz)','EXECUTE'),
  'internal schedule authority remains unavailable to browser roles');
-- Test 036 and the committed access-lockdown migration define this boundary.
-- RLS remains false; effective browser table AND column grants must stay absent.
SELECT is((SELECT relrowsecurity FROM pg_class WHERE oid='public.branches'::regclass),
  false,'branch RLS preserves the approved Test 036 baseline');
SELECT ok(NOT has_table_privilege(role_name,'public.branches',
  'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN'),
  role_name||' has no effective direct branch table privileges')
FROM (VALUES ('anon'),('authenticated')) roles(role_name);
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_attribute a
  CROSS JOIN (VALUES ('SELECT'),('INSERT'),('UPDATE'),('REFERENCES')) privileges(privilege_name)
  WHERE a.attrelid='public.branches'::regclass AND a.attnum>0 AND NOT a.attisdropped
    AND has_column_privilege(role_name,a.attrelid,a.attnum,privilege_name)),
  role_name||' has no effective direct privileges on any branch column')
FROM (VALUES ('anon'),('authenticated')) roles(role_name);
SELECT is(ARRAY(SELECT column_name::text FROM information_schema.columns
  WHERE table_schema='public' AND table_name='public_active_branches' ORDER BY ordinal_position),
  ARRAY['id','name','address']::text[],'public branch view retains exactly the approved safe columns');
SELECT ok(has_schema_privilege(role_name,'public','USAGE')
  AND has_table_privilege(role_name,'public.public_active_branches','SELECT')
  AND NOT has_table_privilege(role_name,'public.public_active_branches',
    'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN')
  AND NOT EXISTS(SELECT 1 FROM pg_attribute a
    CROSS JOIN (VALUES ('INSERT'),('UPDATE'),('REFERENCES')) privileges(privilege_name)
    WHERE a.attrelid='public.public_active_branches'::regclass AND a.attnum>0 AND NOT a.attisdropped
      AND has_column_privilege(role_name,a.attrelid,a.attnum,privilege_name)),
  role_name||' can only read the approved public-safe branch view')
FROM (VALUES ('anon'),('authenticated')) roles(role_name);
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_class c,
  LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) acl
  WHERE c.oid='public.public_active_branches'::regclass AND acl.grantee=0),
  'PUBLIC has no privilege on the safe branch view');
SELECT is(ARRAY(SELECT id FROM public.public_active_branches
  WHERE id IN ('00000000-0000-4000-8000-000000231001','00000000-0000-4000-8000-000000231002') ORDER BY id),
  ARRAY['00000000-0000-4000-8000-000000231001'::uuid],
  'public branch view exposes the active fixture and excludes the inactive fixture');
SELECT ok(NOT EXISTS(SELECT 1 FROM (VALUES
  ('public.swiftpress_branch_is_open(uuid,timestamptz)'),
  ('public.swiftpress_branch_next_opening(uuid,timestamptz)'),
  ('public.swiftpress_branch_advance_productive_seconds(uuid,timestamptz,integer)')) helpers(signature)
  WHERE has_function_privilege(role_name,signature,'EXECUTE')),
  role_name||' cannot execute internal operating-hours helpers')
FROM (VALUES ('anon'),('authenticated')) roles(role_name);
SELECT * FROM finish();
ROLLBACK;
