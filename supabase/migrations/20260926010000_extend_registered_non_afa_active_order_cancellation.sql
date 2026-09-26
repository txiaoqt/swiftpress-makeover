BEGIN;

-- Photo Print and Tarpaulin Printing were added after the original active-order
-- cancellation lifecycle. Fail closed unless that lifecycle still has the
-- exact protected-function and policy ownership boundaries this compatibility
-- extension was approved against.
DO $migration_guard$
DECLARE
  v_request_oid oid := pg_catalog.to_regprocedure(
    'public.request_registered_customer_active_order_cancellation(uuid)'
  );
  v_finalizer_oid oid := pg_catalog.to_regprocedure(
    'public.finalize_registered_customer_active_order_cancellation(uuid)'
  );
  v_request_definition text;
  v_finalizer_definition text;
  v_policy_count bigint;
BEGIN
  IF v_request_oid IS NULL OR v_finalizer_oid IS NULL THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress active-order cancellation functions are unavailable';
  END IF;

  SELECT pg_catalog.pg_get_functiondef(v_request_oid)
  INTO v_request_definition;
  SELECT pg_catalog.pg_get_functiondef(v_finalizer_oid)
  INTO v_finalizer_definition;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = v_request_oid
      AND pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_registered_order_owner'
      AND function_record.prosecdef
      AND function_record.provolatile = 'v'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
  ) THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress customer cancellation function architecture changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    WHERE function_record.oid = v_finalizer_oid
      AND pg_catalog.pg_get_userbyid(function_record.proowner) =
        'swiftpress_file_analysis_owner'
      AND function_record.prosecdef
      AND function_record.provolatile = 'v'
      AND 'search_path=pg_catalog' = ANY(
        COALESCE(function_record.proconfig, ARRAY[]::text[])
      )
  ) THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress cancellation finalizer architecture changed';
  END IF;

  IF v_request_definition NOT LIKE
       '%service_code IN (''bw_print'', ''colored_print'', ''book_binding'')%'
     OR v_finalizer_definition NOT LIKE
       '%service_code IN (''bw_print'', ''colored_print'', ''book_binding'')%'
     OR v_request_definition LIKE '%photo_print%'
     OR v_request_definition LIKE '%tarpaulin_printing%'
     OR v_finalizer_definition LIKE '%photo_print%'
     OR v_finalizer_definition LIKE '%tarpaulin_printing%'
  THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress cancellation service eligibility changed unexpectedly';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_policy_count
  FROM pg_catalog.pg_policy AS policy_record
  JOIN pg_catalog.pg_class AS table_record
    ON table_record.oid = policy_record.polrelid
  JOIN pg_catalog.pg_namespace AS schema_record
    ON schema_record.oid = table_record.relnamespace
  WHERE schema_record.nspname = 'public'
    AND table_record.relname = 'order_submissions'
    AND policy_record.polname IN (
      'order_submissions_registered_order_owner_cancel_update',
      'order_submissions_registered_order_owner_canceled_lock',
      'order_submissions_file_analysis_owner_canceled_lock'
    );

  IF v_policy_count <> 3 THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress cancellation RLS architecture changed';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    JOIN pg_catalog.pg_class AS table_record
      ON table_record.oid = policy_record.polrelid
    JOIN pg_catalog.pg_namespace AS schema_record
      ON schema_record.oid = table_record.relnamespace
    WHERE schema_record.nspname = 'public'
      AND table_record.relname = 'order_submissions'
      AND policy_record.polname IN (
        'order_submissions_registered_order_owner_cancel_update',
        'order_submissions_registered_order_owner_canceled_lock',
        'order_submissions_file_analysis_owner_canceled_lock'
      )
      AND (
        pg_catalog.pg_get_expr(policy_record.polqual, policy_record.polrelid)
          LIKE '%photo_print%'
        OR pg_catalog.pg_get_expr(policy_record.polqual, policy_record.polrelid)
          LIKE '%tarpaulin_printing%'
        OR pg_catalog.pg_get_expr(policy_record.polwithcheck, policy_record.polrelid)
          LIKE '%photo_print%'
        OR pg_catalog.pg_get_expr(policy_record.polwithcheck, policy_record.polrelid)
          LIKE '%tarpaulin_printing%'
      )
  ) THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress cancellation RLS service eligibility changed unexpectedly';
  END IF;
END;
$migration_guard$;

ALTER POLICY order_submissions_registered_order_owner_cancel_update
ON public.order_submissions
USING (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

ALTER POLICY order_submissions_registered_order_owner_canceled_lock
ON public.order_submissions
USING (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

ALTER POLICY order_submissions_file_analysis_owner_canceled_lock
ON public.order_submissions
USING (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN (
    'bw_print',
    'colored_print',
    'book_binding',
    'photo_print',
    'tarpaulin_printing'
  )
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.request_registered_customer_active_order_cancellation(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_status public.submission_status;
  v_locked_at timestamptz;
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer'::public.user_role THEN
    RAISE EXCEPTION 'SwiftPress active-order cancellation requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress submission identifier must not be NULL' USING ERRCODE = '22004';
  END IF;

  SELECT status, configuration_locked_at
  INTO v_status, v_locked_at
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_customer_id
    AND order_type = 'registered'::public.order_type
    AND guest_session_id IS NULL
    AND service_code IN (
      'bw_print',
      'colored_print',
      'book_binding',
      'photo_print',
      'tarpaulin_printing'
    )
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress active order is unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF v_status = 'expired'::public.submission_status AND v_locked_at IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'already_canceled', 'submission_id', p_submission_id);
  END IF;
  IF v_status <> 'draft'::public.submission_status OR v_locked_at IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'protected', 'submission_id', p_submission_id);
  END IF;

  UPDATE public.order_submissions
  SET status = 'expired'::public.submission_status
  WHERE id = p_submission_id
    AND status = 'draft'::public.submission_status
    AND configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('status', 'protected', 'submission_id', p_submission_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object('status', 'accepted', 'submission_id', p_submission_id);
END;
$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.finalize_registered_customer_active_order_cancellation(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_objects jsonb;
BEGIN
  PERFORM 1 FROM public.order_submissions
  WHERE id = p_submission_id
    AND order_type = 'registered'::public.order_type
    AND guest_session_id IS NULL
    AND service_code IN (
      'bw_print',
      'colored_print',
      'book_binding',
      'photo_print',
      'tarpaulin_printing'
    )
    AND status = 'expired'::public.submission_status
    AND configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('cleanup_ready', false, 'objects', '[]'::jsonb);
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    WHERE file_record.submission_id = p_submission_id
      AND analysis_record.status = 'processing'::public.analysis_status
  ) THEN
    RETURN pg_catalog.jsonb_build_object('cleanup_ready', false, 'objects', '[]'::jsonb);
  END IF;

  SELECT COALESCE(pg_catalog.jsonb_agg(object_record), '[]'::jsonb)
  INTO v_objects
  FROM (
    SELECT original_bucket AS bucket, original_object_path AS path
    FROM public.order_files
    WHERE submission_id = p_submission_id AND original_bucket IS NOT NULL AND original_object_path IS NOT NULL
    UNION
    SELECT preview_bucket AS bucket, preview_object_path AS path
    FROM public.order_files
    WHERE submission_id = p_submission_id AND preview_bucket IS NOT NULL AND preview_object_path IS NOT NULL
  ) AS object_record;

  DELETE FROM public.file_page_analyses AS page_record
  USING public.file_analyses AS analysis_record, public.order_files AS file_record
  WHERE page_record.file_analysis_id = analysis_record.id
    AND file_record.id = analysis_record.file_id
    AND file_record.submission_id = p_submission_id;

  UPDATE public.file_analyses AS analysis_record
  SET status = 'failed'::public.analysis_status,
      total_pages = NULL,
      summary = '{}'::jsonb,
      error_code = 'canceled',
      error_message = 'Active order canceled by customer.',
      completed_at = COALESCE(analysis_record.completed_at, pg_catalog.clock_timestamp())
  FROM public.order_files AS file_record
  WHERE file_record.id = analysis_record.file_id
    AND file_record.submission_id = p_submission_id
    AND analysis_record.status <> 'processing'::public.analysis_status;

  UPDATE public.order_files
  SET deleted_at = COALESCE(deleted_at, pg_catalog.clock_timestamp()),
      deletion_reason = 'active_order_canceled',
      retention_delete_at = NULL
  WHERE submission_id = p_submission_id
    AND order_id IS NULL;

  RETURN pg_catalog.jsonb_build_object('cleanup_ready', true, 'objects', v_objects);
END;
$function$;

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

DO $migration_postcondition$
BEGIN
  IF pg_catalog.has_schema_privilege(
       'swiftpress_registered_order_owner', 'public', 'CREATE'
     )
     OR pg_catalog.has_schema_privilege(
       'swiftpress_file_analysis_owner', 'public', 'CREATE'
     )
     OR pg_catalog.pg_has_role(
       'postgres', 'swiftpress_registered_order_owner', 'SET'
     )
     OR pg_catalog.pg_has_role(
       'postgres', 'swiftpress_file_analysis_owner', 'SET'
     )
  THEN
    RAISE EXCEPTION USING
      ERRCODE = '55000',
      MESSAGE = 'SwiftPress cancellation migration authority was not revoked';
  END IF;
END;
$migration_postcondition$;

COMMIT;
