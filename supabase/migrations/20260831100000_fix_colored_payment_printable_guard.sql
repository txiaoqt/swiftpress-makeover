BEGIN;

-- The shared guard runs for payment rows as well as order rows.  Only orders
-- have total_pages, so keep the snapshot comparison inside the orders branch.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.enforce_colored_printable_output()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path=pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_service text;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN
    IF NEW.service_code<>'colored_print' OR NEW.status<>'payment_pending' THEN RETURN NEW; END IF;
    v_submission_id:=NEW.id;
    v_service:=NEW.service_code;
  ELSIF TG_TABLE_NAME='payments' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF;
    v_submission_id:=NEW.submission_id;
    SELECT service_code INTO v_service FROM public.order_submissions WHERE id=v_submission_id;
  ELSIF TG_TABLE_NAME='orders' THEN
    IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF;
    v_submission_id:=NEW.submission_id;
    v_service:=NEW.service_code;
  ELSE
    RAISE EXCEPTION 'SwiftPress Colored printable-output guard is misconfigured' USING ERRCODE='55000';
  END IF;

  IF v_service<>'colored_print' THEN RETURN NEW; END IF;

  SELECT * INTO v_source,v_printable,v_blank,v_mono,v_color
  FROM public.swiftpress_colored_submission_production_counts(v_submission_id);

  IF v_printable IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable' USING ERRCODE='55000';
  END IF;
  IF v_printable=0 THEN
    RAISE EXCEPTION 'SwiftPress Colored submission has no printable content' USING ERRCODE='55000';
  END IF;

  IF TG_TABLE_NAME='order_submissions' THEN
    NEW.calculation_snapshot:=NEW.calculation_snapshot||pg_catalog.jsonb_build_object(
      'source_pages_per_copy',v_source,
      'printable_pages_per_copy',v_printable,
      'blank_pages_skipped_per_copy',v_blank,
      'monochrome_pages_per_copy',v_mono,
      'actual_color_pages_per_copy',v_color
    );
  ELSIF TG_TABLE_NAME='orders' THEN
    IF NEW.total_pages IS DISTINCT FROM v_source THEN
      RAISE EXCEPTION 'SwiftPress Colored source page snapshot is inconsistent' USING ERRCODE='55000';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
