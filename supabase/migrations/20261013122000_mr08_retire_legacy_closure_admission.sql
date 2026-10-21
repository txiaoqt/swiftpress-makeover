-- October 13 approved local correction. Gate B attempt-finality rules are unchanged.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE correction_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE correction_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE correction_functions ON COMMIT DROP AS
 SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.close_mr08_order(uuid,text,boolean)'::regprocedure);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $patch$
DECLARE d text:=pg_get_functiondef('public.close_mr08_order(uuid,text,boolean)'::regprocedure);
BEGIN
 IF (length(d)-length(replace(d,$old$ IF o.status='completed' OR EXISTS$old$,'')))/length($old$ IF o.status='completed' OR EXISTS$old$)<>1 THEN
  RAISE EXCEPTION 'Unexpected inspected legacy closure baseline' USING ERRCODE='55000'; END IF;
 d:=replace(d,$old$ IF o.status='completed' OR EXISTS$old$,
 $new$ RAISE EXCEPTION 'New closures require the independent closure reason contract' USING ERRCODE='55000';
 IF o.status='completed' OR EXISTS$new$);
 EXECUTE d;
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
