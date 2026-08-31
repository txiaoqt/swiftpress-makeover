BEGIN;

-- Package 2 reuses the existing expired submission state as the durable,
-- pre-Proceed cancellation authority. No application table or enum is added.

GRANT UPDATE (deleted_at, deletion_reason, retention_delete_at)
ON public.order_files TO swiftpress_file_analysis_owner;
GRANT DELETE ON public.file_page_analyses TO swiftpress_file_analysis_owner;
GRANT UPDATE (id) ON public.order_submissions TO swiftpress_file_analysis_owner;
GRANT TRIGGER ON public.file_analyses TO swiftpress_file_analysis_owner;

CREATE POLICY order_submissions_registered_order_owner_cancel_update
ON public.order_submissions
FOR UPDATE TO swiftpress_registered_order_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

CREATE POLICY order_submissions_registered_order_owner_canceled_lock
ON public.order_submissions
FOR UPDATE TO swiftpress_registered_order_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id = public.current_profile_id()
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

CREATE POLICY order_files_file_analysis_owner_cancel_update
ON public.order_files
FOR UPDATE TO swiftpress_file_analysis_owner
USING (
  storage_scope = 'registered'::public.storage_scope
  AND order_id IS NULL
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type = 'registered'::public.order_type
      AND submission_record.status = 'expired'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
  )
)
WITH CHECK (
  storage_scope = 'registered'::public.storage_scope
  AND order_id IS NULL
  AND deleted_at IS NOT NULL
  AND deletion_reason = 'active_order_canceled'
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type = 'registered'::public.order_type
      AND submission_record.status = 'expired'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
  )
);

CREATE POLICY order_submissions_file_analysis_owner_completion_lock
ON public.order_submissions
FOR UPDATE TO swiftpress_file_analysis_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
);

CREATE POLICY order_submissions_file_analysis_owner_canceled_lock
ON public.order_submissions
FOR UPDATE TO swiftpress_file_analysis_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND service_code IN ('bw_print', 'colored_print', 'book_binding')
  AND status = 'expired'::public.submission_status
  AND configuration_locked_at IS NULL
);

CREATE POLICY file_page_analyses_file_analysis_owner_cancel_delete
ON public.file_page_analyses
FOR DELETE TO swiftpress_file_analysis_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE analysis_record.id = file_page_analyses.file_analysis_id
      AND analysis_record.service_code IN ('bw_print', 'colored_print')
      AND file_record.order_id IS NULL
      AND submission_record.status = 'expired'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
  )
);

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.request_registered_customer_active_order_cancellation(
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
    AND service_code IN ('bw_print', 'colored_print', 'book_binding')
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

REVOKE ALL ON FUNCTION public.request_registered_customer_active_order_cancellation(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.request_registered_customer_active_order_cancellation(uuid)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_analysis_owner;

CREATE FUNCTION public.is_registered_customer_analysis_cancellation_requested(
  p_analysis_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT COALESCE((
    SELECT submission_record.status = 'expired'::public.submission_status
    FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE analysis_record.id = p_analysis_id
      AND analysis_record.service_code IN ('bw_print', 'colored_print', 'book_binding')
      AND file_record.order_id IS NULL
      AND submission_record.order_type = 'registered'::public.order_type
      AND submission_record.configuration_locked_at IS NULL
  ), false);
$function$;

CREATE FUNCTION public.retire_registered_customer_canceled_analysis(
  p_analysis_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
BEGIN
  SELECT file_record.submission_id
  INTO v_submission_id
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = p_analysis_id
    AND file_record.order_id IS NULL
    AND submission_record.status = 'expired'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL;
  IF v_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canceled analysis is unavailable' USING ERRCODE = 'P0002';
  END IF;
  UPDATE public.file_analyses AS analysis_record
  SET status = 'failed'::public.analysis_status,
      total_pages = NULL,
      summary = '{}'::jsonb,
      error_code = 'canceled',
      error_message = 'Active order canceled by customer.',
      completed_at = pg_catalog.clock_timestamp()
  FROM public.order_files AS file_record,
       public.order_submissions AS submission_record
  WHERE analysis_record.id = p_analysis_id
    AND file_record.id = analysis_record.file_id
    AND submission_record.id = file_record.submission_id
    AND analysis_record.status IN ('queued', 'processing')
    AND file_record.order_id IS NULL
    AND submission_record.status = 'expired'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL;
  RETURN v_submission_id;
END;
$function$;

CREATE FUNCTION public.finalize_registered_customer_active_order_cancellation(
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
    AND service_code IN ('bw_print', 'colored_print', 'book_binding')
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

CREATE FUNCTION public.guard_file_analysis_completion_against_cancellation()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.status = 'completed'::public.analysis_status
     AND OLD.status IS DISTINCT FROM NEW.status THEN
    PERFORM 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE file_record.id = NEW.file_id
      AND file_record.order_id IS NULL
      AND submission_record.status = 'draft'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
    FOR UPDATE OF submission_record;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'SwiftPress canceled or locked analysis cannot be completed' USING ERRCODE = 'P0002';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER guard_file_analysis_completion_against_cancellation
BEFORE UPDATE OF status ON public.file_analyses
FOR EACH ROW EXECUTE FUNCTION public.guard_file_analysis_completion_against_cancellation();

RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE TRIGGER ON public.file_analyses FROM swiftpress_file_analysis_owner;

REVOKE ALL ON FUNCTION public.is_registered_customer_analysis_cancellation_requested(uuid),
  public.retire_registered_customer_canceled_analysis(uuid),
  public.finalize_registered_customer_active_order_cancellation(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_registered_customer_analysis_cancellation_requested(uuid),
  public.retire_registered_customer_canceled_analysis(uuid),
  public.finalize_registered_customer_active_order_cancellation(uuid)
TO service_role;
REVOKE ALL ON FUNCTION public.guard_file_analysis_completion_against_cancellation()
FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
