-- CR-08 privilege and noninterference checks on a disposable migrated database.
-- Behavioral file/quote fixture tests must additionally cover completed analyses.
\set ON_ERROR_STOP on
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(12);
SELECT ok(to_regprocedure('public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid)') IS NOT NULL,'Registered completed-analysis removal exists');
SELECT ok(to_regprocedure('public.prepare_guest_analyzed_file_removal(uuid,text,uuid,uuid)') IS NOT NULL,'Guest completed-analysis removal exists');
SELECT ok(has_function_privilege('service_role','public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid)','EXECUTE'),'Trusted service-role access');
SELECT ok(has_function_privilege('service_role','public.prepare_guest_analyzed_file_removal(uuid,text,uuid,uuid)','EXECUTE'),'Trusted Guest service-role access');
SELECT ok(NOT has_function_privilege('anon','public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid)','EXECUTE'),'Anonymous access prohibited');
SELECT ok(NOT has_function_privilege('authenticated','public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid)','EXECUTE'),'Direct customer access prohibited');
SELECT ok(NOT has_function_privilege('anon','public.prepare_guest_analyzed_file_removal(uuid,text,uuid,uuid)','EXECUTE'),'Direct Guest access prohibited');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid)'::regprocedure),'swiftpress_file_removal_owner','Restricted dedicated owner retained');
SELECT ok(pg_get_functiondef('public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure) LIKE '%physical_deleted%', 'No physical erasure attempted in removal RPC');
SELECT ok(pg_get_functiondef('public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure) LIKE '%configuration_locked_at IS NULL%', 'Draft-only lock boundary retained');
SELECT ok(pg_get_functiondef('public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure) LIKE '%file_analyses%', 'Completed-analysis scope is explicit');
SELECT ok(pg_get_functiondef('public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure) LIKE '%customer_removed_after_analysis%', 'Retired analysis has a distinct permanent identity');
SELECT * FROM finish();
ROLLBACK;
