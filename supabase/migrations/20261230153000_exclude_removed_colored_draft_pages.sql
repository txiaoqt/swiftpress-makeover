-- Match the active-file predicate already used by the registered draft totals.
-- No rewrite of existing quotes, orders, or payment records.
BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '3s';
CREATE TEMP TABLE colored_before ON COMMIT DROP AS
  SELECT oid, to_jsonb(p) - 'prosrc' AS metadata FROM pg_proc p
  WHERE oid = 'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure;
CREATE TEMP TABLE colored_members ON COMMIT DROP AS
  SELECT * FROM pg_auth_members WHERE roleid = 'swiftpress_colored_cost_owner'::regrole;
CREATE TEMP TABLE colored_acl ON COMMIT DROP AS
  SELECT nspacl FROM pg_namespace WHERE oid = 'public'::regnamespace;

-- The temporary SET membership is separate from the existing ADMIN membership.
GRANT swiftpress_colored_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $fix$
DECLARE
  target regprocedure := 'public.calculate_registered_customer_colored_print_cost_engine(uuid,uuid)'::regprocedure;
  definition text := replace(pg_get_functiondef(target), chr(13), '');
BEGIN
  IF md5(definition) <> '02afe31d18cd1d651ab9190110f7f466' THEN
    RAISE EXCEPTION 'Unexpected registered Colored Print calculator baseline';
  END IF;
  definition := replace(definition,
    'WHERE file_record.submission_id = p_submission_id;',
    'WHERE file_record.submission_id = p_submission_id AND file_record.deleted_at IS NULL;');
  definition := replace(definition,
    'WHERE file_record.submission_id=p_submission_id' || chr(10),
    'WHERE file_record.submission_id=p_submission_id AND file_record.deleted_at IS NULL' || chr(10));
  EXECUTE definition;
  IF regexp_count(pg_get_functiondef(target), 'file_record[.]deleted_at IS NULL') <> 3 THEN
    RAISE EXCEPTION 'Expected active files in totals, page charges and evidence checks';
  END IF;
END $fix$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;
DO $verify$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_proc p JOIN colored_before b ON b.oid=p.oid
                 WHERE to_jsonb(p)-'prosrc' = b.metadata)
    OR EXISTS ((SELECT * FROM colored_members EXCEPT SELECT * FROM pg_auth_members)
      UNION ALL (SELECT * FROM pg_auth_members WHERE roleid='swiftpress_colored_cost_owner'::regrole
                 EXCEPT SELECT * FROM colored_members))
    OR (SELECT nspacl FROM colored_acl) IS DISTINCT FROM
       (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) THEN
    RAISE EXCEPTION 'Unexpected calculator metadata or access change';
  END IF;
END $verify$;
COMMIT;
