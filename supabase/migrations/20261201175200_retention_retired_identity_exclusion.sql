-- Retention/retired-CP03A compatibility. Add only the tombstone anti-join.
-- Both historical QA and currently hosted verified baselines are supported.
-- Never rewrite Storage controls, cleanup identities, retention object state,
-- review reconciliation, protected privileges or existing branch logic.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';

DO $preflight$
DECLARE
  v_src text;
  v_anchor constant text :=
    'AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)';
  v_exclusion constant text :=
    'AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)';
BEGIN
  IF current_user <> 'postgres'
    OR to_regprocedure('public.coordinate_file_retention(integer)') IS NULL
    OR to_regclass('swiftpress_abandoned_drafts.cleanup_queue') IS NULL
    OR NOT EXISTS (
      SELECT 1 FROM pg_proc
      WHERE oid='public.coordinate_file_retention(integer)'::regprocedure
        AND proowner='swiftpress_function_owner'::regrole
        AND prosecdef AND provolatile='v'
        AND proconfig=ARRAY['search_path=pg_catalog','statement_timeout=5s']::text[]
        AND md5(replace(prosrc,E'\r\n',E'\n')) IN
          ('578b730a12916091c73ef8ff50fb9eaf',
           '43c117797ea980e059e9e904ff4122c0')
    )
    OR (SELECT count(*) FROM pg_trigger
        WHERE tgfoid='public.cp03a_guard_cleanup_tombstone()'::regprocedure
          AND NOT tgisinternal AND tgenabled='O')<>6
    OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
    OR EXISTS(SELECT 1 FROM pg_auth_members m
        WHERE m.member='postgres'::regrole
          AND m.roleid='swiftpress_function_owner'::regrole
          AND m.grantor='postgres'::regrole)
    OR NOT EXISTS(SELECT 1 FROM pg_auth_members m
        WHERE m.member='postgres'::regrole
          AND m.roleid='swiftpress_function_owner'::regrole
          AND m.grantor='supabase_admin'::regrole
          AND m.admin_option AND NOT m.inherit_option AND NOT m.set_option)
  THEN
    RAISE EXCEPTION 'Retention/tombstone baseline differs: Architecture reconciliation required'
      USING ERRCODE='55000';
  END IF;

  SELECT prosrc INTO v_src FROM pg_proc
  WHERE oid='public.coordinate_file_retention(integer)'::regprocedure;
  IF (length(v_src)-length(replace(v_src,v_anchor,'')))/length(v_anchor)<>1
     OR position(v_exclusion IN v_src)>0
  THEN RAISE EXCEPTION 'Retention candidate selector anchor changed' USING ERRCODE='55000'; END IF;
END $preflight$;

-- Transaction-scoped owner authority, matching existing protected migrations.
GRANT swiftpress_function_owner TO postgres
  WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

DO $patch$
DECLARE
  v_oid oid:='public.coordinate_file_retention(integer)'::regprocedure;
  v_anchor constant text :=
    'AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)';
  v_insert constant text := E'\n  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)';
  v_before text;
  v_def text;
  v_after text;
BEGIN
  SELECT prosrc,pg_get_functiondef(oid) INTO v_before,v_def
    FROM pg_proc WHERE oid=v_oid;
  IF v_before IS NULL OR v_def IS NULL
    OR (length(v_def)-length(replace(v_def,v_anchor,'')))/length(v_anchor)<>1
  THEN RAISE EXCEPTION 'Retention function definition changed during update' USING ERRCODE='55000'; END IF;
  EXECUTE replace(v_def,v_anchor,v_anchor||v_insert);
  SELECT prosrc INTO v_after FROM pg_proc WHERE oid=v_oid;
  IF v_after IS DISTINCT FROM replace(v_before,v_anchor,v_anchor||v_insert)
    OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=v_oid
      AND proowner='swiftpress_function_owner'::regrole AND prosecdef
      AND proconfig=ARRAY['search_path=pg_catalog','statement_timeout=5s']::text[])
  THEN RAISE EXCEPTION 'Retention update changed more than approved anti-join' USING ERRCODE='55000'; END IF;
END $patch$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members
     WHERE member='postgres'::regrole
     AND roleid='swiftpress_function_owner'::regrole AND grantor='postgres'::regrole)
   OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Transient retention owner privilege not restored' USING ERRCODE='55000'; END IF;
END $postflight$;
COMMIT;
