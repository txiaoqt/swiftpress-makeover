-- Statement-local planning only. Reuse the SAME can_access_branch argument
-- on its exact current-branch match; all other arguments retain the original call.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE branch_policy_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE branch_policy_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE branch_policy_schema ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE branch_policy_originals ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p WHERE polrelid IN ('public.orders'::regclass,'public.queue_entries'::regclass);
DO $helpers$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM pg_proc WHERE oid IN ('public.can_access_branch(uuid)'::regprocedure,'public.current_branch_id()'::regprocedure,'public.current_profile_id()'::regprocedure,'public.current_user_role()'::regprocedure,'public.swiftpress_is_service_role_request()'::regprocedure) AND provolatile<>'s') THEN RAISE EXCEPTION 'Branch policy planning baseline requires review' USING ERRCODE='55000'; END IF;
END $helpers$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.orders'::regclass AND polname='orders_lifecycle_owner_select' AND md5(pg_get_expr(polqual,polrelid))='9649d181f7fa7a0f1a081148445a1bc2' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polwithcheck IS NULL AND polcmd='r' AND polpermissive) THEN RAISE EXCEPTION 'Branch policy predicate requires review' USING ERRCODE='55000'; END IF; END $guard$;
ALTER POLICY "orders_lifecycle_owner_select" ON public."orders" USING (((SELECT public.swiftpress_is_service_role_request()) OR ((customer_id = (SELECT public.current_profile_id())) AND (order_type = 'registered'::public.order_type) AND ((SELECT public.current_user_role()) = 'customer'::public.user_role)) OR (CASE WHEN branch_id = (SELECT public.current_branch_id()) THEN (SELECT public.can_access_branch(public.current_branch_id())) ELSE public.can_access_branch(branch_id) END)));
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.queue_entries'::regclass AND polname='queue_entries_lifecycle_owner_all' AND md5(pg_get_expr(polqual,polrelid))='cf20b35077545963952bb43395719dce' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND md5(pg_get_expr(polwithcheck,polrelid))='cf20b35077545963952bb43395719dce' AND polcmd='*' AND polpermissive) THEN RAISE EXCEPTION 'Branch policy predicate requires review' USING ERRCODE='55000'; END IF; END $guard$;
ALTER POLICY "queue_entries_lifecycle_owner_all" ON public."queue_entries" USING (((SELECT public.swiftpress_is_service_role_request()) OR (CASE WHEN branch_id = (SELECT public.current_branch_id()) THEN (SELECT public.can_access_branch(public.current_branch_id())) ELSE public.can_access_branch(branch_id) END)));
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM branch_policy_functions old JOIN pg_proc p USING(oid) WHERE old.metadata IS DISTINCT FROM to_jsonb(p))
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM branch_policy_members) UNION ALL (SELECT * FROM branch_policy_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM branch_policy_schema old JOIN pg_namespace n USING(oid) WHERE old.nspacl IS DISTINCT FROM n.nspacl)
 OR EXISTS(SELECT 1 FROM branch_policy_originals old JOIN pg_policy p USING(oid) WHERE old.metadata-'polqual' IS DISTINCT FROM to_jsonb(p)-'polqual')
 THEN RAISE EXCEPTION 'Branch planning correction changed protected authority' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
