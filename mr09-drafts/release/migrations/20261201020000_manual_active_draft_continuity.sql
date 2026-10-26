-- MR-09 isolated successor draft. Requires the independently verified Manual
-- ownership/creation foundation. Not an active migration; no version assigned.
-- This provides bounded active-draft listing and exact same-branch historical
-- identity lookup. File intake, terminal transitions, quotation and payment
-- are separate protected contracts.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

CREATE TEMP TABLE mr09_continuity_members_before ON COMMIT DROP AS
  SELECT roleid, member, grantor, admin_option, inherit_option, set_option
  FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr09_continuity_schema_acl_before ON COMMIT DROP AS
  SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname = 'public';
CREATE TEMP TABLE mr09_continuity_policy_before ON COMMIT DROP AS
  SELECT pg_catalog.to_jsonb(p) AS policy FROM pg_catalog.pg_policy p
  WHERE p.polrelid = 'public.order_submissions'::regclass;

DO $preflight$
BEGIN
  IF current_user <> 'postgres'
    OR pg_catalog.to_regprocedure('public.create_manual_order_submission(text,uuid)') IS NULL
    OR pg_catalog.to_regprocedure('public.list_active_manual_order_submissions(timestamp with time zone,uuid)') IS NOT NULL
    OR pg_catalog.to_regprocedure('public.get_manual_order_submission(uuid)') IS NOT NULL
    OR pg_catalog.has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
    OR EXISTS(SELECT 1 FROM mr09_continuity_members_before
      WHERE roleid='swiftpress_registered_order_owner'::regrole
        AND member='postgres'::regrole AND grantor='postgres'::regrole)
    OR (SELECT p.proowner FROM pg_catalog.pg_proc p
        WHERE p.oid='public.create_manual_order_submission(text,uuid)'::regprocedure)
       IS DISTINCT FROM 'swiftpress_registered_order_owner'::regrole
    OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
      WHERE p.polrelid='public.order_submissions'::regclass
        AND p.polname='order_submissions_manual_branch_admin_select')
  THEN
    RAISE EXCEPTION 'MR-09 continuity predecessor is unavailable' USING ERRCODE='55000';
  END IF;
END;
$preflight$;

-- Existing protected owner receives only the columns this read needs.
GRANT SELECT (id, branch_id, service_code, status, origin, created_at,
              initiating_branch_admin_id, configuration_locked_at)
  ON public.order_submissions TO swiftpress_registered_order_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;

CREATE FUNCTION public.list_active_manual_order_submissions(
  p_before_created_at timestamptz DEFAULT NULL, p_before_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch uuid;
  v_items jsonb;
  v_last_created_at timestamptz;
  v_last_id uuid;
  v_has_more boolean;
BEGIN
  v_branch := public.current_branch_id();
  IF public.current_profile_id() IS NULL OR v_branch IS NULL
     OR public.is_branch_admin_for(v_branch) IS NOT TRUE
     OR NOT EXISTS (SELECT 1 FROM public.branches b
       WHERE b.id=v_branch AND b.is_active IS TRUE) THEN
    RAISE EXCEPTION 'Active assigned Branch Admin authority is required'
      USING ERRCODE='42501';
  END IF;
  IF (p_before_created_at IS NULL) IS DISTINCT FROM (p_before_id IS NULL) THEN
    RAISE EXCEPTION 'Invalid Manual draft cursor' USING ERRCODE='22023';
  END IF;

  WITH bounded AS (
    SELECT id, service_code, status, created_at, initiating_branch_admin_id,
           configuration_locked_at
    FROM public.order_submissions
    WHERE branch_id=v_branch AND origin='staff_initiated'
      AND status IN ('draft'::public.submission_status,
                     'processing'::public.submission_status,
                     'ready_for_review'::public.submission_status,
                     'payment_pending'::public.submission_status)
      AND (p_before_created_at IS NULL OR
           (created_at,id) < (p_before_created_at,p_before_id))
    ORDER BY created_at DESC, id DESC LIMIT 51
  ), numbered AS (
    SELECT *, pg_catalog.row_number() OVER (ORDER BY created_at DESC,id DESC) AS rn
    FROM bounded
  )
  SELECT coalesce(pg_catalog.jsonb_agg(
           pg_catalog.jsonb_build_object(
             'id', id, 'service_code', service_code, 'status', status,
             'created_at', created_at,
             'initiating_branch_admin_id', initiating_branch_admin_id,
             'configuration_locked_at', configuration_locked_at)
           ORDER BY rn) FILTER (WHERE rn<=50), '[]'::jsonb),
         coalesce(pg_catalog.bool_or(rn=51),false),
         pg_catalog.max(created_at) FILTER (WHERE rn=50),
         (pg_catalog.array_agg(id ORDER BY rn) FILTER (WHERE rn=50))[1]
    INTO v_items,v_has_more,v_last_created_at,v_last_id FROM numbered;
  RETURN pg_catalog.jsonb_build_object(
    'items',v_items,'next_cursor',CASE WHEN v_has_more THEN
      pg_catalog.jsonb_build_object('created_at',v_last_created_at,'id',v_last_id)
      ELSE NULL END);
END;
$function$;

CREATE FUNCTION public.get_manual_order_submission(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch uuid;
  v_result jsonb;
BEGIN
  v_branch:=public.current_branch_id();
  IF public.current_profile_id() IS NULL OR v_branch IS NULL OR p_submission_id IS NULL
     OR public.is_branch_admin_for(v_branch) IS NOT TRUE
     OR NOT EXISTS(SELECT 1 FROM public.branches b WHERE b.id=v_branch AND b.is_active IS TRUE) THEN
    RAISE EXCEPTION 'Active assigned Branch Admin authority is required' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'id',s.id,'service_code',s.service_code,'status',s.status,
    'created_at',s.created_at,'initiating_branch_admin_id',s.initiating_branch_admin_id,
    'configuration_locked_at',s.configuration_locked_at)
    INTO v_result
    FROM public.order_submissions s
    WHERE s.id=p_submission_id AND s.branch_id=v_branch AND s.origin='staff_initiated';
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.list_active_manual_order_submissions(timestamptz,uuid),
  public.get_manual_order_submission(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
ALTER FUNCTION public.list_active_manual_order_submissions(timestamptz,uuid)
  OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_manual_order_submission(uuid)
  OWNER TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.list_active_manual_order_submissions(timestamptz,uuid),
  public.get_manual_order_submission(uuid)
  TO authenticated;
RESET ROLE;

DO $restore$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM mr09_continuity_schema_acl_before saved
    CROSS JOIN LATERAL pg_catalog.aclexplode(saved.nspacl) acl
    WHERE acl.grantee='swiftpress_registered_order_owner'::regrole
      AND acl.grantor='postgres'::regrole AND acl.privilege_type='CREATE') THEN
    REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner GRANTED BY postgres;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM mr09_continuity_members_before
    WHERE roleid='swiftpress_registered_order_owner'::regrole
      AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
    REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
  END IF;
END;
$restore$;

DO $verify$
BEGIN
  IF EXISTS (
    (SELECT roleid,member,grantor,admin_option,inherit_option,set_option
     FROM mr09_continuity_members_before
     EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
     FROM pg_catalog.pg_auth_members)
    UNION ALL
    (SELECT roleid,member,grantor,admin_option,inherit_option,set_option
     FROM pg_catalog.pg_auth_members
     EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
     FROM mr09_continuity_members_before)
  ) OR EXISTS (SELECT nspacl FROM mr09_continuity_schema_acl_before
    EXCEPT SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public')
    OR EXISTS (SELECT 1 FROM mr09_continuity_policy_before old_policy
      WHERE NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
        WHERE pg_catalog.to_jsonb(p)=old_policy.policy)) THEN
    RAISE EXCEPTION 'MR-09 continuity changed protected authority'
      USING ERRCODE='55000';
  END IF;
END;
$verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
