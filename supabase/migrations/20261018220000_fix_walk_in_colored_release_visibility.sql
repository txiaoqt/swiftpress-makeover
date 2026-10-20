BEGIN;
SET LOCAL lock_timeout='2s';

-- Only transaction-local evidence tables are created; no application schema additions.
CREATE TEMP TABLE colored_release_before ON COMMIT DROP AS
SELECT
  (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_catalog.pg_proc p
    WHERE p.pronamespace='public'::regnamespace) AS functions,
  (SELECT jsonb_agg(to_jsonb(m) ORDER BY m.roleid,m.member,m.grantor)
    FROM pg_catalog.pg_auth_members m) AS memberships,
  (SELECT nspacl FROM pg_catalog.pg_namespace WHERE oid='public'::regnamespace) AS schema_acl,
  (SELECT jsonb_agg(jsonb_build_array(c.oid,c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid)
    FROM pg_catalog.pg_class c WHERE c.relnamespace='public'::regnamespace) AS relation_authority,
  (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_catalog.pg_policy p
    WHERE p.polname NOT IN ('order_submissions_file_analysis_owner_select_colored_walkin_rel','order_files_file_analysis_owner_select_colored_walkin_release','file_analyses_file_analysis_owner_select_colored_walkin_release','order_files_file_analysis_owner_select_walk_in')) AS other_policies;

DO $guard$
DECLARE baseline record; actual text;
BEGIN
  IF (SELECT count(*) FROM pg_catalog.pg_class WHERE relnamespace='public'::regnamespace AND relkind='r')<>41
    OR pg_catalog.to_regprocedure('public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)') IS NOT NULL
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_registered_order_owner'
      AND NOT (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolinherit OR rolreplication OR rolbypassrls))
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_file_analysis_owner'
      AND NOT (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolinherit OR rolreplication OR rolbypassrls))
    OR pg_catalog.has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
    OR pg_catalog.pg_has_role('postgres','swiftpress_registered_order_owner','SET')
    OR pg_catalog.has_any_column_privilege('swiftpress_file_analysis_owner','public.orders','SELECT')
    OR pg_catalog.has_any_column_privilege('swiftpress_file_analysis_owner','public.payments','SELECT')
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members
      WHERE (member='swiftpress_file_analysis_owner'::regrole OR roleid='swiftpress_file_analysis_owner'::regrole)
        AND (inherit_option OR set_option))
  THEN RAISE EXCEPTION 'Unexpected Colored release authority baseline'; END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc
    WHERE oid='public.swiftpress_order_financially_clear(uuid)'::regprocedure
      AND proowner='swiftpress_registered_order_owner'::regrole
      AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[])
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc
    WHERE oid='public.swiftpress_colored_release_inventory_metrics(uuid)'::regprocedure
      AND proowner='swiftpress_file_analysis_owner'::regrole
      AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[])
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc
    WHERE oid='public.release_colored_print_order(uuid,text,public.verification_method)'::regprocedure
      AND proowner='swiftpress_registered_order_owner'::regrole AND prosecdef)
    OR NOT pg_catalog.has_table_privilege('swiftpress_registered_order_owner','public.orders','SELECT')
    OR NOT pg_catalog.has_table_privilege('swiftpress_registered_order_owner','public.payments','SELECT')
    OR NOT pg_catalog.has_table_privilege('swiftpress_registered_order_owner','public.branches','SELECT')
    OR NOT pg_catalog.has_function_privilege('swiftpress_registered_order_owner','public.is_branch_admin_for(uuid)','EXECUTE')
  THEN RAISE EXCEPTION 'Unexpected Colored release dependency baseline'; END IF;

  -- No additional SELECT/ALL policy may silently enlarge the historical union.
  IF (SELECT array_agg(polname::text ORDER BY polname) FROM pg_catalog.pg_policy
    WHERE polrelid='public.order_submissions'::regclass AND polcmd IN ('r','*')
      AND polroles && ARRAY[0::oid,'swiftpress_file_analysis_owner'::regrole::oid])
    IS DISTINCT FROM ARRAY[
      'order_submissions_file_analysis_owner_select',
      'order_submissions_file_analysis_owner_select_colored_walkin_rel',
      'order_submissions_file_analysis_owner_select_walk_in']::text[]
  THEN RAISE EXCEPTION 'Unexpected analysis-owner submission SELECT policies'; END IF;

  FOR baseline IN SELECT * FROM (VALUES
    ('order_submissions_file_analysis_owner_select_colored_walkin_rel', 'public.order_submissions'::regclass, $expected$
  service_code = 'colored_print'
  AND order_type = 'walk_in'::public.order_type
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'converted'::public.submission_status
  AND configuration_locked_at IS NOT NULL$expected$),
    ('order_files_file_analysis_owner_select_colored_walkin_release', 'public.order_files'::regclass, $expected$
  storage_scope = 'walk_in_temporary'::public.storage_scope
  AND order_id IS NOT NULL
  AND deleted_at IS NULL
  AND validation_status = 'valid'::public.file_validation_status
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )$expected$),
    ('file_analyses_file_analysis_owner_select_colored_walkin_release', 'public.file_analyses'::regclass, $expected$
  service_code = 'colored_print'
  AND status = 'completed'::public.analysis_status
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
      AND file_record.order_id IS NOT NULL
      AND file_record.deleted_at IS NULL
      AND file_record.validation_status = 'valid'::public.file_validation_status
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'converted'::public.submission_status
      AND submission_record.configuration_locked_at IS NOT NULL
  )$expected$),
    ('order_files_file_analysis_owner_select_walk_in', 'public.order_files'::regclass, $expected$storage_scope='walk_in_temporary' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL)$expected$),
    ('order_submissions_file_analysis_owner_select', 'public.order_submissions'::regclass, $expected$order_type='registered'::public.order_type AND customer_id IS NOT NULL AND guest_session_id IS NULL$expected$),
    ('order_submissions_file_analysis_owner_select_walk_in', 'public.order_submissions'::regclass, $expected$order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL AND (expires_at>pg_catalog.clock_timestamp() OR (status='expired' AND service_code IN('bw_print','colored_print','book_binding')))$expected$)
  ) AS expected(name,relation,predicate)
  LOOP
    SELECT pg_catalog.pg_get_expr(p.polqual,p.polrelid) INTO actual
    FROM pg_catalog.pg_policy p JOIN pg_catalog.pg_class c ON c.oid=p.polrelid
    WHERE p.polname=baseline.name AND p.polrelid=baseline.relation
      AND p.polcmd='r' AND p.polpermissive
      AND p.polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid]
      AND p.polwithcheck IS NULL AND c.relrowsecurity;
    IF actual IS NULL THEN RAISE EXCEPTION 'Unexpected release policy metadata: %',baseline.name; END IF;
    -- Parse the immutable baseline on the same relation, without altering the
    -- existing policy. This duplicate predicate is never visible outside this
    -- transaction; no data query runs while it exists. Drift rolls back everything.
    EXECUTE pg_catalog.format(
      'CREATE POLICY colored_release_expected_baseline ON %s FOR SELECT TO swiftpress_file_analysis_owner USING (%s)',
      baseline.relation,baseline.predicate);
    IF actual IS DISTINCT FROM (SELECT pg_catalog.pg_get_expr(polqual,polrelid)
      FROM pg_catalog.pg_policy WHERE polname='colored_release_expected_baseline' AND polrelid=baseline.relation)
    THEN RAISE EXCEPTION 'Unexpected release policy predicate: %',baseline.name; END IF;
    EXECUTE pg_catalog.format('DROP POLICY colored_release_expected_baseline ON %s',baseline.relation);
  END LOOP;
END;
$guard$;

GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;

-- Only the submission policy supplies NULL order ID: lookup still requires the
-- exact submission/branch/Guest triple. File policies supply the exact linked ID.
-- No submission, file or analysis relation is read by this helper.
CREATE FUNCTION public.swiftpress_colored_walkin_release_analysis_eligible(
  p_submission_id uuid, p_branch_id uuid, p_guest_session_id uuid, p_order_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF p_submission_id IS NULL OR p_branch_id IS NULL OR p_guest_session_id IS NULL
    OR COALESCE(NULLIF(pg_catalog.current_setting('request.jwt.claims',true),''),'{}')::jsonb->>'role'
      IS DISTINCT FROM 'authenticated'
    OR NOT public.is_branch_admin_for(p_branch_id)
  THEN RETURN false; END IF;

  RETURN EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.submission_id=p_submission_id
      AND order_record.branch_id=p_branch_id
      AND order_record.guest_session_id=p_guest_session_id
      AND (p_order_id IS NULL OR order_record.id=p_order_id)
      AND order_record.customer_id IS NULL
      AND order_record.order_type='walk_in'::public.order_type
      AND order_record.service_code='colored_print'
      AND order_record.queue_lane='standard'::public.queue_lane
      AND order_record.status='ready_for_claiming'::public.order_status
      AND order_record.closed_at IS NULL
      AND EXISTS (SELECT 1 FROM public.branches AS branch_record
        WHERE branch_record.id=p_branch_id AND branch_record.is_active)
      AND public.swiftpress_order_financially_clear(order_record.id)
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)
  TO swiftpress_file_analysis_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

ALTER POLICY order_submissions_file_analysis_owner_select_colored_walkin_release
ON public.order_submissions
USING (
  service_code = 'colored_print'
  AND order_type = 'walk_in'::public.order_type
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND (status = 'converted'::public.submission_status
    OR (status = 'payment_pending'::public.submission_status
      AND public.swiftpress_colored_walkin_release_analysis_eligible(
        id, branch_id, guest_session_id, NULL::uuid)))
  AND configuration_locked_at IS NOT NULL
);

ALTER POLICY order_files_file_analysis_owner_select_colored_walkin_release
ON public.order_files
USING (
  storage_scope = 'walk_in_temporary'::public.storage_scope
  AND order_id IS NOT NULL
  AND deleted_at IS NULL
  AND validation_status = 'valid'::public.file_validation_status
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND (submission_record.status = 'converted'::public.submission_status
      OR (submission_record.status = 'payment_pending'::public.submission_status
        AND public.swiftpress_colored_walkin_release_analysis_eligible(
          submission_record.id, submission_record.branch_id,
          submission_record.guest_session_id, order_files.order_id)))
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

ALTER POLICY file_analyses_file_analysis_owner_select_colored_walkin_release
ON public.file_analyses
USING (
  service_code = 'colored_print'
  AND status = 'completed'::public.analysis_status
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND file_record.storage_scope = 'walk_in_temporary'::public.storage_scope
      AND file_record.order_id IS NOT NULL
      AND file_record.deleted_at IS NULL
      AND file_record.validation_status = 'valid'::public.file_validation_status
      AND submission_record.service_code = 'colored_print'
      AND submission_record.order_type = 'walk_in'::public.order_type
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND (submission_record.status = 'converted'::public.submission_status
      OR (submission_record.status = 'payment_pending'::public.submission_status
        AND public.swiftpress_colored_walkin_release_analysis_eligible(
          submission_record.id, submission_record.branch_id,
          submission_record.guest_session_id, file_record.order_id)))
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

-- Preserve precisely the old Guest submission union, independently of any
-- new submission visibility. Do not filter invalid/deleted pre-payment files:
-- their observation/cleanup was already authorized by the original policy.
ALTER POLICY order_files_file_analysis_owner_select_walk_in
ON public.order_files
USING (
  storage_scope='walk_in_temporary'::public.storage_scope
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS s
    WHERE s.id=order_files.submission_id
      AND s.order_type='walk_in'::public.order_type
      AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
      AND (
        s.expires_at>pg_catalog.clock_timestamp()
        OR (s.status='expired'::public.submission_status
          AND s.service_code IN ('bw_print','colored_print','book_binding'))
        OR (s.service_code='colored_print'
          AND s.status='converted'::public.submission_status
          AND s.configuration_locked_at IS NOT NULL)
      )
  )
);

DO $verify$
BEGIN
  IF (SELECT functions FROM colored_release_before) IS DISTINCT FROM (
    SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_catalog.pg_proc p
    WHERE p.pronamespace='public'::regnamespace
      AND p.oid<>'public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure)
    OR (SELECT memberships FROM colored_release_before) IS DISTINCT FROM (
      SELECT jsonb_agg(to_jsonb(m) ORDER BY m.roleid,m.member,m.grantor) FROM pg_catalog.pg_auth_members m)
    OR (SELECT schema_acl FROM colored_release_before) IS DISTINCT FROM (
      SELECT nspacl FROM pg_catalog.pg_namespace WHERE oid='public'::regnamespace)
    OR (SELECT relation_authority FROM colored_release_before) IS DISTINCT FROM (
      SELECT jsonb_agg(jsonb_build_array(c.oid,c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid)
      FROM pg_catalog.pg_class c WHERE c.relnamespace='public'::regnamespace)
    OR (SELECT other_policies FROM colored_release_before) IS DISTINCT FROM (
      SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_catalog.pg_policy p
      WHERE p.polname NOT IN ('order_submissions_file_analysis_owner_select_colored_walkin_rel','order_files_file_analysis_owner_select_colored_walkin_release','file_analyses_file_analysis_owner_select_colored_walkin_release','order_files_file_analysis_owner_select_walk_in'))
  THEN RAISE EXCEPTION 'Colored release migration changed protected baseline metadata'; END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_proc
    WHERE oid='public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure
      AND proowner='swiftpress_registered_order_owner'::regrole
      AND prosecdef AND provolatile='s' AND prorettype='boolean'::regtype
      AND proconfig=ARRAY['search_path=pg_catalog']::text[])
    OR EXISTS (SELECT 1 FROM pg_catalog.pg_proc p,
      LATERAL pg_catalog.aclexplode(COALESCE(p.proacl,pg_catalog.acldefault('f',p.proowner))) a
      WHERE p.oid='public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)'::regprocedure
        AND (a.grantee NOT IN ('swiftpress_registered_order_owner'::regrole::oid,
          'swiftpress_file_analysis_owner'::regrole::oid) OR a.is_grantable))
    OR NOT pg_catalog.has_function_privilege('swiftpress_file_analysis_owner',
      'public.swiftpress_colored_walkin_release_analysis_eligible(uuid,uuid,uuid,uuid)','EXECUTE')
    OR pg_catalog.has_any_column_privilege('swiftpress_file_analysis_owner','public.orders','SELECT')
    OR pg_catalog.has_any_column_privilege('swiftpress_file_analysis_owner','public.payments','SELECT')
  THEN RAISE EXCEPTION 'Unexpected Colored release helper security metadata'; END IF;
END;
$verify$;
COMMIT;
