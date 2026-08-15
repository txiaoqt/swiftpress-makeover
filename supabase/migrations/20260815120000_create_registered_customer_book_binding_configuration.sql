BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected Registered-Customer Book Binding configuration.
--
-- A dedicated non-login owner keeps customer configuration
-- mutation authority structurally separate from the existing
-- protected branch and file-lifecycle function owner.
-- ============================================================

-- ------------------------------------------------------------
-- DEDICATED CONFIGURATION OWNER
-- ------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_customer_configuration_owner'
  ) THEN
    EXECUTE
      'CREATE ROLE swiftpress_customer_configuration_owner '
      'NOSUPERUSER NOCREATEDB NOCREATEROLE '
      'NOINHERIT NOLOGIN NOREPLICATION NOBYPASSRLS';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_customer_configuration_owner'
      AND (
        rolcanlogin
        OR rolinherit
        OR rolsuper
        OR rolcreatedb
        OR rolcreaterole
        OR rolreplication
        OR rolbypassrls
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_customer_configuration_owner exists with unsafe role attributes';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_customer_configuration_owner'::regrole
      OR membership_record.member =
        'swiftpress_customer_configuration_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_customer_configuration_owner exists with unsafe role membership';
  END IF;

  IF pg_catalog.has_schema_privilege(
    'swiftpress_customer_configuration_owner',
    'public',
    'CREATE'
  ) THEN
    RAISE EXCEPTION
      'swiftpress_customer_configuration_owner exists with unsafe public schema CREATE authority';
  END IF;
END;
$$;

COMMENT ON ROLE swiftpress_customer_configuration_owner IS
  'Dedicated non-login owner for protected Registered-Customer configuration read and mutation RPCs.';

-- ------------------------------------------------------------
-- MINIMIZED DEPENDENCIES
-- ------------------------------------------------------------

GRANT USAGE
ON SCHEMA public
TO swiftpress_customer_configuration_owner;

GRANT USAGE
ON TYPE
  public.user_role,
  public.order_type,
  public.submission_status,
  public.paper_size
TO swiftpress_customer_configuration_owner;

GRANT SELECT (
  id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  status,
  paper_size,
  quantity,
  book_title_line_count,
  book_name_count,
  branch_locked_at,
  configuration_locked_at
)
ON TABLE public.order_submissions
TO swiftpress_customer_configuration_owner;

GRANT UPDATE (
  paper_size,
  quantity,
  book_title_line_count,
  book_name_count
)
ON TABLE public.order_submissions
TO swiftpress_customer_configuration_owner;

-- ------------------------------------------------------------
-- DEDICATED ORDER_SUBMISSIONS RLS POLICIES
-- ------------------------------------------------------------

CREATE POLICY order_submissions_customer_configuration_owner_select
ON public.order_submissions
FOR SELECT
TO swiftpress_customer_configuration_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'::public.order_type
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
);

CREATE POLICY order_submissions_customer_configuration_owner_update
ON public.order_submissions
FOR UPDATE
TO swiftpress_customer_configuration_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'::public.order_type
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'::public.order_type
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
);

-- ------------------------------------------------------------
-- PROTECTED CONFIGURATION READ
-- ------------------------------------------------------------

CREATE FUNCTION public.get_registered_customer_book_binding_configuration(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_configuration jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'book_title_line_count', submission_record.book_title_line_count,
    'book_name_count', submission_record.book_name_count
  )
  INTO v_configuration
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF v_configuration IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  v_afa_results :=
    public.get_registered_customer_file_analysis_results(
      p_submission_id
    );

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (
       SELECT pg_catalog.count(*)
       FROM pg_catalog.jsonb_object_keys(v_afa_results)
     ) <> 3
     OR NOT (
       v_afa_results ? 'submission_id'
       AND v_afa_results ? 'service_code'
       AND v_afa_results ? 'files'
     )
     OR v_afa_results ->> 'submission_id' <>
       p_submission_id::text
     OR v_afa_results ->> 'service_code' <>
       'book_binding'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <>
       'array' THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding analysis results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(
      v_afa_results -> 'files'
    ) AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (
         SELECT pg_catalog.count(*)
         FROM pg_catalog.jsonb_object_keys(v_file_result)
       ) <> 5
       OR NOT (
         v_file_result ? 'file_id'
         AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name'
         AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis'
       )
       OR v_file_result ->> 'validation_status' <>
         'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <>
         'object' THEN
      RAISE EXCEPTION
        'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (
         SELECT pg_catalog.count(*)
         FROM pg_catalog.jsonb_object_keys(v_analysis_result)
       ) <> 3
       OR NOT (
         v_analysis_result ? 'status'
         AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages'
       )
       OR v_analysis_result ->> 'status' <>
         'completed'
       OR pg_catalog.jsonb_typeof(
         v_analysis_result -> 'total_pages'
       ) <> 'number'
       OR v_analysis_result ->> 'total_pages' !~
         '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(
         v_analysis_result -> 'pages'
       ) <> 'array'
       OR pg_catalog.jsonb_array_length(
         v_analysis_result -> 'pages'
       ) <> 0 THEN
      RAISE EXCEPTION
        'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_configuration;
END;
$function$;

COMMENT ON FUNCTION
  public.get_registered_customer_book_binding_configuration(uuid) IS
  'Returns only the persisted customer-safe Book Binding configuration after every active file has valid completed file-level analysis.';

-- ------------------------------------------------------------
-- PROTECTED CONFIGURATION MUTATION
-- ------------------------------------------------------------

CREATE FUNCTION public.set_registered_customer_book_binding_configuration(
  p_submission_id uuid,
  p_paper_size public.paper_size,
  p_quantity integer,
  p_book_title_line_count smallint,
  p_book_name_count smallint
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_locked_submission_id uuid;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
  v_configuration jsonb;
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_paper_size IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding paper size must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding quantity must be positive'
      USING ERRCODE = '22023';
  END IF;

  IF p_book_title_line_count IS NULL
     OR p_book_title_line_count < 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding title-line count must be zero or positive'
      USING ERRCODE = '22023';
  END IF;

  IF p_book_name_count IS NULL
     OR p_book_name_count < 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding name count must be zero or positive'
      USING ERRCODE = '22023';
  END IF;

  -- Serialize against the authoritative submission row before
  -- checking AFA readiness and applying the guarded mutation.
  SELECT submission_record.id
  INTO v_locked_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  v_afa_results :=
    public.get_registered_customer_file_analysis_results(
      p_submission_id
    );

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (
       SELECT pg_catalog.count(*)
       FROM pg_catalog.jsonb_object_keys(v_afa_results)
     ) <> 3
     OR NOT (
       v_afa_results ? 'submission_id'
       AND v_afa_results ? 'service_code'
       AND v_afa_results ? 'files'
     )
     OR v_afa_results ->> 'submission_id' <>
       p_submission_id::text
     OR v_afa_results ->> 'service_code' <>
       'book_binding'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <>
       'array' THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding analysis results are inconsistent'
      USING ERRCODE = '55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(
      v_afa_results -> 'files'
    ) AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (
         SELECT pg_catalog.count(*)
         FROM pg_catalog.jsonb_object_keys(v_file_result)
       ) <> 5
       OR NOT (
         v_file_result ? 'file_id'
         AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name'
         AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis'
       )
       OR v_file_result ->> 'validation_status' <>
         'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <>
         'object' THEN
      RAISE EXCEPTION
        'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (
         SELECT pg_catalog.count(*)
         FROM pg_catalog.jsonb_object_keys(v_analysis_result)
       ) <> 3
       OR NOT (
         v_analysis_result ? 'status'
         AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages'
       )
       OR v_analysis_result ->> 'status' <>
         'completed'
       OR pg_catalog.jsonb_typeof(
         v_analysis_result -> 'total_pages'
       ) <> 'number'
       OR v_analysis_result ->> 'total_pages' !~
         '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(
         v_analysis_result -> 'pages'
       ) <> 'array'
       OR pg_catalog.jsonb_array_length(
         v_analysis_result -> 'pages'
       ) <> 0 THEN
      RAISE EXCEPTION
        'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.order_submissions AS submission_record
  SET
    paper_size = p_paper_size,
    quantity = p_quantity,
    book_title_line_count = p_book_title_line_count,
    book_name_count = p_book_name_count
  WHERE submission_record.id = v_locked_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  RETURNING pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'book_title_line_count', submission_record.book_title_line_count,
    'book_name_count', submission_record.book_name_count
  )
  INTO v_configuration;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Book Binding configuration changed concurrently and is unavailable'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_configuration;
END;
$function$;

COMMENT ON FUNCTION
  public.set_registered_customer_book_binding_configuration(
    uuid,
    public.paper_size,
    integer,
    smallint,
    smallint
  ) IS
  'Serializes and persists only the four approved Book Binding customer selections after every active file has valid completed analysis.';

-- ------------------------------------------------------------
-- EXECUTION AND OWNERSHIP BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION
  public.get_registered_customer_book_binding_configuration(uuid)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION
  public.set_registered_customer_book_binding_configuration(
    uuid,
    public.paper_size,
    integer,
    smallint,
    smallint
  )
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.get_registered_customer_book_binding_configuration(uuid)
TO authenticated;

GRANT EXECUTE
ON FUNCTION
  public.set_registered_customer_book_binding_configuration(
    uuid,
    public.paper_size,
    integer,
    smallint,
    smallint
  )
TO authenticated;

-- PostgreSQL requires temporary CREATE and SET membership for
-- ownership transfer. Both are revoked before this transaction
-- commits.
GRANT CREATE
ON SCHEMA public
TO swiftpress_customer_configuration_owner;

GRANT swiftpress_customer_configuration_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.get_registered_customer_book_binding_configuration(uuid)
OWNER TO swiftpress_customer_configuration_owner;

ALTER FUNCTION
  public.set_registered_customer_book_binding_configuration(
    uuid,
    public.paper_size,
    integer,
    smallint,
    smallint
  )
OWNER TO swiftpress_customer_configuration_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_customer_configuration_owner;

REVOKE swiftpress_customer_configuration_owner
FROM postgres;

-- Grant the dedicated owner only the protected read dependencies it
-- needs, after ownership-transfer membership cleanup so the grants
-- remain present in the committed catalog.
GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

GRANT EXECUTE
ON FUNCTION public.current_profile_id()
TO swiftpress_customer_configuration_owner;

GRANT EXECUTE
ON FUNCTION public.current_user_role()
TO swiftpress_customer_configuration_owner;

GRANT EXECUTE
ON FUNCTION public.get_registered_customer_file_analysis_results(uuid)
TO swiftpress_customer_configuration_owner;

RESET ROLE;

REVOKE swiftpress_function_owner
FROM postgres;

DO $$
BEGIN
  IF pg_catalog.has_schema_privilege(
    'swiftpress_customer_configuration_owner',
    'public',
    'CREATE'
  ) THEN
    RAISE EXCEPTION
      'swiftpress_customer_configuration_owner retains unsafe public schema CREATE authority';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_customer_configuration_owner'::regrole
      OR membership_record.member =
        'swiftpress_customer_configuration_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_customer_configuration_owner retains unsafe role membership';
  END IF;

END;
$$;

COMMIT;
