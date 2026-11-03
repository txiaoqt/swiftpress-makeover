-- Separate Registered creation / absolute-retention compatibility correction.
-- Only the existing protected INSERT policy deadline predicate changes.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE retention_creation_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE retention_creation_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
CREATE TEMP TABLE retention_creation_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE retention_creation_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE retention_creation_columns ON COMMIT DROP AS SELECT attnum,attacl FROM pg_attribute WHERE attrelid='public.order_submissions'::regclass;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('row_security')<>'on'
 OR md5((SELECT jsonb_build_object('base',(SELECT jsonb_build_object(
'table',(SELECT jsonb_build_object('rls',relrowsecurity,'force',relforcerowsecurity,'kind',relkind,'owner',pg_get_userbyid(relowner),'acl',relacl::text) FROM pg_class WHERE oid='public.order_submissions'::regclass),
'owner',(SELECT jsonb_build_object('login',rolcanlogin,'inherit',rolinherit,'super',rolsuper,'bypass',rolbypassrls,'createrole',rolcreaterole,'createdb',rolcreatedb,'replication',rolreplication) FROM pg_roles WHERE rolname='swiftpress_function_owner'),
'update_columns',(SELECT jsonb_agg(attname ORDER BY attname) FROM pg_attribute WHERE attrelid='public.order_submissions'::regclass AND attnum>0 AND NOT attisdropped AND has_column_privilege('swiftpress_function_owner','public.order_submissions',attname,'UPDATE')),
'table_update',has_table_privilege('swiftpress_function_owner','public.order_submissions','UPDATE'),
'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'command',polcmd,'permissive',polpermissive,
'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END ORDER BY r) FROM unnest(polroles)r),
'using',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polname) FROM pg_policy
WHERE polrelid='public.order_submissions'::regclass AND ('swiftpress_function_owner'::regrole=ANY(polroles) OR 0=ANY(polroles))),
'members',(SELECT coalesce(jsonb_agg(jsonb_build_object('role',pg_get_userbyid(roleid),'member',pg_get_userbyid(member),'grantor',pg_get_userbyid(grantor),'admin',admin_option,'inherit',inherit_option,'set',set_option) ORDER BY roleid,member,grantor),'[]') FROM pg_auth_members WHERE member='swiftpress_function_owner'::regrole),
'functions',(SELECT jsonb_agg(jsonb_build_object('signature',oid::regprocedure::text,'owner',pg_get_userbyid(proowner),
'definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),
'acl',(SELECT jsonb_agg(jsonb_build_object('grantor',pg_get_userbyid(grantor),'grantee',CASE WHEN grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(grantee) END,'privilege',privilege_type,'grantable',is_grantable) ORDER BY grantor,grantee,privilege_type) FROM aclexplode(coalesce(proacl,acldefault('f',proowner))))) ORDER BY oid::regprocedure::text)
FROM pg_proc WHERE oid IN (
'public.current_profile_id()'::regprocedure,'public.current_user_role()'::regprocedure,'public.current_branch_id()'::regprocedure,
'public.is_branch_admin_for(uuid)'::regprocedure,'public.is_super_admin()'::regprocedure,'public.swiftpress_is_service_role_request()'::regprocedure,
'public.guard_absolute_draft_deadline()'::regprocedure,'public.enforce_completed_file_deadline()'::regprocedure,
'public.expire_manual_submission_at_deadline(uuid,uuid)'::regprocedure,'public.close_unpaid_manual_submission(uuid,uuid)'::regprocedure,
'public.swiftpress_mr09_guard_terminal_submission()'::regprocedure,'public.get_or_create_registered_customer_paymongo_payment(uuid)'::regprocedure,
'public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure,
'public.get_file_lifecycle_availability(uuid[])'::regprocedure)))),'triggers',(SELECT jsonb_agg(jsonb_build_object('table',tgrelid::regclass::text,'definition',pg_get_triggerdef(oid),'enabled',tgenabled) ORDER BY tgrelid::regclass::text,tgname) FROM pg_trigger WHERE tgfoid IN ('public.guard_absolute_draft_deadline()'::regprocedure,'public.enforce_completed_file_deadline()'::regprocedure,'public.guard_retention_object_references()'::regprocedure)),'create_rpc',(SELECT jsonb_build_object('definition',replace(pg_get_functiondef(oid),E'\r\n',E'\n'),'owner',pg_get_userbyid(proowner),'acl',proacl::text) FROM pg_proc WHERE oid='public.create_registered_customer_submission(uuid,text)'::regprocedure)))::text)<>'c6c0a1f1bd8e1a3d193a31cdd49193e7'
 OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled)
 THEN RAISE EXCEPTION 'Retention creation predecessor requires Architecture review' USING ERRCODE='55000'; END IF;
END $guard$;
-- BEFORE INSERT establishes this value before RLS WITH CHECK runs. Preserve
-- every existing authorization/default discriminator, accepting only that exact
-- absolute deadline. No nullable/extended deadline, grant or alternate owner.
ALTER POLICY order_submissions_protected_owner_insert_registered ON public.order_submissions
WITH CHECK ((public.current_user_role() = 'customer'::public.user_role) AND (customer_id = public.current_profile_id()) AND (order_type = 'registered'::public.order_type) AND (guest_session_id IS NULL) AND (EXISTS ( SELECT 1
   FROM public.branches branch_record
  WHERE ((branch_record.id = order_submissions.branch_id) AND (branch_record.is_active = true)))) AND (EXISTS ( SELECT 1
   FROM public.public_service_catalog service_record
  WHERE ((service_record.code = order_submissions.service_code) AND (service_record.allows_registered_orders = true)))) AND (status = 'draft'::public.submission_status) AND (book_title_line_count = 0) AND (book_name_count = 0) AND (quantity = 1) AND (total_pages IS NULL) AND (subtotal_amount = 0.00) AND (finishing_amount = 0.00) AND (addon_amount = 0.00) AND (total_amount = 0.00) AND (calculation_snapshot = '{}'::jsonb) AND (uses_provisional_configuration = false) AND (branch_locked_at IS NULL) AND (configuration_locked_at IS NULL) AND (isfinite(created_at) AND expires_at = created_at + interval '24 hours'));
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM retention_creation_functions b FULL JOIN pg_proc p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS(SELECT 1 FROM retention_creation_triggers b FULL JOIN pg_trigger t USING(oid) WHERE to_jsonb(t) IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM retention_creation_members) UNION ALL (SELECT * FROM retention_creation_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT attnum,attacl FROM pg_attribute WHERE attrelid='public.order_submissions'::regclass EXCEPT SELECT * FROM retention_creation_columns) UNION ALL (SELECT * FROM retention_creation_columns EXCEPT SELECT attnum,attacl FROM pg_attribute WHERE attrelid='public.order_submissions'::regclass))
 OR EXISTS(SELECT 1 FROM retention_creation_policies b FULL JOIN pg_policy p USING(oid)
 WHERE CASE WHEN p.polname='order_submissions_protected_owner_insert_registered' AND p.polrelid='public.order_submissions'::regclass
 THEN to_jsonb(p)-'polwithcheck' IS DISTINCT FROM b.metadata-'polwithcheck' ELSE to_jsonb(p) IS DISTINCT FROM b.metadata END)
 THEN RAISE EXCEPTION 'Retention creation changed protected metadata' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
