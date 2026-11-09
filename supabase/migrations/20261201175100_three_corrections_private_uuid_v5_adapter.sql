-- Follow-up to the three controlled corrections after installation of 175000.
-- Fix only the batch child-ID owner boundary, not application/business rules.
-- The protected transfer owner must NOT gain broad extensions schema usage.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='45s';

DO $preflight$
DECLARE v_definition text;
BEGIN
  IF current_user IS DISTINCT FROM 'postgres'
    OR to_regnamespace('swiftpress_transfer_batches') IS NULL
    OR (SELECT pg_get_userbyid(nspowner) FROM pg_namespace
        WHERE nspname='swiftpress_transfer_batches') IS DISTINCT FROM 'swiftpress_transfer_owner'
    OR to_regprocedure('swiftpress_transfer_batches.child_id(uuid,uuid)') IS NOT NULL
    OR to_regprocedure('public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)') IS NULL
    OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
        WHERE oid='public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure)
      IS DISTINCT FROM 'swiftpress_transfer_owner'
    OR has_schema_privilege('swiftpress_transfer_owner','extensions','USAGE')
    OR (SELECT count(*) FROM pg_auth_members m
        WHERE m.member='postgres'::regrole AND m.grantor='supabase_admin'::regrole
          AND m.roleid='swiftpress_transfer_owner'::regrole
          AND m.admin_option AND NOT m.inherit_option AND NOT m.set_option)<>1
    OR EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='postgres'::regrole
      AND m.grantor='postgres'::regrole AND m.roleid='swiftpress_transfer_owner'::regrole)
    OR has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
  THEN RAISE EXCEPTION 'Batch UUID adapter prerequisite mismatch; stop for Architecture review'
    USING ERRCODE='55000'; END IF;
  v_definition:=pg_get_functiondef('public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure);
  IF (length(v_definition)-length(replace(v_definition,
        'extensions.uuid_generate_v5(p_request_id,v_item_id::text)','')))
      /length('extensions.uuid_generate_v5(p_request_id,v_item_id::text)')<>1
  THEN RAISE EXCEPTION 'Batch child UUID call differs from reviewed predecessor'
    USING ERRCODE='55000'; END IF;
END $preflight$;

-- Temporary non-inheriting SET membership to administer the private schema.
GRANT swiftpress_transfer_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_transfer_owner;
GRANT USAGE,CREATE ON SCHEMA swiftpress_transfer_batches TO postgres;
RESET ROLE;

-- Only this fixed UUID v5 operation may execute using the extension-capable
-- postgres owner. No read/write tables, caller-selected function or dynamic SQL.
CREATE FUNCTION swiftpress_transfer_batches.child_id(p_request_id uuid,p_item_id uuid)
RETURNS uuid LANGUAGE sql IMMUTABLE STRICT SECURITY DEFINER
SET search_path=pg_catalog AS $uuid$
  SELECT extensions.uuid_generate_v5(p_request_id,p_item_id::text);
$uuid$;
REVOKE ALL ON FUNCTION swiftpress_transfer_batches.child_id(uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_transfer_batches.child_id(uuid,uuid)
  TO swiftpress_transfer_owner;

SET LOCAL ROLE swiftpress_transfer_owner;
REVOKE USAGE,CREATE ON SCHEMA swiftpress_transfer_batches FROM postgres;
RESET ROLE;

-- Preserve the protected function's owner, ACL, return contract and all logic
-- except the one inaccessible schema-qualified UUID v5 expression.
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
DO $patch$
DECLARE v_definition text;v_old text:='extensions.uuid_generate_v5(p_request_id,v_item_id::text)';
  v_new text:='swiftpress_transfer_batches.child_id(p_request_id,v_item_id)';
BEGIN
  v_definition:=pg_get_functiondef('public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure);
  IF (length(v_definition)-length(replace(v_definition,v_old,'')))/length(v_old)<>1
  THEN RAISE EXCEPTION 'Batch UUID expression changed during installation'
    USING ERRCODE='55000'; END IF;
  EXECUTE replace(v_definition,v_old,v_new);
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;

DO $postflight$
BEGIN
  IF (SELECT pg_get_userbyid(proowner) FROM pg_proc
       WHERE oid='swiftpress_transfer_batches.child_id(uuid,uuid)'::regprocedure)
         IS DISTINCT FROM 'postgres'
    OR (SELECT prosecdef AND provolatile='i' AND proisstrict
         AND proconfig=ARRAY['search_path=pg_catalog']::text[]
         FROM pg_proc WHERE oid='swiftpress_transfer_batches.child_id(uuid,uuid)'::regprocedure)
         IS DISTINCT FROM true
    OR NOT has_function_privilege('swiftpress_transfer_owner',
       'swiftpress_transfer_batches.child_id(uuid,uuid)','EXECUTE')
    OR has_function_privilege('authenticated',
       'swiftpress_transfer_batches.child_id(uuid,uuid)','EXECUTE')
    OR has_function_privilege('service_role',
       'swiftpress_transfer_batches.child_id(uuid,uuid)','EXECUTE')
    OR has_schema_privilege('swiftpress_transfer_owner','extensions','USAGE')
    OR has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
    -- postgres inherits pg_read_all_data (schema USAGE without direct ACL).
    -- Inspect the explicit grants instead of effective privileges so a
    -- system-level read privilege is not misclassified as leaked installer
    -- authority. This is the same check as the installed 175000 migration.
    OR EXISTS(SELECT 1 FROM pg_namespace n CROSS JOIN LATERAL
        aclexplode(coalesce(n.nspacl,'{}'::aclitem[])) a
        WHERE n.nspname='swiftpress_transfer_batches'
          AND a.grantee='postgres'::regrole
          AND a.privilege_type IN ('CREATE','USAGE'))
    OR EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='postgres'::regrole
        AND m.grantor='postgres'::regrole
        AND m.roleid='swiftpress_transfer_owner'::regrole)
    OR (SELECT pg_get_userbyid(proowner) FROM pg_proc
        WHERE oid='public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure)
        IS DISTINCT FROM 'swiftpress_transfer_owner'
    OR (SELECT position('swiftpress_transfer_batches.child_id(p_request_id,v_item_id)' in prosrc)>0
        FROM pg_proc WHERE oid='public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure)
        IS DISTINCT FROM true
    OR NOT has_function_privilege('authenticated',
       'public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)','EXECUTE')
  THEN RAISE EXCEPTION 'Batch UUID adapter postflight mismatch' USING ERRCODE='55000';
  END IF;
END $postflight$;

COMMIT;
