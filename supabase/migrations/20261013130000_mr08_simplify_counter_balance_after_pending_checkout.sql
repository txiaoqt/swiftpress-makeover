-- Human-approved counter policy; other terminality consumers remain unchanged.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE correction_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE correction_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE correction_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure);
DO $guard$ BEGIN
 IF md5(replace(pg_get_functiondef('public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure),chr(13),'')) NOT IN ('937104cdddeb117f0c3491138a76f01b','1f7154a34f971b31516767fa048fa7e0')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure AND proowner='swiftpress_registered_order_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog'])
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_registered_order_owner' AND (rolcanlogin OR rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR has_function_privilege('anon','public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)','EXECUTE')
 OR has_function_privilege('service_role','public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)','EXECUTE') THEN
 RAISE EXCEPTION 'Unexpected protected counter collection baseline' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=replace(pg_get_functiondef('public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)'::regprocedure),chr(13),'');
 old text:=' PERFORM public.swiftpress_mr08_assert_attempts_terminal(s.id);';
BEGIN
 IF (length(d)-length(replace(d,old,'')))/length(old)<>1 THEN
 RAISE EXCEPTION 'Unexpected counter terminality call' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,old,' -- Pending provider attempts do not block verified physical balance collection.');
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM correction_members EXCEPT SELECT * FROM pg_auth_members)
 UNION ALL(SELECT * FROM pg_auth_members EXCEPT SELECT * FROM correction_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM correction_schema)
 OR EXISTS(SELECT 1 FROM correction_functions b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
 RAISE EXCEPTION 'Correction changed protected function metadata or leaked temporary authority' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
