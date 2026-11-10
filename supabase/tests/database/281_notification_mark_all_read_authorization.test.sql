-- Mark All as Read authorization and cross-recipient isolation.
-- Disposable, network-isolated QA database only. No hosted execution.
-- Uses the genuine staff invitation and onboarding RPCs; no triggers disabled.
-- Test fixture is entirely rolled back. Run as postgres with an explicit
-- local-only swiftpress.cp03a_isolated_tests session flag.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
SET LOCAL client_min_messages=error;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

DO $preflight$ BEGIN
 IF current_user <> 'postgres'
 OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 OR EXISTS(SELECT 1 FROM public.profiles)
 OR EXISTS(SELECT 1 FROM public.branches)
 OR (SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.branches'::regclass
      AND tgname='six_initial_branch_onboarding') IS DISTINCT FROM 'O'
 OR to_regprocedure('public.mark_all_my_notifications_read()') IS NULL
 OR to_regprocedure('public.mark_all_my_staff_notifications_read()') IS NULL
 THEN RAISE EXCEPTION 'Test 281 requires an empty isolated QA fixture, onboarding guard and installed bulk-read functions' USING ERRCODE='55000';
 END IF;
END $preflight$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000028100'||n)::uuid,
 'authenticated','authenticated','bulk281-'||n||'@example.invalid','',
 '{}'::jsonb,'{}'::jsonb,now(),now() FROM generate_series(1,6)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
 ('00000000-0000-4000-8000-000000281001','QA Super','super_admin',true),
 ('00000000-0000-4000-8000-000000281002','QA Customer A','customer',true),
 ('00000000-0000-4000-8000-000000281003','QA Customer B','customer',true);
CREATE TEMP TABLE qa281_branches(label text PRIMARY KEY,id uuid);
GRANT SELECT,INSERT ON qa281_branches TO authenticated,service_role;

-- A test helper only sets the simulated request claims; it never writes roles.
CREATE FUNCTION pg_temp.actor281(p_id uuid,p_service boolean DEFAULT false) RETURNS void
LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claims',
   jsonb_build_object('sub',p_id,'role',CASE WHEN p_service THEN 'service_role' ELSE 'authenticated' END)::text,true)::text::void
$f$;

-- Create two distinct real invitation assignments as the Super Admin.
SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281001');
SET LOCAL ROLE authenticated;
INSERT INTO qa281_branches
SELECT 'A',public.create_branch_with_invited_admin('Bulk QA A','Isolated',
  '00000000-0000-4000-8000-000000281004','Bulk Branch A',
  '00000000-0000-4000-8000-000000281104');
INSERT INTO qa281_branches
SELECT 'B',public.create_branch_with_invited_admin('Bulk QA B','Isolated',
  '00000000-0000-4000-8000-000000281005','Bulk Branch B',
  '00000000-0000-4000-8000-000000281105');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.branches WHERE NOT is_active),2::bigint,
 'both fresh onboarding branches start inactive');

-- The pending invitation must not gain staff notification authority.
SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281004');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.mark_all_my_staff_notifications_read()$$,
 '42501',NULL::text,'pending Branch Admin cannot mark all staff notifications');
RESET ROLE;

-- Full verified server-side acceptance -> setup -> signout -> separate normal login.
SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281004',true);
SET LOCAL ROLE service_role;
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281004',
 (SELECT id FROM qa281_branches WHERE label='A'),
 '00000000-0000-4000-8000-000000281104',
 '00000000-0000-4000-8000-000000281204','accepted'),false,
 'A invitation accepted but not yet operational');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281004',
 (SELECT id FROM qa281_branches WHERE label='A'),
 '00000000-0000-4000-8000-000000281104',
 '00000000-0000-4000-8000-000000281204','setup'),false,
 'A account setup alone cannot activate');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281004',
 (SELECT id FROM qa281_branches WHERE label='A'),
 '00000000-0000-4000-8000-000000281104',
 '00000000-0000-4000-8000-000000281204','signout'),false,
 'A invitation signout recorded');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281004',
 (SELECT id FROM qa281_branches WHERE label='A'),
 '00000000-0000-4000-8000-000000281104',
 '00000000-0000-4000-8000-000000281304','login'),true,
 'A separate normal login activates branch');
RESET ROLE;

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281005',true);
SET LOCAL ROLE service_role;
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281005',
 (SELECT id FROM qa281_branches WHERE label='B'),
 '00000000-0000-4000-8000-000000281105',
 '00000000-0000-4000-8000-000000281205','accepted'),false,
 'B invitation accepted but not yet operational');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281005',
 (SELECT id FROM qa281_branches WHERE label='B'),
 '00000000-0000-4000-8000-000000281105',
 '00000000-0000-4000-8000-000000281205','setup'),false,
 'B account setup alone cannot activate');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281005',
 (SELECT id FROM qa281_branches WHERE label='B'),
 '00000000-0000-4000-8000-000000281105',
 '00000000-0000-4000-8000-000000281205','signout'),false,
 'B invitation signout recorded');
SELECT is(public.swiftpress_record_staff_onboarding(
 '00000000-0000-4000-8000-000000281005',
 (SELECT id FROM qa281_branches WHERE label='B'),
 '00000000-0000-4000-8000-000000281105',
 '00000000-0000-4000-8000-000000281305','login'),true,
 'B separate normal login activates branch');
RESET ROLE;

SELECT is((SELECT count(*) FROM public.branches WHERE is_active),2::bigint,
 'both branches are genuinely onboarded and active');
SELECT is((SELECT count(*) FROM public.profiles WHERE role='branch_admin' AND is_active),2::bigint,
 'both Branch Admin assignments remain active');

-- Two customers, including >50 unread notifications for the first.
INSERT INTO public.notifications(id,customer_id,type,title,body,read_at) VALUES
 ('00000000-0000-4000-8000-000000281401','00000000-0000-4000-8000-000000281002','confirmed','A one','A one',NULL),
 ('00000000-0000-4000-8000-000000281402','00000000-0000-4000-8000-000000281002','confirmed','A two','A two',NULL),
 ('00000000-0000-4000-8000-000000281403','00000000-0000-4000-8000-000000281002','confirmed','Already read','Already read',clock_timestamp()),
 ('00000000-0000-4000-8000-000000281404','00000000-0000-4000-8000-000000281003','confirmed','B one','B one',NULL),
 ('00000000-0000-4000-8000-000000281405','00000000-0000-4000-8000-000000281003','confirmed','B two','B two',NULL);
INSERT INTO public.notifications(id,customer_id,type,title,body)
 SELECT gen_random_uuid(),'00000000-0000-4000-8000-000000281002',
  'confirmed','Bulk unread','Batch' FROM generate_series(1,51);

-- Branch-specific, cross-branch and Super Admin staff rows.
INSERT INTO public.staff_notifications(id,event_id,recipient_profile_id,branch_id,event_type,title,body,data)
VALUES
 ('00000000-0000-4000-8000-000000281501','00000000-0000-4000-8000-000000281601',
  '00000000-0000-4000-8000-000000281004',(SELECT id FROM qa281_branches WHERE label='A'),'inventory_low_stock','A own','A own','{}'),
 ('00000000-0000-4000-8000-000000281502','00000000-0000-4000-8000-000000281602',
  '00000000-0000-4000-8000-000000281004',(SELECT id FROM qa281_branches WHERE label='B'),'inventory_low_stock','A wrong branch','A wrong branch','{}'),
 ('00000000-0000-4000-8000-000000281503','00000000-0000-4000-8000-000000281603',
  '00000000-0000-4000-8000-000000281005',(SELECT id FROM qa281_branches WHERE label='B'),'inventory_low_stock','B own','B own','{}'),
 ('00000000-0000-4000-8000-000000281504','00000000-0000-4000-8000-000000281604',
  '00000000-0000-4000-8000-000000281001',(SELECT id FROM qa281_branches WHERE label='A'),'inventory_low_stock','Super A','Super A','{}'),
 ('00000000-0000-4000-8000-000000281505','00000000-0000-4000-8000-000000281605',
  '00000000-0000-4000-8000-000000281001',(SELECT id FROM qa281_branches WHERE label='B'),'inventory_low_stock','Super B','Super B','{}');

SELECT ok(has_function_privilege('authenticated','public.mark_all_my_notifications_read()','EXECUTE')
 AND NOT has_function_privilege('anon','public.mark_all_my_notifications_read()','EXECUTE')
 AND NOT has_function_privilege('service_role','public.mark_all_my_notifications_read()','EXECUTE'),
 'customer bulk RPC executable only by authenticated');
SELECT ok(has_function_privilege('authenticated','public.mark_all_my_staff_notifications_read()','EXECUTE')
 AND NOT has_function_privilege('anon','public.mark_all_my_staff_notifications_read()','EXECUTE')
 AND NOT has_function_privilege('service_role','public.mark_all_my_staff_notifications_read()','EXECUTE'),
 'staff bulk RPC executable only by authenticated');
SELECT ok((SELECT bool_and(pg_get_userbyid(proowner)='swiftpress_notification_owner'
 AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[])
 FROM pg_proc WHERE oid IN
 ('public.mark_all_my_notifications_read()'::regprocedure,
  'public.mark_all_my_staff_notifications_read()'::regprocedure)),
 'both bulk RPCs preserve the protected notification owner and search path');

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281002');
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_notifications()->>'unread_count','53','customer A owns 53 unread rows');
SELECT is(public.mark_all_my_notifications_read(),true,'customer A marks all rows, beyond page limit');
SELECT is(public.get_my_notifications()->>'unread_count','0','customer A unread becomes zero');
SELECT is(public.mark_all_my_notifications_read(),true,'customer bulk operation is idempotent');
SELECT throws_ok($$SELECT public.mark_all_my_staff_notifications_read()$$,
 '42501',NULL::text,'customer cannot mark staff inbox');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.notifications
 WHERE customer_id='00000000-0000-4000-8000-000000281003' AND read_at IS NULL),2::bigint,
 'customer B untouched after customer A bulk read');

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281003');
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_notifications()->>'unread_count','2','customer B reads only own unread');
SELECT is(public.mark_all_my_notifications_read(),true,'customer B marks own unread');
SELECT is(public.get_my_notifications()->>'unread_count','0','customer B unread becomes zero');
RESET ROLE;

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281004');
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role(),'branch_admin'::public.user_role,'onboarded A has current Branch Admin role');
SELECT is(public.get_my_staff_notifications()->>'unread_count','1','A sees only own branch staff row');
SELECT is(public.mark_all_my_staff_notifications_read(),true,'A marks only own branch');
SELECT is(public.get_my_staff_notifications()->>'unread_count','0','A branch inbox now read');
SELECT throws_ok($$SELECT public.mark_all_my_notifications_read()$$,
 '42501',NULL::text,'Branch Admin cannot mark customer inbox');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications
 WHERE id='00000000-0000-4000-8000-000000281502' AND read_at IS NULL),1::bigint,
 'cross-branch staff row remained unread');
SELECT is((SELECT count(*) FROM public.staff_notifications
 WHERE recipient_profile_id='00000000-0000-4000-8000-000000281005' AND read_at IS NULL),1::bigint,
 'branch B recipient untouched after A bulk read');

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281005');
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_staff_notifications()->>'unread_count','1','B sees own branch row');
SELECT is(public.mark_all_my_staff_notifications_read(),true,'B marks own branch');
SELECT is(public.get_my_staff_notifications()->>'unread_count','0','B unread becomes zero');
RESET ROLE;

SELECT pg_temp.actor281('00000000-0000-4000-8000-000000281001');
SET LOCAL ROLE authenticated;
SELECT is(public.get_my_staff_notifications()->>'unread_count','2','Super Admin sees both assigned branch rows');
SELECT is(public.mark_all_my_staff_notifications_read(),true,'Super Admin marks both assigned branches');
SELECT is(public.get_my_staff_notifications()->>'unread_count','0','Super Admin unread becomes zero');
SELECT throws_ok($$SELECT public.mark_all_my_notifications_read()$$,
 '42501',NULL::text,'Super Admin cannot mark customer inbox');
RESET ROLE;

SELECT is((SELECT count(*) FROM public.notifications
 WHERE customer_id IN ('00000000-0000-4000-8000-000000281002',
                       '00000000-0000-4000-8000-000000281003') AND read_at IS NULL),0::bigint,
 'both customer inboxes read without other-recipient mutation');
SELECT is((SELECT count(*) FROM public.staff_notifications
 WHERE id IN ('00000000-0000-4000-8000-000000281501',
              '00000000-0000-4000-8000-000000281503',
              '00000000-0000-4000-8000-000000281504',
              '00000000-0000-4000-8000-000000281505')
 AND read_at IS NULL),0::bigint,
 'all authorized staff rows read');
SELECT is((SELECT count(*) FROM public.staff_notifications
 WHERE id='00000000-0000-4000-8000-000000281502' AND read_at IS NULL),1::bigint,
 'unauthorized cross-branch row protected');

SELECT * FROM finish();
ROLLBACK;
