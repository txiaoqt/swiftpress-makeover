BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Inventory-usage rule selector validation foundation.
--
-- Enforces the approved selector families without inventing a
-- complete required/optional selector truth table.
--
-- This migration intentionally does not:
--   - create or alter tables or enum types
--   - require any selector to be present
--   - validate consumption_basis family mappings
--   - validate formula_parameters semantics
--   - calculate or deduct inventory
--   - protect parent configuration updates or deactivations
--   - implement provisional approval or promotion
--   - enable Row Level Security or create policies
--   - create views, seed data, or application code
-- ============================================================

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT SELECT (
  code,
  is_active
)
ON TABLE public.services
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  is_active
)
ON TABLE public.inventory_items
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  service_code,
  is_active
)
ON TABLE public.coverage_tiers
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  category,
  is_orderable,
  is_active
)
ON TABLE public.photo_print_options
TO swiftpress_function_owner;

GRANT SELECT (
  code,
  is_active
)
ON TABLE public.finishing_options
TO swiftpress_function_owner;

GRANT SELECT (
  id,
  inventory_item_id,
  is_active
)
ON TABLE public.tarpaulin_materials
TO swiftpress_function_owner;

GRANT SELECT (
  code,
  is_active
)
ON TABLE public.tarpaulin_addon_options
TO swiftpress_function_owner;

CREATE FUNCTION public.validate_inventory_usage_rule()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  service_is_active boolean;
  inventory_item_is_active boolean;

  coverage_service_code text;
  coverage_is_active boolean;

  photo_option_category text;
  photo_option_is_orderable boolean;
  photo_option_is_active boolean;

  finishing_is_active boolean;

  material_inventory_item_id uuid;
  material_is_active boolean;

  addon_is_active boolean;
BEGIN
  SELECT service.is_active
  INTO service_is_active
  FROM public.services AS service
  WHERE service.code = NEW.service_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING
      ERRCODE = '23503',
      MESSAGE = format(
        'Inventory usage rule references unknown service %L.',
        NEW.service_code
      );
  END IF;

  SELECT inventory_item.is_active
  INTO inventory_item_is_active
  FROM public.inventory_items AS inventory_item
  WHERE inventory_item.id = NEW.inventory_item_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING
      ERRCODE = '23503',
      MESSAGE = format(
        'Inventory usage rule references unknown inventory item %s.',
        NEW.inventory_item_id
      );
  END IF;

  IF NEW.is_active AND NOT service_is_active THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE =
        'An active inventory usage rule requires an active service.';
  END IF;

  IF NEW.is_active AND NOT inventory_item_is_active THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE =
        'An active inventory usage rule requires an active inventory item.';
  END IF;

  IF NEW.service_code IN (
    'bw_print',
    'colored_print'
  ) THEN
    IF NEW.photo_option_id IS NOT NULL
       OR NEW.photo_material IS NOT NULL
       OR NEW.tarpaulin_material_id IS NOT NULL
       OR NEW.tarpaulin_addon_code IS NOT NULL THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Document print inventory rules may not use Photo Print or Tarpaulin selectors.';
    END IF;

  ELSIF NEW.service_code = 'book_binding' THEN
    IF NEW.coverage_tier_id IS NOT NULL
       OR NEW.photo_option_id IS NOT NULL
       OR NEW.photo_material IS NOT NULL
       OR NEW.tarpaulin_material_id IS NOT NULL
       OR NEW.tarpaulin_addon_code IS NOT NULL THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Book Binding inventory rules may use only paper-size and Standard-finishing selectors.';
    END IF;

  ELSIF NEW.service_code = 'photo_print' THEN
    IF NEW.paper_size IS NOT NULL
       OR NEW.coverage_tier_id IS NOT NULL
       OR NEW.tarpaulin_material_id IS NOT NULL
       OR NEW.tarpaulin_addon_code IS NOT NULL THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Photo Print inventory rules may use only Photo Print and Standard-finishing selectors.';
    END IF;

  ELSIF NEW.service_code = 'tarpaulin_printing' THEN
    IF NEW.paper_size IS NOT NULL
       OR NEW.coverage_tier_id IS NOT NULL
       OR NEW.photo_option_id IS NOT NULL
       OR NEW.photo_material IS NOT NULL
       OR NEW.finishing_code IS NOT NULL THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Tarpaulin inventory rules may use only Tarpaulin material and add-on selectors.';
    END IF;

  ELSE
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = format(
        'Unsupported inventory usage service %L.',
        NEW.service_code
      );
  END IF;

  IF NEW.coverage_tier_id IS NOT NULL THEN
    SELECT
      coverage_tier.service_code,
      coverage_tier.is_active
    INTO
      coverage_service_code,
      coverage_is_active
    FROM public.coverage_tiers AS coverage_tier
    WHERE coverage_tier.id = NEW.coverage_tier_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION USING
        ERRCODE = '23503',
        MESSAGE = format(
          'Inventory usage rule references unknown coverage tier %s.',
          NEW.coverage_tier_id
        );
    END IF;

    IF coverage_service_code <> NEW.service_code THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'The selected coverage tier does not belong to the inventory rule service.';
    END IF;

    IF NEW.is_active AND NOT coverage_is_active THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'An active inventory usage rule requires an active coverage tier.';
    END IF;
  END IF;

  IF NEW.photo_option_id IS NOT NULL THEN
    SELECT
      photo_option.category::text,
      photo_option.is_orderable,
      photo_option.is_active
    INTO
      photo_option_category,
      photo_option_is_orderable,
      photo_option_is_active
    FROM public.photo_print_options AS photo_option
    WHERE photo_option.id = NEW.photo_option_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION USING
        ERRCODE = '23503',
        MESSAGE = format(
          'Inventory usage rule references unknown Photo Print option %s.',
          NEW.photo_option_id
        );
    END IF;

    IF photo_option_category = 'studio_display_only' THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Photo Studio display-only options cannot participate in inventory usage rules.';
    END IF;

    IF NEW.is_active
       AND (
         NOT photo_option_is_active
         OR NOT photo_option_is_orderable
       ) THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'An active inventory usage rule requires an active orderable Photo Print option.';
    END IF;
  END IF;

  IF NEW.finishing_code IS NOT NULL THEN
    SELECT finishing_option.is_active
    INTO finishing_is_active
    FROM public.finishing_options AS finishing_option
    WHERE finishing_option.code = NEW.finishing_code;

    IF NOT FOUND THEN
      RAISE EXCEPTION USING
        ERRCODE = '23503',
        MESSAGE = format(
          'Inventory usage rule references unknown finishing option %L.',
          NEW.finishing_code
        );
    END IF;

    IF NEW.finishing_code = 'folder' THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'Folder is not tracked as inventory under the approved SwiftPress scope.';
    END IF;

    IF NEW.is_active AND NOT finishing_is_active THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'An active inventory usage rule requires an active finishing option.';
    END IF;
  END IF;

  IF NEW.tarpaulin_material_id IS NOT NULL THEN
    SELECT
      tarpaulin_material.inventory_item_id,
      tarpaulin_material.is_active
    INTO
      material_inventory_item_id,
      material_is_active
    FROM public.tarpaulin_materials AS tarpaulin_material
    WHERE tarpaulin_material.id =
      NEW.tarpaulin_material_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION USING
        ERRCODE = '23503',
        MESSAGE = format(
          'Inventory usage rule references unknown Tarpaulin material %s.',
          NEW.tarpaulin_material_id
        );
    END IF;

    IF material_inventory_item_id IS NOT NULL
       AND material_inventory_item_id <>
         NEW.inventory_item_id THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'The selected Tarpaulin material is linked to a different inventory item.';
    END IF;

    IF NEW.is_active AND NOT material_is_active THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'An active inventory usage rule requires an active Tarpaulin material.';
    END IF;
  END IF;

  IF NEW.tarpaulin_addon_code IS NOT NULL THEN
    SELECT tarpaulin_addon.is_active
    INTO addon_is_active
    FROM public.tarpaulin_addon_options AS tarpaulin_addon
    WHERE tarpaulin_addon.code =
      NEW.tarpaulin_addon_code;

    IF NOT FOUND THEN
      RAISE EXCEPTION USING
        ERRCODE = '23503',
        MESSAGE = format(
          'Inventory usage rule references unknown Tarpaulin add-on %L.',
          NEW.tarpaulin_addon_code
        );
    END IF;

    IF NEW.is_active AND NOT addon_is_active THEN
      RAISE EXCEPTION USING
        ERRCODE = '23514',
        MESSAGE =
          'An active inventory usage rule requires an active Tarpaulin add-on.';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL
ON FUNCTION public.validate_inventory_usage_rule()
FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION public.validate_inventory_usage_rule() IS
  'Validates SwiftPress inventory usage selectors, ownership, and active-parent compatibility without inventing a complete selector truth table.';

CREATE TRIGGER validate_inventory_usage_rule
BEFORE INSERT OR UPDATE
ON public.inventory_usage_rules
FOR EACH ROW
EXECUTE FUNCTION public.validate_inventory_usage_rule();

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.validate_inventory_usage_rule()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;