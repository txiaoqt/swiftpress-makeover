BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cp03a_finality_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres'
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_finality_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'CP03A finality authority baseline mismatch'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
DO $patch$
DECLARE def text; old_fragment text; new_fragment text;
BEGIN
 def:=replace(pg_get_functiondef('public.finish_abandoned_operational_retry(uuid,uuid,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$ IF NOT eligible THEN result:='protected';
 ELSIF p_outcome IN ('absent','acknowledged') AND NOT coalesce(absent_ok,false) THEN result:='uncertain'; END IF;$old$;
 new_fragment:=$new$ -- Once the version-pinned, DB-authorized provider DELETE was dispatched
 -- and the exact provider response plus independent Storage absence is proven,
 -- the physical object will (correctly) be missing from legacy eligibility.
 -- Do not reclassify a proved physical erasure as protected because of that absence.
 IF p_outcome='acknowledged' AND coalesce(absent_ok,false) AND ar.dispatched_at IS NOT NULL THEN
  result:='acknowledged';
 ELSIF NOT eligible THEN result:='protected';
 ELSIF p_outcome IN ('absent','acknowledged') AND NOT coalesce(absent_ok,false) THEN
  result:='uncertain';
 END IF;$new$;
 IF (length(def)-length(replace(def,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION 'CP03A finality baseline drift'; END IF;
 EXECUTE replace(def,old_fragment,new_fragment);
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_finality_members)
 UNION ALL(SELECT * FROM cp03a_finality_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
    WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'CP03A finality authority not restored'; END IF;
END $post$;
COMMIT;