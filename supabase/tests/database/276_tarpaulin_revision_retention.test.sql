BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres'
 OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on'
 THEN RAISE EXCEPTION 'Explicit disposable local test required' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE revision276_clock AS SELECT statement_timestamp() AS t;
-- The private function stays inaccessible to postgres and browser/API roles.
-- A rollback-only SECURITY DEFINER wrapper tests its behavior as its owner.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $temp$ DECLARE ns name; BEGIN
 SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
 EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
END $temp$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.revision276_safe_after(
 p_status text,p_completed_at timestamptz,p_approved_at timestamptz,
 p_version integer,p_now timestamptz) RETURNS boolean
 LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_file_retention.tarpaulin_revision_safe_after($1,$2,$3,$4,$5)
$f$;
REVOKE ALL ON FUNCTION pg_temp.revision276_safe_after(text,timestamptz,timestamptz,integer,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.revision276_safe_after(text,timestamptz,timestamptz,integer,timestamptz) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
SELECT ok(NOT pg_temp.revision276_safe_after('pending',t-interval '4 hours',t-interval '5 hours',1,t),'pending protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('confirmed',t-interval '4 hours',t-interval '5 hours',1,t),'confirmed protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('processing',t-interval '4 hours',t-interval '5 hours',1,t),'processing protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('ready_for_claiming',t-interval '4 hours',t-interval '5 hours',1,t),'ready_for_claiming protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '59 minutes',t-interval '2 hours',1,t),'completed less than 1 hour protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '1 hour',t-interval '2 hours',1,t),'signed upload window still protected at 1h') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '2 hours',t-interval '3 hours',1,t),'signed upload window still protected at 2h') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '2 hours 59 minutes',t-interval '4 hours',1,t),'just before final gate protected') FROM revision276_clock;
SELECT ok(pg_temp.revision276_safe_after('completed',t-interval '3 hours',t-interval '4 hours',1,t),'completed plus 3h eligible') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '4 hours',NULL,1,t),'missing customer approval protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '4 hours',t-interval '5 hours',0,t),'missing version protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '4 hours',t-interval '3 hours',1,t),'approval after completion protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',NULL,t-interval '4 hours',1,t),'missing completion time protected') FROM revision276_clock;
SELECT ok(NOT pg_temp.revision276_safe_after('completed',t-interval '4 hours',t-interval '5 hours',1,NULL),'missing clock protected') FROM revision276_clock;
SELECT ok(has_column_privilege('swiftpress_function_owner','public.order_files','tarpaulin_layout_revision_approved_at','SELECT'),'classification reads approval');
SELECT ok(has_column_privilege('swiftpress_function_owner','public.order_files','tarpaulin_layout_revision_version','SELECT'),'classification reads version');
SELECT ok((SELECT position('revision_upload_window_or_approval_unproven' IN prosrc)>0 FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure),'classifier checks revision window');
SELECT ok((SELECT position('has_unresolved_draft_writes' IN prosrc)<position('tarpaulin_revision_safe_after' IN prosrc) FROM pg_proc WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure),'writer safety check precedes revision eligibility');
SELECT ok((SELECT position('objects.object_id=excluded.object_id' IN prosrc)>0 AND position('objects.storage_version=excluded.storage_version' IN prosrc)>0 AND position('objects.bytes=excluded.bytes' IN prosrc)>0 FROM pg_proc WHERE oid='public.coordinate_file_retention(integer)'::regprocedure),'deferred rescan retains object identity');
SELECT ok(NOT has_function_privilege('service_role','swiftpress_file_retention.tarpaulin_revision_safe_after(text,timestamptz,timestamptz,integer,timestamptz)','EXECUTE'),'helper not exposed as RPC');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE'),'migration restores public schema CREATE lockdown');
SELECT * FROM finish();
ROLLBACK;
