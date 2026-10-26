-- Prepared catalog probe only. Execute solely under separately authorized read-only access.
-- Compare results to the pinned canonical protected-source contract; no customer rows are read.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT current_database() AS database_name, current_user AS reader_role,
       current_setting('server_version') AS server_version;

SELECT version, name
FROM supabase_migrations.schema_migrations
ORDER BY version;

SELECT nspname AS schema_name, nspowner::regrole::text AS owner_role,
       nspacl AS schema_acl
FROM pg_namespace
WHERE nspname IN ('public','swiftpress_abandoned_drafts',
  'swiftpress_abandoned_draft_discovery','swiftpress_manual')
ORDER BY nspname;

SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       p.proowner::regrole::text AS owner_role, p.prosecdef AS security_definer,
       p.proconfig AS function_settings, p.proacl AS execute_acl,
       md5(pg_get_functiondef(p.oid)) AS definition_fingerprint
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE p.oid IN (
  to_regprocedure('public.swiftpress_mr05_emit(text,text,text)'),
  to_regprocedure('public.claim_managed_draft_write(uuid,text)'),
  to_regprocedure('public.start_managed_draft_storage_write(uuid,uuid)'),
  to_regprocedure('swiftpress_abandoned_drafts.register_upload(uuid)'),
  to_regprocedure('swiftpress_abandoned_drafts.assert_upload_open(uuid)'),
  to_regprocedure('swiftpress_abandoned_draft_discovery.legacy_file_proven_due(uuid,text)'),
  to_regprocedure('swiftpress_abandoned_draft_discovery.admit_due_legacy_objects()'),
  to_regprocedure('public.finish_abandoned_operational_retry(uuid,uuid,text,jsonb)'),
  to_regprocedure('public.claim_abandoned_operational_retry()')
)
ORDER BY n.nspname,p.proname,arguments;

SELECT n.nspname AS schema_name, c.relname AS relation_name,
       c.relowner::regrole::text AS owner_role, c.relacl AS relation_acl,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS force_rls
FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE (n.nspname,c.relname) IN (
  ('public','order_submissions'),('public','order_files'),
  ('swiftpress_abandoned_drafts','cleanup_queue')
)
ORDER BY n.nspname,c.relname;

SELECT n.nspname AS schema_name,c.relname AS relation_name,
       a.attname AS column_name,a.attacl AS column_acl
FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE a.attnum>0 AND NOT a.attisdropped
  AND (n.nspname,c.relname) IN (
    ('public','order_submissions'),('public','order_files')
  )
ORDER BY n.nspname,c.relname,a.attnum;

SELECT n.nspname AS schema_name,c.relname AS relation_name,p.polname AS policy_name,
       p.polcmd AS command,p.polpermissive AS permissive,
       pg_get_expr(p.polqual,p.polrelid) AS using_expression,
       pg_get_expr(p.polwithcheck,p.polrelid) AS with_check_expression
FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid
JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE (n.nspname,c.relname) IN (
  ('public','order_submissions'),('public','order_files'),
  ('swiftpress_abandoned_drafts','cleanup_queue')
)
ORDER BY n.nspname,c.relname,p.polname;

SELECT n.nspname AS schema_name,c.relname AS relation_name,t.tgname AS trigger_name,
       t.tgenabled AS enabled,t.tgfoid::regprocedure::text AS function_identity
FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE NOT t.tgisinternal AND (n.nspname,c.relname) IN (
  ('public','order_submissions'),('public','order_files'),('public','orders')
)
ORDER BY n.nspname,c.relname,t.tgname;

SELECT r.rolname AS granted_role,m.member::regrole::text AS member_role,
       m.grantor::regrole::text AS grantor_role,
       m.admin_option,m.inherit_option,m.set_option
FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.roleid
WHERE r.rolname LIKE 'swiftpress_%'
ORDER BY r.rolname,m.member::regrole::text;

COMMIT;
