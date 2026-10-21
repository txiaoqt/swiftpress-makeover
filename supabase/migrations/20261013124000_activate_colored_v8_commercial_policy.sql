-- Human-controlled final step after compatible frontend, accepting DB, worker drain/deploy.
-- Old workers fail closed on V8. A controlled maintenance window is mandatory.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE v8_activation_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE v8_activation_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE oid='public.get_file_analyzer_colored_commercial_policy()'::regprocedure;
DO $ready$ BEGIN
 IF to_regprocedure('public.swiftpress_colored_v8_evidence_valid(jsonb,numeric,text)') IS NULL
 OR to_regprocedure('public.swiftpress_colored_commercial_evidence_valid(jsonb,numeric,text)') IS NULL
 OR (SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace AND prosrc LIKE '%colored-printable-color-v8%' AND proname IN('complete_guest_file_analysis','complete_registered_customer_file_analysis','calculate_colored_print_cost_engine','calculate_registered_customer_colored_print_cost_engine','confirm_registered_customer_paymongo_payment','swiftpress_colored_snapshot_production_counts'))<>6 THEN
 RAISE EXCEPTION 'The complete accepting V8 contract must precede activation' USING ERRCODE='55000'; END IF;
END $ready$;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $activate$
DECLARE d text:=pg_get_functiondef('public.get_file_analyzer_colored_commercial_policy()'::regprocedure);
BEGIN
 IF position('colored-v7-mr02-visual-only-bw-text-v1' IN d)=0 THEN RAISE EXCEPTION 'Unexpected advertised Colored policy' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,'colored-v7-mr02-visual-only-bw-text-v1','colored-v8-mr02-neutral-black-text-v1');
END $activate$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM v8_activation_members EXCEPT SELECT * FROM pg_auth_members) UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM v8_activation_members))
 OR EXISTS(SELECT 1 FROM v8_activation_metadata b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
 OR has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') THEN
 RAISE EXCEPTION 'V8 activation changed protected metadata or authority' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
