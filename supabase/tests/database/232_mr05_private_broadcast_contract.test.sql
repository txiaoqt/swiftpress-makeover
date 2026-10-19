-- MR-05 Package A catalog and authorization checks. Runtime delivery needs
-- separate connected-client QA with Realtime initialized.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

SELECT ok(to_regclass('realtime.messages') IS NOT NULL
  AND to_regprocedure('realtime.send(jsonb,text,text,boolean)') IS NOT NULL,
  'private Broadcast primitives exist');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolsuper AND NOT rolinherit AND NOT rolcreatedb
  AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls
  FROM pg_roles WHERE rolname='swiftpress_mr05_broadcast_owner'),
  'Broadcast function owner is isolated and cannot log in');
SELECT ok(NOT has_schema_privilege('swiftpress_mr05_broadcast_owner','public','CREATE'),
  'Broadcast owner has no persistent public CREATE privilege');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_mr05_emit(text,text,text)','EXECUTE')
  AND NOT has_function_privilege('anon','public.swiftpress_mr05_emit(text,text,text)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.swiftpress_mr05_emit(text,text,text)','EXECUTE'),
  'browser and API roles cannot forge invalidations through helper');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_mr05_broadcast_owner'
  AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc WHERE oid='public.swiftpress_mr05_can_subscribe(text)'::regprocedure),
  'topic authorization uses dedicated fixed-path definer');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_notification_owner'
  AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc WHERE oid='public.swiftpress_notify_configuration_changes(text,jsonb,jsonb)'::regprocedure),
  'configuration observer retains protected owner and search path');
SELECT ok((SELECT prosrc LIKE '%swiftpress_emit_staff_notification%'
  AND prosrc LIKE '%swiftpress_mr05_emit%'
  FROM pg_proc WHERE oid='public.swiftpress_notify_configuration_changes(text,jsonb,jsonb)'::regprocedure),
  'configuration observer retains notification and adds invalidation');
SELECT is((SELECT count(*)::int FROM pg_trigger WHERE tgenabled<>'D' AND
  (tgrelid,tgname) IN (
    ('public.branch_inventory'::regclass,'mr05_inventory_invalidate'),
    ('public.interbranch_stock_events'::regclass,'mr05_transfer_invalidate'),
    ('public.orders'::regclass,'mr05_order_invalidate'),
    ('public.queue_entries'::regclass,'mr05_queue_invalidate'))),4,
  'four authoritative mutation sources have enabled invalidation triggers');
SELECT is((SELECT count(*)::int FROM pg_trigger WHERE tgenabled<>'D' AND
  (tgrelid,tgname) IN (
    ('public.notifications'::regclass,'mr05_customer_notification_invalidate'),
    ('public.staff_notifications'::regclass,'mr05_staff_notification_invalidate'))),2,
  'customer and staff persisted notification changes have invalidation triggers');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime'
  AND tablename='messages' AND policyname='swiftpress_mr05_private_broadcast_read'
  AND roles @> ARRAY['authenticated']::name[]),
  'authenticated private read policy exists');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime'
  AND tablename='messages' AND policyname='swiftpress_mr05_private_broadcast_scope'
  AND permissive='RESTRICTIVE' AND cmd='SELECT'),
  'SwiftPress topic scope cannot be bypassed by another permissive policy');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime'
  AND tablename='messages' AND policyname='swiftpress_mr05_no_client_publish'
  AND permissive='RESTRICTIVE'),
  'client publishing to SwiftPress topics is restricted');
SELECT ok(has_column_privilege('swiftpress_mr05_broadcast_owner','realtime.messages','payload','INSERT')
  AND NOT has_table_privilege('swiftpress_mr05_broadcast_owner','realtime.messages','UPDATE')
  AND NOT has_table_privilege('swiftpress_mr05_broadcast_owner','realtime.messages','DELETE'),
  'dedicated emitter can insert but cannot change or delete messages');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime'
  AND tablename='messages' AND policyname='swiftpress_mr05_emitter_insert'
  AND permissive='PERMISSIVE' AND cmd='INSERT'
  AND roles @> ARRAY['swiftpress_mr05_broadcast_owner']::name[])
  AND NOT has_function_privilege('authenticated','public.swiftpress_mr05_emit(text,text,text)','EXECUTE'),
  'emitter-only RLS insert policy does not grant browser publishing');
SELECT is((SELECT count(*)::int FROM pg_publication_tables
  WHERE pubname='supabase_realtime' AND schemaname='public'
    AND tablename IN ('branch_inventory','inventory_transactions','orders','queue_entries',
      'interbranch_stock_requests','interbranch_stock_events','staff_notifications')),0,
  'protected application tables are not broadly published');

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000208001','MR05 A','Test',true),
 ('00000000-0000-4000-8000-000000208002','MR05 B','Test',true);
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND is_active;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000208011','authenticated','authenticated','mr05-a@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208012','authenticated','authenticated','mr05-b@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208013','authenticated','authenticated','mr05-super@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000208014','authenticated','authenticated','mr05-customer@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000208011','MR05 A','branch_admin','00000000-0000-4000-8000-000000208001',true),
 ('00000000-0000-4000-8000-000000208012','MR05 B','branch_admin','00000000-0000-4000-8000-000000208002',true),
 ('00000000-0000-4000-8000-000000208013','MR05 Super','super_admin',NULL,true),
 ('00000000-0000-4000-8000-000000208014','MR05 Customer','customer',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000208011',true);
SET LOCAL ROLE authenticated;
SELECT ok(public.swiftpress_mr05_can_subscribe('swiftpress:branch:00000000-0000-4000-8000-000000208001'),
  'assigned active Branch Admin may subscribe to own branch');
SELECT ok(NOT public.swiftpress_mr05_can_subscribe('swiftpress:branch:00000000-0000-4000-8000-000000208002')
  AND NOT public.swiftpress_mr05_can_subscribe('swiftpress:super'),
  'Branch Admin cannot subscribe to another branch or Super Admin topic');
SELECT ok(public.swiftpress_mr05_can_subscribe('swiftpress:configuration'),
  'active assigned Branch Admin may receive approved operational invalidation');
SELECT ok(public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:staff:00000000-0000-4000-8000-000000208011')
 AND NOT public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:staff:00000000-0000-4000-8000-000000208012'),
 'Branch Admin notification subscription is restricted to its own active profile');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000208013',true);
SET LOCAL ROLE authenticated;
SELECT ok(public.swiftpress_mr05_can_subscribe('swiftpress:super')
  AND public.swiftpress_mr05_can_subscribe('swiftpress:branch:00000000-0000-4000-8000-000000208002')
  AND public.swiftpress_mr05_can_subscribe('swiftpress:configuration'),
  'active Super Admin may subscribe to approved global and branch topics');
SELECT ok(public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:staff:00000000-0000-4000-8000-000000208013')
 AND NOT public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:staff:00000000-0000-4000-8000-000000208011'),
 'Super Admin notification subscription is restricted to its own profile');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000208014',true);
SET LOCAL ROLE authenticated;
SELECT ok(NOT public.swiftpress_mr05_can_subscribe('swiftpress:super')
  AND NOT public.swiftpress_mr05_can_subscribe('swiftpress:configuration')
  AND NOT public.swiftpress_mr05_can_subscribe('swiftpress:branch:00000000-0000-4000-8000-000000208001'),
  'customer cannot subscribe to staff topics');
SELECT ok(public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:customer:00000000-0000-4000-8000-000000208014')
 AND NOT public.swiftpress_mr05_can_subscribe(
 'swiftpress:notification:customer:00000000-0000-4000-8000-000000208011')
 AND NOT public.swiftpress_mr05_can_subscribe('swiftpress:notification:staff:not-a-uuid'),
 'customer notification subscription is own-account only and malformed topics fail closed');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','',true);
SET LOCAL ROLE anon;
SELECT ok(NOT has_function_privilege('anon','public.swiftpress_mr05_can_subscribe(text)','EXECUTE'),
  'anonymous role cannot call topic authorization helper');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
