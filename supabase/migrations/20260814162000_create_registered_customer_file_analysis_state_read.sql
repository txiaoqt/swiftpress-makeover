BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Trusted Registered-Customer AFA state read.
--
-- A trusted backend processor may inspect the minimized persisted
-- state of one eligible analysis after an ambiguous lifecycle RPC
-- response. This capability is observational only: it does not
-- queue, claim, complete, fail, or otherwise mutate AFA state.
-- ============================================================

CREATE FUNCTION public.get_registered_customer_file_analysis_state(
  p_analysis_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_state jsonb;
BEGIN
  IF p_analysis_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress analysis identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'analysis_id', analysis_record.id,
    'file_id', file_record.id,
    'service_code', analysis_record.service_code,
    'status', analysis_record.status,
    'engine_version', analysis_record.engine_version,
    'validated_page_count', file_record.page_count,
    'total_pages', analysis_record.total_pages,
    'summary', analysis_record.summary,
    'error_code', analysis_record.error_code,
    'error_message', analysis_record.error_message,
    'started_at', analysis_record.started_at,
    'completed_at', analysis_record.completed_at,
    'page_analysis_count', (
      SELECT pg_catalog.count(*)
      FROM public.file_page_analyses AS page_record
      WHERE page_record.file_analysis_id = analysis_record.id
    )
  )
  INTO v_state
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.service_code = submission_record.service_code
    AND analysis_record.service_code IN (
      'bw_print',
      'colored_print',
      'book_binding'
    )
    AND service_record.requires_afa = true
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope =
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.validation_status =
      'valid'::public.file_validation_status
    AND file_record.page_count > 0
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL;

  IF v_state IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer file analysis state is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_state;
END;
$function$;

COMMENT ON FUNCTION
  public.get_registered_customer_file_analysis_state(uuid) IS
  'Returns minimized persisted state for one eligible Registered-Customer AFA analysis so trusted processors can recover after ambiguous RPC responses.';

REVOKE ALL
ON FUNCTION public.get_registered_customer_file_analysis_state(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.get_registered_customer_file_analysis_state(uuid)
TO service_role;

-- Use the established protected-owner ownership-transfer pattern.
GRANT CREATE
ON SCHEMA public
TO swiftpress_file_analysis_owner;

GRANT swiftpress_file_analysis_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.get_registered_customer_file_analysis_state(uuid)
OWNER TO swiftpress_file_analysis_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_file_analysis_owner;

REVOKE swiftpress_file_analysis_owner
FROM postgres;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (
      membership_record.roleid =
        'swiftpress_file_analysis_owner'::regrole
      OR membership_record.member =
        'swiftpress_file_analysis_owner'::regrole
    )
      AND (
        membership_record.inherit_option
        OR membership_record.set_option
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_file_analysis_owner retains unsafe role membership';
  END IF;
END;
$$;

COMMIT;
