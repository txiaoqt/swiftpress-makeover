BEGIN;

SET ROLE postgres;

-- The existing configuration owner already has every column privilege used by
-- the explicit Book Binding projection and setter. Keep the four unrelated
-- order_submissions columns intentionally unavailable.
DO $privilege_check$
DECLARE
  missing_privilege text;
BEGIN
  SELECT pg_catalog.string_agg(
    pg_catalog.format('%I.%I %s', required.table_name, required.column_name, required.operation),
    ', '
    ORDER BY required.table_name, required.operation, required.column_name
  )
  INTO missing_privilege
  FROM (
    VALUES
      ('order_submissions', 'id', 'SELECT'),
      ('order_submissions', 'branch_id', 'SELECT'),
      ('order_submissions', 'customer_id', 'SELECT'),
      ('order_submissions', 'guest_session_id', 'SELECT'),
      ('order_submissions', 'service_code', 'SELECT'),
      ('order_submissions', 'order_type', 'SELECT'),
      ('order_submissions', 'status', 'SELECT'),
      ('order_submissions', 'paper_size', 'SELECT'),
      ('order_submissions', 'book_title_line_count', 'SELECT'),
      ('order_submissions', 'book_name_count', 'SELECT'),
      ('order_submissions', 'quantity', 'SELECT'),
      ('order_submissions', 'branch_locked_at', 'SELECT'),
      ('order_submissions', 'configuration_locked_at', 'SELECT'),
      ('order_submissions', 'expires_at', 'SELECT'),
      ('order_submissions', 'paper_size', 'UPDATE'),
      ('order_submissions', 'book_title_line_count', 'UPDATE'),
      ('order_submissions', 'book_name_count', 'UPDATE'),
      ('order_submissions', 'quantity', 'UPDATE'),
      ('order_files', 'id', 'SELECT'),
      ('order_files', 'submission_id', 'SELECT'),
      ('order_files', 'order_id', 'SELECT'),
      ('order_files', 'page_count', 'SELECT'),
      ('order_files', 'validation_status', 'SELECT'),
      ('order_files', 'deleted_at', 'SELECT'),
      ('file_analyses', 'id', 'SELECT'),
      ('file_analyses', 'file_id', 'SELECT'),
      ('file_analyses', 'service_code', 'SELECT'),
      ('file_analyses', 'status', 'SELECT'),
      ('file_analyses', 'total_pages', 'SELECT')
  ) AS required(table_name, column_name, operation)
  WHERE NOT pg_catalog.has_column_privilege(
    'swiftpress_customer_configuration_owner',
    pg_catalog.format('public.%I', required.table_name),
    required.column_name,
    required.operation
  );

  IF missing_privilege IS NOT NULL THEN
    RAISE EXCEPTION
      'Guest Book Binding configuration owner is missing required privileges: %',
      missing_privilege
      USING ERRCODE = '42501';
  END IF;
END;
$privilege_check$;

CREATE POLICY order_submissions_book_binding_configuration_engine_all
ON public.order_submissions
FOR ALL
TO swiftpress_customer_configuration_owner
USING (
  service_code = 'book_binding'
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'draft'
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
  AND expires_at > pg_catalog.clock_timestamp()
)
WITH CHECK (
  service_code = 'book_binding'
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'draft'
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
  AND expires_at > pg_catalog.clock_timestamp()
);

CREATE POLICY order_files_book_binding_configuration_engine_select
ON public.order_files
FOR SELECT
TO swiftpress_customer_configuration_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'book_binding'
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'draft'
      AND submission_record.branch_locked_at IS NOT NULL
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.expires_at > pg_catalog.clock_timestamp()
  )
);

CREATE POLICY file_analyses_book_binding_configuration_engine_select
ON public.file_analyses
FOR SELECT
TO swiftpress_customer_configuration_owner
USING (
  service_code = 'book_binding'
  AND EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND submission_record.service_code = 'book_binding'
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.status = 'draft'
      AND submission_record.branch_locked_at IS NOT NULL
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.expires_at > pg_catalog.clock_timestamp()
  )
);

-- Ownership transfer uses temporary SET memberships and schema CREATE only.
GRANT CREATE ON SCHEMA public
TO swiftpress_registered_order_owner, swiftpress_customer_configuration_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_customer_configuration_owner TO swiftpress_registered_order_owner
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.book_binding_configuration_engine(
  p_submission_id uuid,
  p_guest_branch_id uuid DEFAULT NULL,
  p_guest_session_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_paper_size public.paper_size;
  v_quantity integer;
  v_book_title_line_count smallint;
  v_book_name_count smallint;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL
     OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    submission_record.id,
    submission_record.paper_size,
    submission_record.quantity,
    submission_record.book_title_line_count,
    submission_record.book_name_count
  INTO
    v_submission_id,
    v_paper_size,
    v_quantity,
    v_book_title_line_count,
    v_book_name_count
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
    AND submission_record.branch_id = p_guest_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
      AND file_record.order_id IS NULL
      AND file_record.validation_status = 'valid'
      AND file_record.page_count > 0
      AND analysis_record.service_code = 'book_binding'
      AND analysis_record.status = 'completed'
      AND analysis_record.total_pages = file_record.page_count
  ) OR EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
     AND analysis_record.service_code = 'book_binding'
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
      AND (
        file_record.order_id IS NOT NULL
        OR file_record.validation_status <> 'valid'
        OR file_record.page_count IS NULL
        OR analysis_record.id IS NULL
        OR analysis_record.status <> 'completed'
        OR analysis_record.total_pages <> file_record.page_count
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'submission_id', v_submission_id,
    'service_code', 'book_binding',
    'paper_size', v_paper_size,
    'quantity', v_quantity,
    'book_title_line_count', v_book_title_line_count,
    'book_name_count', v_book_name_count
  );
END;
$function$;

ALTER FUNCTION public.book_binding_configuration_engine(uuid,uuid,uuid)
OWNER TO swiftpress_customer_configuration_owner;

ALTER FUNCTION public.set_book_binding_configuration_engine(
  uuid,uuid,uuid,public.paper_size,integer,smallint,smallint
)
OWNER TO swiftpress_customer_configuration_owner;

SET ROLE swiftpress_customer_configuration_owner;

REVOKE ALL ON FUNCTION
  public.book_binding_configuration_engine(uuid,uuid,uuid),
  public.set_book_binding_configuration_engine(
    uuid,uuid,uuid,public.paper_size,integer,smallint,smallint
  )
FROM PUBLIC, anon, authenticated, service_role, swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION
  public.book_binding_configuration_engine(uuid,uuid,uuid),
  public.set_book_binding_configuration_engine(
    uuid,uuid,uuid,public.paper_size,integer,smallint,smallint
  )
TO swiftpress_function_owner;

RESET ROLE;

REVOKE CREATE ON SCHEMA public
FROM swiftpress_registered_order_owner, swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner, swiftpress_customer_configuration_owner
FROM postgres;

COMMIT;
