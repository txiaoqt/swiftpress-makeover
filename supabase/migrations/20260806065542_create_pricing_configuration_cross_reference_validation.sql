BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Pricing configuration cross-reference validation foundation.
--
-- This migration implements four approved validation triggers:
--   - validate_coverage_range
--   - validate_photo_rate
--   - validate_document_rate
--   - validate_tarpaulin_rate
--
-- It intentionally does not:
--   - modify a table, enum, constraint, or index
--   - implement service-contract validation
--   - implement Photo Print option JSON validation
--   - implement Tarpaulin-size normalization
--   - implement Automated Cost Computation
--   - implement inventory-usage selector validation
--   - enable Row Level Security or create policies
--   - create views or seed data
-- ============================================================

CREATE FUNCTION public.validate_coverage_range()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
BEGIN
  IF NEW.is_active
    AND NEW.trigger_type =
      'percentage_range'::public.coverage_trigger
  THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(
        'swiftpress:coverage-range:' || NEW.service_code,
        0
      )
    );

    IF EXISTS (
      SELECT 1
      FROM public.coverage_tiers AS existing_tier
      WHERE existing_tier.service_code = NEW.service_code
        AND existing_tier.is_active
        AND existing_tier.trigger_type =
          'percentage_range'::public.coverage_trigger
        AND existing_tier.id <> NEW.id
        AND NEW.minimum_coverage_pct <=
          existing_tier.maximum_coverage_pct
        AND NEW.maximum_coverage_pct >=
          existing_tier.minimum_coverage_pct
    ) THEN
      RAISE EXCEPTION
        USING
          ERRCODE = '23514',
          MESSAGE =
            'active percentage coverage ranges cannot overlap '
            'for the same service';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_coverage_range() IS
  'Prevents overlapping active percentage coverage ranges within one service.';

CREATE FUNCTION public.validate_photo_rate()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  option_category public.photo_option_category;
BEGIN
  SELECT option_record.category
  INTO option_category
  FROM public.photo_print_options AS option_record
  WHERE option_record.id = NEW.photo_option_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23503',
        MESSAGE = 'referenced Photo Print option does not exist';
  END IF;

  IF option_category =
      'loose_print'::public.photo_option_category
    AND NEW.material IS NULL
  THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'an active or inactive loose-print rate requires '
          'a Photo Print material';
  END IF;

  IF option_category IN (
      'package'::public.photo_option_category,
      'studio_display_only'::public.photo_option_category
    )
    AND NEW.material IS NOT NULL
  THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'package and studio display-only rates cannot '
          'specify a Photo Print material';
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_photo_rate() IS
  'Enforces the approved material rule for each Photo Print option category.';

CREATE FUNCTION public.validate_document_rate()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  tier_service_code text;
BEGIN
  SELECT tier_record.service_code
  INTO tier_service_code
  FROM public.coverage_tiers AS tier_record
  WHERE tier_record.id = NEW.coverage_tier_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23503',
        MESSAGE = 'referenced coverage tier does not exist';
  END IF;

  IF tier_service_code <> NEW.service_code THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'document rate service must match the referenced '
          'coverage tier service';
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_document_rate() IS
  'Requires a document rate and its coverage tier to belong to the same service.';

CREATE FUNCTION public.validate_tarpaulin_rate()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  size_is_active boolean;
  material_is_active boolean;
BEGIN
  SELECT size_record.is_active
  INTO size_is_active
  FROM public.tarpaulin_sizes AS size_record
  WHERE size_record.id = NEW.tarpaulin_size_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23503',
        MESSAGE = 'referenced Tarpaulin size does not exist';
  END IF;

  SELECT material_record.is_active
  INTO material_is_active
  FROM public.tarpaulin_materials AS material_record
  WHERE material_record.id = NEW.tarpaulin_material_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23503',
        MESSAGE = 'referenced Tarpaulin material does not exist';
  END IF;

  IF NEW.is_active AND NOT size_is_active THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'an active Tarpaulin rate requires an active size';
  END IF;

  IF NEW.is_active AND NOT material_is_active THEN
    RAISE EXCEPTION
      USING
        ERRCODE = '23514',
        MESSAGE =
          'an active Tarpaulin rate requires an active material';
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_tarpaulin_rate() IS
  'Requires active Tarpaulin rates to reference active sizes and materials.';

CREATE TRIGGER validate_coverage_range
BEFORE INSERT OR UPDATE
ON public.coverage_tiers
FOR EACH ROW
EXECUTE FUNCTION public.validate_coverage_range();

CREATE TRIGGER validate_photo_rate
BEFORE INSERT OR UPDATE
ON public.photo_print_rates
FOR EACH ROW
EXECUTE FUNCTION public.validate_photo_rate();

CREATE TRIGGER validate_document_rate
BEFORE INSERT OR UPDATE
ON public.document_print_rates
FOR EACH ROW
EXECUTE FUNCTION public.validate_document_rate();

CREATE TRIGGER validate_tarpaulin_rate
BEFORE INSERT OR UPDATE
ON public.tarpaulin_rates
FOR EACH ROW
EXECUTE FUNCTION public.validate_tarpaulin_rate();

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  service_code,
  trigger_type,
  minimum_coverage_pct,
  maximum_coverage_pct,
  is_active
)
ON TABLE public.coverage_tiers
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  category
)
ON TABLE public.photo_print_options
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  is_active
)
ON TABLE public.tarpaulin_sizes
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  is_active
)
ON TABLE public.tarpaulin_materials
TO swiftpress_function_owner;

REVOKE ALL
ON FUNCTION public.validate_coverage_range()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.validate_photo_rate()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.validate_document_rate()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.validate_tarpaulin_rate()
FROM PUBLIC, anon, authenticated, service_role;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.validate_coverage_range()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.validate_photo_rate()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.validate_document_rate()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION public.validate_tarpaulin_rate()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;