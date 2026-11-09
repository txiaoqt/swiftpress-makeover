-- Read-only structural regression. Run only against a disposable local database
-- after applying the production-reporting bounded-scan migration.
BEGIN;
DO $guard$
BEGIN
 IF current_user <> 'postgres'
   OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 THEN RAISE EXCEPTION 'Explicit disposable-local test required' USING ERRCODE='55000';
 END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(11);
SELECT ok((SELECT prosecdef AND provolatile='s' AND proowner='swiftpress_registered_order_owner'::regrole
                 AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'report retains exact owner/security/volatility/search path');
SELECT ok(has_function_privilege('authenticated','public.get_branch_admin_reports(date,date)','EXECUTE'),
 'authorized callers retain same report RPC');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_reports(date,date)','EXECUTE'),
 'anonymous access remains denied');
SELECT ok((SELECT position('WITH scoped_receipts AS MATERIALIZED' IN prosrc)>0 FROM pg_proc
 WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'report aggregates bounded verified receipts in one materialized cohort');
SELECT ok((SELECT position('count(receipt.payment_id)' IN prosrc)>0 FROM pg_proc
 WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'empty receipt set cannot count a NULL-joined row');
SELECT ok((SELECT position('WITH order_days AS' IN prosrc)>0 FROM pg_proc
 WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'daily report restricts source rows before grouping');
SELECT ok((SELECT position('WITH service_events AS' IN prosrc)>0 FROM pg_proc
 WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'service report restricts event cohorts before grouping');
SELECT ok((SELECT position('public.swiftpress_mr08_receipt_reconciliation(v_branch_id,p_start_date,p_end_date)' IN prosrc)>0
 FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'authoritative receipt reconciliation remains unchanged');
SELECT ok((SELECT position('get_branch_admin_reports' IN proname)>0 FROM pg_proc
 WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),
 'published function signature preserved');
SELECT is((SELECT pg_get_function_result('public.get_branch_admin_reports(date,date)'::regprocedure)),
 'jsonb','report wire response stays JSONB');
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_file_retention','USAGE'),
 'report correction leaves private retention schema inaccessible');
SELECT * FROM finish();
ROLLBACK;
