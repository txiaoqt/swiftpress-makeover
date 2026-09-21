BEGIN;

-- DB-1D-B: durable, Storage-first cleanup coordination for abandoned Guest
-- resources. Physical private Storage deletion remains an application-worker
-- responsibility; SQL only claims work and finalizes metadata afterward.

ALTER TABLE public.order_files
  ADD COLUMN cleanup_claimed_at timestamptz,
  ADD COLUMN cleanup_claim_id uuid;

ALTER TABLE public.order_files
  ADD CONSTRAINT order_files_cleanup_claim_pair_check
  CHECK (
    (cleanup_claimed_at IS NULL AND cleanup_claim_id IS NULL)
    OR
    (cleanup_claimed_at IS NOT NULL AND cleanup_claim_id IS NOT NULL)
  ),
  ADD CONSTRAINT order_files_cleanup_claim_deleted_check
  CHECK (
    deleted_at IS NULL
    OR (cleanup_claimed_at IS NULL AND cleanup_claim_id IS NULL)
  );

CREATE INDEX order_files_cleanup_claim_idx
  ON public.order_files (cleanup_claimed_at)
  WHERE deleted_at IS NULL
    AND cleanup_claimed_at IS NOT NULL;

-- The protected cleanup owner already has Guest-session SELECT, orders SELECT,
-- the established order_files identity columns, and the trusted-request helper
-- dependency. Add only the missing columns and RLS surfaces for this package.
GRANT SELECT (customer_id)
ON public.order_submissions TO swiftpress_function_owner;

-- SELECT ... FOR UPDATE requires narrow UPDATE eligibility even though the
-- cleanup worker never changes the submission row.
GRANT UPDATE (id)
ON public.order_submissions TO swiftpress_function_owner;

GRANT SELECT (
  retention_delete_at, cleanup_claimed_at, cleanup_claim_id
) ON public.order_files TO swiftpress_function_owner;

GRANT SELECT (order_id)
ON public.order_files
TO swiftpress_function_owner;

GRANT UPDATE (
  retention_delete_at, deleted_at, deletion_reason,
  cleanup_claimed_at, cleanup_claim_id
) ON public.order_files TO swiftpress_function_owner;

GRANT SELECT (submission_id)
ON public.orders
TO swiftpress_function_owner;

CREATE POLICY orders_guest_cleanup_owner_select
ON public.orders
FOR SELECT
TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN (
    'book_binding', 'bw_print', 'colored_print', 'photo_print'
  )
  AND queue_lane = 'standard'
);

CREATE POLICY order_submissions_guest_cleanup_owner_lock
ON public.order_submissions
FOR UPDATE
TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN (
    'book_binding', 'bw_print', 'colored_print', 'photo_print'
  )
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN (
    'book_binding', 'bw_print', 'colored_print', 'photo_print'
  )
);

CREATE POLICY order_files_guest_cleanup_owner_update
ON public.order_files
FOR UPDATE
TO swiftpress_function_owner
USING (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'walk_in_temporary'
  AND order_id IS NULL
  AND deleted_at IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.service_code IN (
        'book_binding', 'bw_print', 'colored_print', 'photo_print'
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.orders AS order_record
        WHERE order_record.submission_id = submission_record.id
      )
  )
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND storage_scope = 'walk_in_temporary'
  AND order_id IS NULL
  AND (
    deleted_at IS NULL
    OR (
      deletion_reason = 'guest_abandoned_retention'
      AND cleanup_claimed_at IS NULL
      AND cleanup_claim_id IS NULL
    )
  )
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.service_code IN (
        'book_binding', 'bw_print', 'colored_print', 'photo_print'
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.orders AS order_record
        WHERE order_record.submission_id = submission_record.id
      )
  )
);

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.prevent_walk_in_order_during_file_cleanup()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.order_type = 'walk_in'
     AND NEW.customer_id IS NULL
     AND NEW.guest_session_id IS NOT NULL
     AND NEW.queue_lane = 'standard'
     AND NEW.service_code IN (
       'book_binding', 'bw_print', 'colored_print', 'photo_print'
     )
     AND EXISTS (
       SELECT 1
       FROM public.order_files AS file_record
       WHERE file_record.submission_id = NEW.submission_id
         AND file_record.storage_scope = 'walk_in_temporary'
         AND file_record.order_id IS NULL
         AND file_record.deleted_at IS NULL
         AND file_record.retention_delete_at IS NOT NULL
         AND file_record.retention_delete_at <= pg_catalog.clock_timestamp()
     ) THEN
    RAISE EXCEPTION
      'SwiftPress canonical order is blocked by active Guest cleanup'
      USING ERRCODE = '55000';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.claim_guest_abandoned_file_cleanup(
  p_limit integer DEFAULT 25
)
RETURNS TABLE (
  file_id uuid,
  cleanup_claim_id uuid,
  guest_session_id uuid,
  submission_id uuid,
  file_sequence integer,
  original_bucket text,
  original_object_path text,
  preview_bucket text,
  preview_object_path text,
  retention_delete_at timestamptz
)
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup batch size is invalid'
      USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  WITH eligible AS (
    SELECT
      file_record.id AS file_id,
      submission_record.id AS submission_id,
      submission_record.guest_session_id,
      file_record.file_sequence,
      session_record.sanitized_at
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    JOIN public.guest_sessions AS session_record
      ON session_record.id = submission_record.guest_session_id
    WHERE submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.service_code IN (
        'book_binding', 'bw_print', 'colored_print', 'photo_print'
      )
      AND session_record.status = 'terminated'
      AND session_record.sanitized_at IS NOT NULL
      AND session_record.sanitized_at
            <= pg_catalog.clock_timestamp() - interval '24 hours'
      AND COALESCE(
            file_record.retention_delete_at,
            session_record.sanitized_at + interval '24 hours'
          ) <= pg_catalog.clock_timestamp()
      AND file_record.storage_scope = 'walk_in_temporary'
      AND file_record.deleted_at IS NULL
      AND file_record.order_id IS NULL
      AND file_record.original_bucket = 'order-files'
      AND file_record.original_object_path = pg_catalog.format(
        'walk-in/%s/%s/%s',
        submission_record.guest_session_id,
        submission_record.id,
        file_record.file_sequence
      )
      AND (
        (
          file_record.preview_bucket IS NULL
          AND file_record.preview_object_path IS NULL
        )
        OR (
          file_record.preview_bucket = 'order-files'
          AND file_record.preview_object_path = pg_catalog.format(
            'validation-previews/registered/%s/%s.pdf',
            submission_record.id,
            file_record.id
          )
        )
      )
      AND (
        file_record.cleanup_claimed_at IS NULL
        OR file_record.cleanup_claimed_at
             <= pg_catalog.clock_timestamp() - interval '15 minutes'
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.orders AS order_record
        WHERE order_record.submission_id = submission_record.id
      )
    ORDER BY session_record.sanitized_at, file_record.id
    LIMIT p_limit
    FOR UPDATE OF file_record, submission_record SKIP LOCKED
  ),
  claimed AS (
    UPDATE public.order_files AS file_record
    SET
      retention_delete_at = COALESCE(
        file_record.retention_delete_at,
        eligible.sanitized_at + interval '24 hours'
      ),
      cleanup_claimed_at = pg_catalog.clock_timestamp(),
      cleanup_claim_id = pg_catalog.gen_random_uuid()
    FROM eligible
    WHERE file_record.id = eligible.file_id
      AND file_record.order_id IS NULL
      AND file_record.deleted_at IS NULL
      AND NOT EXISTS (
        SELECT 1
        FROM public.orders AS order_record
        WHERE order_record.submission_id = file_record.submission_id
      )
    RETURNING
      file_record.id,
      file_record.cleanup_claim_id,
      file_record.submission_id,
      file_record.file_sequence,
      file_record.original_bucket,
      file_record.original_object_path,
      file_record.preview_bucket,
      file_record.preview_object_path,
      file_record.retention_delete_at
  )
  SELECT
    claimed.id,
    claimed.cleanup_claim_id,
    eligible.guest_session_id,
    claimed.submission_id,
    claimed.file_sequence,
    claimed.original_bucket,
    claimed.original_object_path,
    claimed.preview_bucket,
    claimed.preview_object_path,
    claimed.retention_delete_at
  FROM claimed
  JOIN eligible ON eligible.file_id = claimed.id;
END;
$function$;

CREATE FUNCTION public.release_guest_abandoned_file_cleanup(
  p_file_id uuid,
  p_cleanup_claim_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_claim_id uuid;
  v_claimed_at timestamptz;
  v_deleted_at timestamptz;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF p_file_id IS NULL OR p_cleanup_claim_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup claim is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    file_record.cleanup_claim_id,
    file_record.cleanup_claimed_at,
    file_record.deleted_at
  INTO v_claim_id, v_claimed_at, v_deleted_at
  FROM public.order_files AS file_record
  WHERE file_record.id = p_file_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_deleted_at IS NOT NULL
     OR v_claimed_at IS NULL
     OR v_claim_id IS DISTINCT FROM p_cleanup_claim_id THEN
    RETURN false;
  END IF;

  UPDATE public.order_files
  SET cleanup_claimed_at = NULL,
      cleanup_claim_id = NULL
  WHERE id = p_file_id
    AND cleanup_claimed_at IS NOT NULL
    AND cleanup_claim_id = p_cleanup_claim_id
    AND deleted_at IS NULL;

  RETURN FOUND;
END;
$function$;

CREATE FUNCTION public.finalize_guest_abandoned_file_cleanup(
  p_file_id uuid,
  p_cleanup_claim_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_file record;
  v_submission record;
  v_session record;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF p_file_id IS NULL OR p_cleanup_claim_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup claim is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    file_record.submission_id,
    file_record.file_sequence,
    file_record.storage_scope,
    file_record.order_id,
    file_record.original_bucket,
    file_record.original_object_path,
    file_record.preview_bucket,
    file_record.preview_object_path,
    file_record.retention_delete_at,
    file_record.deleted_at,
    file_record.cleanup_claim_id,
    file_record.cleanup_claimed_at
  INTO v_file
  FROM public.order_files AS file_record
  WHERE file_record.id = p_file_id
  FOR UPDATE;

  IF NOT FOUND OR v_file.deleted_at IS NOT NULL THEN
    RETURN false;
  END IF;

  IF v_file.cleanup_claim_id IS DISTINCT FROM p_cleanup_claim_id
     OR v_file.cleanup_claimed_at IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup claim is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    submission_record.id,
    submission_record.order_type,
    submission_record.customer_id,
    submission_record.guest_session_id,
    submission_record.service_code
  INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = v_file.submission_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_submission.order_type <> 'walk_in'
     OR v_submission.customer_id IS NOT NULL
     OR v_submission.guest_session_id IS NULL
     OR v_submission.service_code NOT IN (
       'book_binding', 'bw_print', 'colored_print', 'photo_print'
     ) THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup submission is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT session_record.status, session_record.sanitized_at
  INTO v_session
  FROM public.guest_sessions AS session_record
  WHERE session_record.id = v_submission.guest_session_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_session.status <> 'terminated'
     OR v_session.sanitized_at IS NULL
     OR v_session.sanitized_at
          > pg_catalog.clock_timestamp() - interval '24 hours'
     OR v_file.retention_delete_at IS NULL
     OR v_file.retention_delete_at > pg_catalog.clock_timestamp() THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup retention is unavailable'
      USING ERRCODE = '55000';
  END IF;

  IF v_file.storage_scope <> 'walk_in_temporary'
     OR v_file.order_id IS NOT NULL
     OR v_file.original_bucket <> 'order-files'
     OR v_file.original_object_path IS DISTINCT FROM pg_catalog.format(
       'walk-in/%s/%s/%s',
       v_submission.guest_session_id,
       v_submission.id,
       v_file.file_sequence
     )
     OR NOT (
       (
         v_file.preview_bucket IS NULL
         AND v_file.preview_object_path IS NULL
       )
       OR (
         v_file.preview_bucket = 'order-files'
         AND v_file.preview_object_path = pg_catalog.format(
           'validation-previews/registered/%s/%s.pdf',
           v_submission.id,
           p_file_id
         )
       )
     ) THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup file is protected'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.orders AS order_record
    WHERE order_record.submission_id = v_submission.id
  ) THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup order boundary is protected'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.order_files
  SET deleted_at = pg_catalog.clock_timestamp(),
      deletion_reason = 'guest_abandoned_retention',
      cleanup_claimed_at = NULL,
      cleanup_claim_id = NULL
  WHERE id = p_file_id
    AND cleanup_claim_id = p_cleanup_claim_id
    AND cleanup_claimed_at IS NOT NULL
    AND deleted_at IS NULL
    AND order_id IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest cleanup could not be finalized'
      USING ERRCODE = '55000';
  END IF;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION
  public.claim_guest_abandoned_file_cleanup(integer),
  public.release_guest_abandoned_file_cleanup(uuid,uuid),
  public.finalize_guest_abandoned_file_cleanup(uuid,uuid),
  public.prevent_walk_in_order_during_file_cleanup()
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.claim_guest_abandoned_file_cleanup(integer),
  public.release_guest_abandoned_file_cleanup(uuid,uuid),
  public.finalize_guest_abandoned_file_cleanup(uuid,uuid)
TO service_role;

-- The migration executor creates the trigger. Temporarily admit only postgres
-- to reference the protected helper, then remove that explicit ACL immediately.
GRANT EXECUTE ON FUNCTION
  public.prevent_walk_in_order_during_file_cleanup()
TO postgres;

RESET ROLE;

CREATE TRIGGER guest_cleanup_00_prevent_walk_in_order
BEFORE INSERT ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.prevent_walk_in_order_during_file_cleanup();

SET ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION
  public.prevent_walk_in_order_during_file_cleanup()
FROM postgres;
RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

NOTIFY pgrst, 'reload schema';

COMMIT;
