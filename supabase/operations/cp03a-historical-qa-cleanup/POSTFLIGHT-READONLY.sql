-- Human operator read-only catalog/monitoring. Contains no activation or DELETE.
SELECT current_user,current_database(),clock_timestamp();
SELECT lifecycle_enabled,eligibility_enabled,deletion_enabled,schedule_enabled,
 writer_boundary_enabled,identity_mapping_ready,writer_model_accepted
 FROM swiftpress_abandoned_drafts.coordinator;
SELECT * FROM swiftpress_historical_qa.policy;
SELECT id,reference,created_at,expires_at,provider_writer_closure FROM swiftpress_historical_qa.checkpoints ORDER BY created_at DESC LIMIT 5;
SELECT * FROM swiftpress_historical_qa.activation_events ORDER BY recorded_at DESC LIMIT 10;
SELECT a.file_id,a.id,a.claim_id,a.path,a.object_id,a.storage_version,a.bytes,a.generation,a.state,
 a.claimed_at,a.dispatched_at,r.outcome,r.accepted_absence,r.recorded_at,
 EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id='order-files' AND o.name=a.path) AS catalog_present_now
 FROM swiftpress_historical_qa.authorizations a LEFT JOIN swiftpress_historical_qa.results r ON r.authorization_id=a.id
 ORDER BY a.claimed_at DESC NULLS LAST,a.id LIMIT 80;
SELECT * FROM swiftpress_historical_qa.completions ORDER BY recorded_at DESC LIMIT 40;
SELECT * FROM swiftpress_historical_qa.observations ORDER BY observed_at DESC LIMIT 80;
SELECT c.relname,pg_get_userbyid(c.relowner) AS owner,c.relrowsecurity,c.relforcerowsecurity,
 has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE') AS anon_access,
 has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE') AS browser_access,
 has_table_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE,DELETE') AS service_table_access
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='swiftpress_historical_qa' AND c.relkind='r';
SELECT p.oid::regprocedure,pg_get_userbyid(p.proowner),p.prosecdef,p.proconfig,
 has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
 has_function_privilege('authenticated',p.oid,'EXECUTE') AS browser_execute,
 has_function_privilege('service_role',p.oid,'EXECUTE') AS service_execute
 FROM pg_proc p WHERE p.proname LIKE '%historical_qa%';
SELECT roleid::regrole,member::regrole,grantor::regrole,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
SELECT version FROM supabase_migrations.schema_migrations WHERE version LIKE '20261130%' ORDER BY version;
SELECT pg_get_userbyid(relowner) AS storage_owner,relrowsecurity,relforcerowsecurity
 FROM pg_class WHERE oid='storage.objects'::regclass;
SELECT rolname,rolcanlogin,rolinherit,rolsuper,rolbypassrls,rolcreaterole,rolcreatedb
 FROM pg_roles WHERE rolname='swiftpress_function_owner';
SELECT a.attname,has_column_privilege('swiftpress_function_owner','storage.objects',a.attname,'SELECT') AS owner_select,
 has_column_privilege('swiftpress_function_owner','storage.objects',a.attname,'INSERT') AS owner_insert,
 has_column_privilege('swiftpress_function_owner','storage.objects',a.attname,'UPDATE') AS owner_update
 FROM pg_attribute a WHERE a.attrelid='storage.objects'::regclass AND a.attnum>0 AND NOT a.attisdropped;
