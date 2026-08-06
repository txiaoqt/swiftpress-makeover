BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Service contract and Tarpaulin-size validation foundation.
--
-- Approved functions and triggers:
--   - validate_service_contract
--   - validate_tarpaulin_size
--
-- Approved prerequisite data:
--   - establish the singleton public.tarpaulin_settings row
--     with existing table defaults when it does not exist
--
-- This migration intentionally does not:
--   - modify any existing table, enum, constraint, or index
--   - overwrite an existing Tarpaulin settings row
--   - implement upload, submission, costing, payment, queue,
--     claiming, release, inventory, retention, RLS, policy,
--     view, reporting, API, or UI behavior
-- ============================================================

INSERT INTO public.tarpaulin_settings (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

CREATE FUNCTION public.validate_service_contract()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  CASE NEW.code
    WHEN 'bw_print' THEN
      IF NEW.allows_registered_orders IS DISTINCT FROM true
        OR NEW.allows_walk_in_orders IS DISTINCT FROM true
        OR NEW.requires_afa IS DISTINCT FROM true
        OR NEW.queue_lane IS DISTINCT FROM
          'standard'::public.queue_lane
        OR NEW.estimate_mode IS DISTINCT FROM
          'queue_based'::public.estimate_mode
      THEN
        RAISE EXCEPTION
          USING
            ERRCODE = '23514',
            MESSAGE =
              'B&W Print service configuration violates its approved operational contract';
      END IF;

    WHEN 'colored_print' THEN
      IF NEW.allows_registered_orders IS DISTINCT FROM true
        OR NEW.allows_walk_in_orders IS DISTINCT FROM true
        OR NEW.requires_afa IS DISTINCT FROM true
        OR NEW.queue_lane IS DISTINCT FROM
          'standard'::public.queue_lane
        OR NEW.estimate_mode IS DISTINCT FROM
          'queue_based'::public.estimate_mode
      THEN
        RAISE EXCEPTION
          USING
            ERRCODE = '23514',
            MESSAGE =
              'Colored Print service configuration violates its approved operational contract';
      END IF;

    WHEN 'book_binding' THEN
      IF NEW.allows_registered_orders IS DISTINCT FROM true
        OR NEW.allows_walk_in_orders IS DISTINCT FROM true
        OR NEW.requires_afa IS DISTINCT FROM true
        OR NEW.queue_lane IS DISTINCT FROM
          'standard'::public.queue_lane
        OR NEW.estimate_mode IS DISTINCT FROM
          'queue_based'::public.estimate_mode
      THEN
        RAISE EXCEPTION
          USING
            ERRCODE = '23514',
            MESSAGE =
              'Book Binding service configuration violates its approved operational contract';
      END IF;

    WHEN 'photo_print' THEN
      IF NEW.allows_registered_orders IS DISTINCT FROM true
        OR NEW.allows_walk_in_orders IS DISTINCT FROM true
        OR NEW.requires_afa IS DISTINCT FROM false
        OR NEW.queue_lane IS DISTINCT FROM
          'standard'::public.queue_lane
        OR NEW.estimate_mode IS DISTINCT FROM
          'queue_based'::public.estimate_mode
      THEN
        RAISE EXCEPTION
          USING
            ERRCODE = '23514',
            MESSAGE =
              'Photo Print service configuration violates its approved operational contract';
      END IF;

    WHEN 'tarpaulin_printing' THEN
      IF NEW.allows_registered_orders IS DISTINCT FROM true
        OR NEW.allows_walk_in_orders IS DISTINCT FROM false
        OR NEW.requires_afa IS DISTINCT FROM false
        OR NEW.maximum_files IS DISTINCT FROM 1
        OR NEW.queue_lane IS DISTINCT FROM
          'tarpaulin'::public.queue_lane
        OR NEW.estimate_mode IS DISTINCT FROM
          'production_window'::public.estimate_mode
      THEN
        RAISE EXCEPTION
          USING
            ERRCODE = '23514',
            MESSAGE =
              'Tarpaulin Printing service configuration violates its approved operational contract';
      END IF;

    ELSE
      RAISE EXCEPTION
        USING
          ERRCODE = '23514',
          MESSAGE =
            'Service code is outside the approved SwiftPress catalog';
  END CASE;

  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.validate_tarpaulin_size()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  settings_record record;
BEGIN
  SELECT
    settings.minimum_short_side_ft,
    settings.minimum_long_side_ft,
    settings.maximum_short_side_ft,
    settings.maximum_long_side_ft,
    settings.dimension_increment_ft
  INTO settings_record
  FROM public.tarpaulin_settings AS settings
  WHERE settings.id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '55000',
        MESSAGE =
          'Tarpaulin settings must exist before Tarpaulin sizes can be changed';
  END IF;

  IF NEW.short_side_ft > NEW.long_side_ft THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'Tarpaulin size dimensions must be normalized from short side to long side';
  END IF;

  IF NEW.short_side_ft <
      settings_record.minimum_short_side_ft
    OR NEW.long_side_ft <
      settings_record.minimum_long_side_ft
  THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'Tarpaulin size is below the configured minimum dimensions';
  END IF;

  IF NEW.short_side_ft >
      settings_record.maximum_short_side_ft
    OR NEW.long_side_ft >
      settings_record.maximum_long_side_ft
  THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'Tarpaulin size exceeds the configured maximum dimensions';
  END IF;

  IF pg_catalog.mod(
    NEW.short_side_ft -
      settings_record.minimum_short_side_ft,
    settings_record.dimension_increment_ft
  ) <> 0
    OR pg_catalog.mod(
      NEW.long_side_ft -
        settings_record.minimum_long_side_ft,
      settings_record.dimension_increment_ft
    ) <> 0
  THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'Tarpaulin size must align with the configured dimension increment';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE TRIGGER validate_service_contract
BEFORE INSERT OR UPDATE
ON public.services
FOR EACH ROW
EXECUTE FUNCTION public.validate_service_contract();

CREATE TRIGGER validate_tarpaulin_size
BEFORE INSERT OR UPDATE
ON public.tarpaulin_sizes
FOR EACH ROW
EXECUTE FUNCTION public.validate_tarpaulin_size();

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  minimum_short_side_ft,
  minimum_long_side_ft,
  maximum_short_side_ft,
  maximum_long_side_ft,
  dimension_increment_ft
)
ON TABLE public.tarpaulin_settings
TO swiftpress_function_owner;

REVOKE ALL
ON FUNCTION public.validate_service_contract()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.validate_tarpaulin_size()
FROM PUBLIC, anon, authenticated, service_role;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.validate_service_contract()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.validate_tarpaulin_size()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;