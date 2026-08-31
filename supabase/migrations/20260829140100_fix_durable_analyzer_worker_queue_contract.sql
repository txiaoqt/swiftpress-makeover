BEGIN;

-- Migration 140000 created these functions as the isolated analysis owner,
-- then attempted to repair their ACLs after relinquishing that owner role.
-- Re-assume only the function owner for the bounded body/ACL correction.
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;

GRANT swiftpress_file_analysis_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

-- Ownership and lease authority must be established before revealing whether
-- the associated submission is still eligible. Once authorized, lock and
-- reject canceled/locked submission state before parsing completion payloads.
CREATE OR REPLACE FUNCTION public.complete_registered_customer_file_analysis_attempt(
  p_analysis_id uuid,
  p_worker_id text,
  p_total_pages integer,
  p_summary jsonb,
  p_page_results jsonb
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  PERFORM 1
  FROM public.file_analyses AS analysis_record
  WHERE analysis_record.id = p_analysis_id
    AND analysis_record.status = 'processing'::public.analysis_status
    AND analysis_record.worker_id = pg_catalog.btrim(p_worker_id)
    AND analysis_record.lease_expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE OF analysis_record;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress analysis attempt is no longer owned by this worker'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM 1
  FROM public.file_analyses AS analysis_record
  JOIN public.order_files AS file_record
    ON file_record.id = analysis_record.file_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  WHERE analysis_record.id = p_analysis_id
    AND file_record.order_id IS NULL
    AND submission_record.status = 'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE OF submission_record;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canceled or locked analysis cannot be completed'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN public.complete_registered_customer_file_analysis(
    p_analysis_id, p_total_pages, p_summary, p_page_results
  );
END;
$function$;

-- Leave exactly one service-role worker path. Browser roles and PUBLIC cannot
-- claim, renew, recover, release, or finalize worker-owned attempts.
REVOKE ALL ON FUNCTION
  public.claim_next_registered_customer_file_analysis(text, text, text, integer, integer),
  public.renew_registered_customer_file_analysis_lease(uuid, text, integer),
  public.recover_stale_registered_customer_file_analyses(integer, integer),
  public.complete_registered_customer_file_analysis_attempt(uuid, text, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis_attempt(uuid, text, text, text),
  public.release_registered_customer_file_analysis_attempt(uuid, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.claim_next_registered_customer_file_analysis(text, text, text, integer, integer),
  public.renew_registered_customer_file_analysis_lease(uuid, text, integer),
  public.recover_stale_registered_customer_file_analyses(integer, integer),
  public.complete_registered_customer_file_analysis_attempt(uuid, text, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis_attempt(uuid, text, text, text),
  public.release_registered_customer_file_analysis_attempt(uuid, text)
TO service_role;

-- Preserve historical functions but close the ownerless path that bypasses
-- Package 3 worker identity, leases, and stale-owner rejection.
REVOKE ALL ON FUNCTION
  public.claim_registered_customer_file_analysis(uuid, text),
  public.complete_registered_customer_file_analysis(uuid, integer, jsonb, jsonb),
  public.fail_registered_customer_file_analysis(uuid, text, text)
FROM PUBLIC, anon, authenticated, service_role;

RESET ROLE;

REVOKE swiftpress_file_analysis_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership_record
    WHERE (membership_record.roleid = 'swiftpress_file_analysis_owner'::regrole
       OR membership_record.member = 'swiftpress_file_analysis_owner'::regrole)
      AND (membership_record.inherit_option OR membership_record.set_option)
  ) THEN
    RAISE EXCEPTION 'swiftpress_file_analysis_owner retains unsafe role membership';
  END IF;
END;
$$;

COMMIT;
