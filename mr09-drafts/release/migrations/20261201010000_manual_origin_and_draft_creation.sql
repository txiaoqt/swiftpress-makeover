-- MR-09 ISOLATED DATABASE DRAFT — NOT AN AUTO-DISCOVERED MIGRATION.
--
-- Do not apply this file or assign a migration version until Architecture has
-- reconciled the CP-03A, MR-08, CP-02, Dev 2 and applied-history contracts.
-- It is additive against the canonical MR-09 starting SHA only. It does not
-- implement uploads, file validation/analysis, quote locking, payments,
-- queue admission, release, reporting, realtime, or cleanup.
--
-- Intended predecessor objects:
--   public.order_submissions_ownership_check
--   public.orders_ownership_check
--   public.current_profile_id(), public.current_user_role(),
--   public.current_branch_id(), public.is_branch_admin_for(uuid),
--   public.swiftpress_branch_is_open(uuid,timestamptz),
--   swiftpress_registered_order_owner
--
-- Constrained text and columns preserve existing Registered and Guest semantics.
-- Historical rows receive customer_initiated defaults; no staff attribution
-- is inferred. Final owner/RLS/grant review and replay tests are mandatory.

BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

CREATE TEMP TABLE mr09_manual_owner_memberships_before ON COMMIT DROP AS
  SELECT roleid, member, grantor, admin_option, inherit_option, set_option
  FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr09_manual_public_acl_before ON COMMIT DROP AS
  SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname = 'public';
CREATE TEMP TABLE mr09_manual_relation_state_before ON COMMIT DROP AS
  SELECT oid, relowner, relacl, relrowsecurity, relforcerowsecurity
  FROM pg_catalog.pg_class
  WHERE oid IN ('public.order_submissions'::regclass, 'public.orders'::regclass);
CREATE TEMP TABLE mr09_manual_column_acl_before ON COMMIT DROP AS
  SELECT a.attrelid, a.attnum, acl.grantor, acl.grantee, acl.privilege_type, acl.is_grantable
  FROM pg_catalog.pg_attribute a
  CROSS JOIN LATERAL pg_catalog.aclexplode(a.attacl) acl
  WHERE a.attrelid IN ('public.order_submissions'::regclass, 'public.orders'::regclass)
    AND a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL;
CREATE TEMP TABLE mr09_manual_policies_before ON COMMIT DROP AS
  SELECT pg_catalog.to_jsonb(p) AS policy
  FROM pg_catalog.pg_policy p
  WHERE p.polrelid IN ('public.order_submissions'::regclass, 'public.orders'::regclass);

DO $preflight$
BEGIN
  IF current_user <> 'postgres'
     OR pg_catalog.to_regclass('public.order_submissions') IS NULL
     OR pg_catalog.to_regclass('public.orders') IS NULL
     OR pg_catalog.to_regprocedure('public.current_profile_id()') IS NULL
     OR pg_catalog.to_regprocedure('public.current_user_role()') IS NULL
     OR pg_catalog.to_regprocedure('public.current_branch_id()') IS NULL
     OR pg_catalog.to_regprocedure('public.is_branch_admin_for(uuid)') IS NULL
     OR pg_catalog.to_regprocedure('public.swiftpress_branch_is_open(uuid,timestamp with time zone)') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_registered_order_owner'
       AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolcreatedb
       AND NOT rolcreaterole AND NOT rolreplication AND NOT rolbypassrls)
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_constraint
       WHERE conrelid = 'public.order_submissions'::regclass
         AND conname = 'order_submissions_ownership_check')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_constraint
       WHERE conrelid = 'public.orders'::regclass AND conname = 'orders_ownership_check')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_attribute
       WHERE attrelid = 'public.order_submissions'::regclass
         AND attname = 'branch_locked_at' AND NOT attisdropped)
     OR EXISTS (SELECT 1 FROM pg_catalog.pg_attribute
       WHERE attrelid IN ('public.order_submissions'::regclass, 'public.orders'::regclass)
         AND attname IN ('origin', 'initiating_branch_admin_id', 'creation_request_id') AND NOT attisdropped)
  THEN
    RAISE EXCEPTION 'MR-09 ownership draft predecessor/security contract mismatch'
      USING ERRCODE = '55000';
  END IF;
END;
$preflight$;

ALTER TABLE public.order_submissions
  ADD COLUMN origin text NOT NULL DEFAULT 'customer_initiated',
  ADD COLUMN initiating_branch_admin_id uuid,
  ADD COLUMN creation_request_id uuid,
  ADD CONSTRAINT order_submissions_origin_allowed_check
    CHECK (origin IN ('customer_initiated', 'staff_initiated')),
  ADD CONSTRAINT order_submissions_manual_creator_fkey
    FOREIGN KEY (initiating_branch_admin_id) REFERENCES public.profiles(id) ON DELETE RESTRICT;

ALTER TABLE public.order_submissions DROP CONSTRAINT order_submissions_ownership_check;
ALTER TABLE public.order_submissions ADD CONSTRAINT order_submissions_ownership_check CHECK (
  (order_type = 'registered'::public.order_type
    AND customer_id IS NOT NULL AND guest_session_id IS NULL
    AND origin = 'customer_initiated'
    AND initiating_branch_admin_id IS NULL AND creation_request_id IS NULL)
  OR
  (order_type = 'walk_in'::public.order_type AND customer_id IS NULL AND (
    (guest_session_id IS NOT NULL
      AND origin = 'customer_initiated'
      AND initiating_branch_admin_id IS NULL AND creation_request_id IS NULL)
    OR
    (guest_session_id IS NULL
      AND origin = 'staff_initiated'
      AND initiating_branch_admin_id IS NOT NULL AND creation_request_id IS NOT NULL
      AND service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print'))
  ))
);

CREATE UNIQUE INDEX order_submissions_manual_creation_request_uidx
  ON public.order_submissions (branch_id, creation_request_id)
  WHERE origin = 'staff_initiated';

ALTER TABLE public.orders
  ADD COLUMN origin text NOT NULL DEFAULT 'customer_initiated',
  ADD COLUMN initiating_branch_admin_id uuid,
  ADD CONSTRAINT orders_origin_allowed_check
    CHECK (origin IN ('customer_initiated', 'staff_initiated')),
  ADD CONSTRAINT orders_manual_creator_fkey
    FOREIGN KEY (initiating_branch_admin_id) REFERENCES public.profiles(id) ON DELETE RESTRICT;

ALTER TABLE public.orders DROP CONSTRAINT orders_ownership_check;
ALTER TABLE public.orders ADD CONSTRAINT orders_ownership_check CHECK (
  (order_type = 'registered'::public.order_type
    AND customer_id IS NOT NULL AND guest_session_id IS NULL
    AND origin = 'customer_initiated'
    AND initiating_branch_admin_id IS NULL)
  OR
  (order_type = 'walk_in'::public.order_type AND customer_id IS NULL AND (
    (guest_session_id IS NOT NULL
      AND origin = 'customer_initiated'
      AND initiating_branch_admin_id IS NULL)
    OR
    (guest_session_id IS NULL
      AND origin = 'staff_initiated'
      AND initiating_branch_admin_id IS NOT NULL
      AND service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print'))
  ))
);

CREATE FUNCTION public.swiftpress_mr09_guard_submission_identity()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.origin = 'staff_initiated' THEN
      RAISE EXCEPTION 'Manual submission history is permanent' USING ERRCODE = '55000';
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    -- New attribution evidence is immutable for every ownership form. In
    -- particular a customer/Guest row cannot be promoted into Manual origin.
    IF ROW(NEW.origin, NEW.initiating_branch_admin_id, NEW.creation_request_id)
       IS DISTINCT FROM
       ROW(OLD.origin, OLD.initiating_branch_admin_id, OLD.creation_request_id) THEN
      RAISE EXCEPTION 'Submission origin and initiating-staff evidence are immutable'
        USING ERRCODE = 'PT409';
    END IF;
    -- Preserve canonical Registered/Guest mutations (including pre-upload
    -- Registered branch reassignment). Their existing RLS/locked-quote guards
    -- retain authority. Additional identity/branch restrictions are Manual-only.
    IF OLD.origin = 'staff_initiated'
       AND ROW(NEW.branch_id, NEW.customer_id, NEW.guest_session_id,
               NEW.service_code, NEW.order_type, NEW.branch_locked_at)
         IS DISTINCT FROM
           ROW(OLD.branch_id, OLD.customer_id, OLD.guest_session_id,
               OLD.service_code, OLD.order_type, OLD.branch_locked_at) THEN
      RAISE EXCEPTION 'Manual submission identity and branch lock are immutable'
        USING ERRCODE = 'PT409';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.origin = 'staff_initiated'
     AND (CURRENT_USER <> 'swiftpress_registered_order_owner'
       OR NEW.order_type <> 'walk_in'::public.order_type OR NEW.customer_id IS NOT NULL
       OR NEW.guest_session_id IS NOT NULL
       OR NEW.initiating_branch_admin_id IS DISTINCT FROM public.current_profile_id()
       OR NEW.branch_locked_at IS NULL
       OR public.is_branch_admin_for(NEW.branch_id) IS NOT TRUE
       OR NOT EXISTS (SELECT 1 FROM public.branches b WHERE b.id = NEW.branch_id AND b.is_active IS TRUE)
       OR public.swiftpress_branch_is_open(NEW.branch_id, pg_catalog.clock_timestamp()) IS NOT TRUE
       OR NEW.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')) THEN
    RAISE EXCEPTION 'Manual submission requires the active assigned Branch Admin and an eligible open branch'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.swiftpress_mr09_sync_order_origin()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  s_branch_id uuid;
  s_customer_id uuid;
  s_guest_session_id uuid;
  s_service_code text;
  s_order_type public.order_type;
  s_origin text;
  s_creator_id uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT branch_id, customer_id, guest_session_id, service_code, order_type,
           origin, initiating_branch_admin_id
      INTO s_branch_id, s_customer_id, s_guest_session_id, s_service_code,
           s_order_type, s_origin, s_creator_id
      FROM public.order_submissions WHERE id = NEW.submission_id;
    IF NOT FOUND OR ROW(NEW.branch_id, NEW.customer_id, NEW.guest_session_id, NEW.service_code, NEW.order_type)
       IS DISTINCT FROM ROW(s_branch_id, s_customer_id, s_guest_session_id, s_service_code, s_order_type) THEN
      RAISE EXCEPTION 'Order does not match canonical submission ownership'
        USING ERRCODE = '55000';
    END IF;
    NEW.origin := s_origin;
    NEW.initiating_branch_admin_id := s_creator_id;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF ROW(NEW.submission_id, NEW.branch_id, NEW.customer_id, NEW.guest_session_id,
           NEW.service_code, NEW.order_type, NEW.origin, NEW.initiating_branch_admin_id)
       IS DISTINCT FROM
       ROW(OLD.submission_id, OLD.branch_id, OLD.customer_id, OLD.guest_session_id,
           OLD.service_code, OLD.order_type, OLD.origin, OLD.initiating_branch_admin_id) THEN
      RAISE EXCEPTION 'Canonical order ownership and origin evidence are immutable'
        USING ERRCODE = 'PT409';
    END IF;
    RETURN NEW;
  END IF;

  IF OLD.origin = 'staff_initiated' THEN
    RAISE EXCEPTION 'Manual order history is permanent' USING ERRCODE = '55000';
  END IF;
  RETURN OLD;
END;
$function$;

GRANT INSERT (id, branch_id, service_code, order_type, origin, branch_locked_at,
              initiating_branch_admin_id, creation_request_id)
  ON public.order_submissions TO swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_branch_is_open(uuid, timestamptz)
  TO swiftpress_registered_order_owner;

ALTER TABLE public.order_submissions ENABLE ROW LEVEL SECURITY;
CREATE POLICY order_submissions_manual_branch_admin_insert
  ON public.order_submissions FOR INSERT TO swiftpress_registered_order_owner
  WITH CHECK (
    origin = 'staff_initiated'
    AND order_type = 'walk_in'::public.order_type
    AND customer_id IS NULL AND guest_session_id IS NULL
    AND initiating_branch_admin_id = public.current_profile_id()
    AND creation_request_id IS NOT NULL
    AND branch_locked_at IS NOT NULL
    AND public.is_branch_admin_for(branch_id) IS TRUE
    AND EXISTS (SELECT 1 FROM public.branches b WHERE b.id = branch_id AND b.is_active IS TRUE)
  );
CREATE POLICY order_submissions_manual_branch_admin_select
  ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
  USING (
    origin = 'staff_initiated'
    AND public.is_branch_admin_for(branch_id) IS TRUE
    AND EXISTS (SELECT 1 FROM public.branches b WHERE b.id = branch_id AND b.is_active IS TRUE)
  );

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
-- Transfer the helpers while postgres still owns them, before changing roles.
ALTER FUNCTION public.swiftpress_mr09_guard_submission_identity()
  OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_mr09_sync_order_origin()
  OWNER TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.create_manual_order_submission(p_service_code text, p_creation_request_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor uuid;
  v_branch uuid;
  v_existing_id uuid;
  v_existing_service_code text;
  v_submission_id uuid;
  v_created_at timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_actor := public.current_profile_id();
  v_branch := public.current_branch_id();
  IF v_actor IS NULL OR v_branch IS NULL OR public.is_branch_admin_for(v_branch) IS NOT TRUE
     OR NOT EXISTS (SELECT 1 FROM public.branches b WHERE b.id = v_branch AND b.is_active IS TRUE) THEN
    RAISE EXCEPTION 'Active assigned Branch Admin authority is required' USING ERRCODE = '42501';
  END IF;
  IF p_creation_request_id IS NULL OR p_service_code IS NULL
     OR p_service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print') THEN
    RAISE EXCEPTION 'Manual creation request or service is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT s.id, s.service_code INTO v_existing_id, v_existing_service_code
  FROM public.order_submissions s
  WHERE s.branch_id = v_branch AND s.creation_request_id = p_creation_request_id
    AND s.origin = 'staff_initiated';
  IF FOUND THEN
    IF v_existing_service_code IS DISTINCT FROM p_service_code THEN
      RAISE EXCEPTION 'Creation request identity was reused with different meaning' USING ERRCODE = 'PT409';
    END IF;
    RETURN v_existing_id;
  END IF;

  IF public.swiftpress_branch_is_open(v_branch, pg_catalog.clock_timestamp()) IS NOT TRUE THEN
    RAISE EXCEPTION 'Manual ordering is unavailable outside branch operating hours' USING ERRCODE = 'PT409';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.services s
    WHERE s.code = p_service_code AND s.is_active IS TRUE AND s.allows_walk_in_orders IS TRUE) THEN
    RAISE EXCEPTION 'Manual service is unavailable' USING ERRCODE = 'PT409';
  END IF;

  INSERT INTO public.order_submissions (
    id, branch_id, service_code, order_type, origin, branch_locked_at,
    initiating_branch_admin_id, creation_request_id
  ) VALUES (
    pg_catalog.gen_random_uuid(), v_branch, p_service_code, 'walk_in'::public.order_type,
    'staff_initiated', v_created_at, v_actor, p_creation_request_id
  ) ON CONFLICT (branch_id, creation_request_id)
      WHERE origin = 'staff_initiated' DO NOTHING
  RETURNING id INTO v_submission_id;
  IF FOUND THEN RETURN v_submission_id; END IF;

  SELECT s.id, s.service_code INTO v_existing_id, v_existing_service_code
  FROM public.order_submissions s
  WHERE s.branch_id = v_branch AND s.creation_request_id = p_creation_request_id
    AND s.origin = 'staff_initiated';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Manual creation result is unavailable; reconcile the same request identity'
      USING ERRCODE = 'PT409';
  END IF;
  IF v_existing_service_code IS DISTINCT FROM p_service_code THEN
    RAISE EXCEPTION 'Creation request identity was reused with different meaning' USING ERRCODE = 'PT409';
  END IF;
  RETURN v_existing_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_manual_order_submission(text, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_manual_order_submission(text, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.swiftpress_mr09_guard_submission_identity(),
  public.swiftpress_mr09_sync_order_origin() FROM PUBLIC, anon, authenticated, service_role;
-- The migration role needs helper EXECUTE only while attaching the triggers.
GRANT EXECUTE ON FUNCTION public.swiftpress_mr09_guard_submission_identity(),
  public.swiftpress_mr09_sync_order_origin() TO postgres;
ALTER FUNCTION public.create_manual_order_submission(text, uuid)
  OWNER TO swiftpress_registered_order_owner;
RESET ROLE;

CREATE TRIGGER mr09_submission_identity_guard
  BEFORE INSERT OR UPDATE OR DELETE ON public.order_submissions
  FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr09_guard_submission_identity();
CREATE TRIGGER mr09_order_origin_guard
  BEFORE INSERT OR UPDATE OR DELETE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr09_sync_order_origin();
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr09_guard_submission_identity(),
  public.swiftpress_mr09_sync_order_origin() FROM postgres;
RESET ROLE;
DO $restore_authority$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM mr09_manual_public_acl_before saved
      CROSS JOIN LATERAL pg_catalog.aclexplode(saved.nspacl) acl
      WHERE acl.grantee = 'swiftpress_registered_order_owner'::regrole
        AND acl.grantor = 'postgres'::regrole AND acl.privilege_type = 'CREATE') THEN
    REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner GRANTED BY postgres;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM mr09_manual_owner_memberships_before
      WHERE roleid = 'swiftpress_registered_order_owner'::regrole
        AND member = 'postgres'::regrole AND grantor = 'postgres'::regrole) THEN
    REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
  END IF;
END;
$restore_authority$;

DO $verify$
BEGIN
  IF EXISTS (
    (SELECT roleid, member, grantor, admin_option, inherit_option, set_option
       FROM mr09_manual_owner_memberships_before
     EXCEPT
     SELECT roleid, member, grantor, admin_option, inherit_option, set_option
       FROM pg_catalog.pg_auth_members)
    UNION ALL
    (SELECT roleid, member, grantor, admin_option, inherit_option, set_option
       FROM pg_catalog.pg_auth_members
     EXCEPT
     SELECT roleid, member, grantor, admin_option, inherit_option, set_option
       FROM mr09_manual_owner_memberships_before)
  ) THEN
    RAISE EXCEPTION 'MR-09 temporary owner authority leaked' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT nspacl FROM mr09_manual_public_acl_before
      EXCEPT SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname = 'public')
     OR EXISTS (SELECT oid, relowner, relacl, relrowsecurity, relforcerowsecurity
        FROM mr09_manual_relation_state_before
      EXCEPT SELECT oid, relowner, relacl, relrowsecurity, relforcerowsecurity
        FROM pg_catalog.pg_class
        WHERE oid IN ('public.order_submissions'::regclass, 'public.orders'::regclass))
     OR EXISTS (SELECT attrelid, attnum, grantor, grantee, privilege_type, is_grantable
        FROM mr09_manual_column_acl_before
      EXCEPT SELECT a.attrelid, a.attnum, acl.grantor, acl.grantee, acl.privilege_type, acl.is_grantable
        FROM pg_catalog.pg_attribute a
        CROSS JOIN LATERAL pg_catalog.aclexplode(a.attacl) acl
        WHERE a.attrelid IN ('public.order_submissions'::regclass, 'public.orders'::regclass)
          AND a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL)
     OR EXISTS (SELECT 1 FROM mr09_manual_policies_before old_policy
      WHERE NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
        WHERE pg_catalog.to_jsonb(p) = old_policy.policy)) THEN
    RAISE EXCEPTION 'MR-09 changed pre-existing owner, ACL, RLS or policy state'
      USING ERRCODE = '55000';
  END IF;
END;
$verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
