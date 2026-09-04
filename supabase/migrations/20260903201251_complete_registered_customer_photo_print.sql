BEGIN;

-- Registered-Customer Photo Print vertical. This migration intentionally
-- reuses the existing 40-table application model.

UPDATE public.services
SET maximum_files = 1,
    allowed_extensions = ARRAY['jpg', 'jpeg', 'png'],
    allowed_mime_types = ARRAY['image/jpeg', 'image/png'],
    requires_afa = false,
    queue_lane = 'standard',
    estimate_mode = 'queue_based'
WHERE code = 'photo_print';

INSERT INTO public.photo_print_options (
  code, category, display_name, description, included_quantity,
  default_material, configuration, is_orderable, is_active,
  is_provisional, sort_order
)
VALUES
  ('package_1x1', 'package', '1×1 Photo Package', '7 pieces of 1×1 per complete set', 7, 'matte',
   '{"dimensions":"1 × 1 in","components":[{"size_code":"1x1","display_name":"1×1","quantity":7}],"material_display_name":"Matte Photo Paper","white_background_required":true,"preparation_seconds":420,"per_piece_seconds":45,"add_ons":{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}}'::jsonb, true, true, false, 10),
  ('package_2x2', 'package', '2×2 Photo Package', '4 pieces of 2×2 per complete set', 4, 'matte',
   '{"dimensions":"2 × 2 in","components":[{"size_code":"2x2","display_name":"2×2","quantity":4}],"material_display_name":"Matte Photo Paper","white_background_required":true,"preparation_seconds":420,"per_piece_seconds":45,"add_ons":{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}}'::jsonb, true, true, false, 20),
  ('package_passport', 'package', 'Passport Photo Package', '5 passport photos per complete set', 5, 'matte',
   '{"dimensions":"35 × 45 mm","components":[{"size_code":"passport","display_name":"Passport (35 × 45 mm)","quantity":5}],"material_display_name":"Matte Photo Paper","white_background_required":true,"preparation_seconds":420,"per_piece_seconds":45,"add_ons":{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}}'::jsonb, true, true, false, 30),
  ('package_combination', 'package', 'Combination Package', '2 pieces of 2×2 and 6 pieces of 1×1 per complete set', 8, 'matte',
   '{"dimensions":"Combination","components":[{"size_code":"2x2","display_name":"2×2","quantity":2},{"size_code":"1x1","display_name":"1×1","quantity":6}],"material_display_name":"Matte Photo Paper","white_background_required":true,"preparation_seconds":420,"per_piece_seconds":45,"add_ons":{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}}'::jsonb, true, true, false, 40),
  ('loose_cute', 'loose_print', 'Cute', '2 × 3 in', NULL, NULL, '{"dimensions":"2 × 3 in","per_piece_seconds":45}'::jsonb, true, true, false, 110),
  ('loose_wallet', 'loose_print', 'Wallet', '2.5 × 3.5 in', NULL, NULL, '{"dimensions":"2.5 × 3.5 in","per_piece_seconds":45}'::jsonb, true, true, false, 120),
  ('loose_3r', 'loose_print', '3R', '3.5 × 5 in', NULL, NULL, '{"dimensions":"3.5 × 5 in","per_piece_seconds":45}'::jsonb, true, true, false, 130),
  ('loose_4r', 'loose_print', '4R', '4 × 6 in', NULL, NULL, '{"dimensions":"4 × 6 in","per_piece_seconds":45}'::jsonb, true, true, false, 140),
  ('loose_5r', 'loose_print', '5R', '5 × 7 in', NULL, NULL, '{"dimensions":"5 × 7 in","per_piece_seconds":45}'::jsonb, true, true, false, 150),
  ('loose_8r', 'loose_print', '8R', '8 × 10 in', NULL, NULL, '{"dimensions":"8 × 10 in","per_piece_seconds":45}'::jsonb, true, true, false, 160),
  ('studio_display', 'studio_display_only', 'Photo Studio', 'Display only', NULL, NULL, '{}'::jsonb, false, true, false, 900)
ON CONFLICT (code) DO UPDATE SET
  category = EXCLUDED.category,
  display_name = EXCLUDED.display_name,
  description = EXCLUDED.description,
  included_quantity = EXCLUDED.included_quantity,
  default_material = EXCLUDED.default_material,
  configuration = EXCLUDED.configuration,
  is_orderable = EXCLUDED.is_orderable,
  is_active = EXCLUDED.is_active,
  is_provisional = EXCLUDED.is_provisional,
  sort_order = EXCLUDED.sort_order;

UPDATE public.photo_print_options
SET is_active = false
WHERE category IN ('package', 'loose_print')
  AND code NOT IN (
    'package_1x1', 'package_2x2', 'package_passport', 'package_combination',
    'loose_cute', 'loose_wallet', 'loose_3r', 'loose_4r', 'loose_5r', 'loose_8r'
  );

UPDATE public.photo_print_options
SET is_orderable = false
WHERE category = 'studio_display_only';

UPDATE public.photo_print_rates AS rate_record
SET is_active = false
WHERE rate_record.is_active
  AND EXISTS (
    SELECT 1 FROM public.photo_print_options AS option_record
    WHERE option_record.id = rate_record.photo_option_id
  );

INSERT INTO public.photo_print_rates (photo_option_id, material, amount, is_active, is_provisional)
SELECT option_record.id, configured.material, configured.amount, true, false
FROM (VALUES
  ('package_1x1', NULL::public.photo_material, 30.00::numeric),
  ('package_2x2', NULL::public.photo_material, 50.00::numeric),
  ('package_passport', NULL::public.photo_material, 50.00::numeric),
  ('package_combination', NULL::public.photo_material, 60.00::numeric),
  ('loose_cute', 'glossy'::public.photo_material, 4.00::numeric),
  ('loose_cute', 'matte'::public.photo_material, 5.00::numeric),
  ('loose_wallet', 'glossy'::public.photo_material, 5.00::numeric),
  ('loose_wallet', 'matte'::public.photo_material, 7.00::numeric),
  ('loose_3r', 'glossy'::public.photo_material, 8.00::numeric),
  ('loose_3r', 'matte'::public.photo_material, 10.00::numeric),
  ('loose_4r', 'glossy'::public.photo_material, 10.00::numeric),
  ('loose_4r', 'matte'::public.photo_material, 12.00::numeric),
  ('loose_5r', 'glossy'::public.photo_material, 15.00::numeric),
  ('loose_5r', 'matte'::public.photo_material, 18.00::numeric),
  ('loose_8r', 'glossy'::public.photo_material, 50.00::numeric),
  ('loose_8r', 'matte'::public.photo_material, 70.00::numeric)
) AS configured(option_code, material, amount)
JOIN public.photo_print_options AS option_record ON option_record.code = configured.option_code
WHERE NOT EXISTS (
  SELECT 1 FROM public.photo_print_rates AS existing
  WHERE existing.photo_option_id = option_record.id
    AND existing.material IS NOT DISTINCT FROM configured.material
    AND existing.is_active
);

INSERT INTO public.etc_baselines (
  baseline_code, baseline_type, service_code, queue_lane,
  calculation_mode, calculation_basis, minimum_duration_seconds,
  maximum_duration_seconds, is_provisional
)
SELECT configured.code, configured.kind, 'photo_print', 'standard',
  'queue_based', configured.basis, configured.seconds, configured.seconds, false
FROM (VALUES
  ('photo_print_package_preparation', 'service_setup'::public.etc_baseline_type, 'per_order', 420),
  ('photo_print_per_piece', 'service_per_page'::public.etc_baseline_type, 'per_piece', 45)
) AS configured(code, kind, basis, seconds)
WHERE NOT EXISTS (
  SELECT 1 FROM public.etc_baselines AS existing
  WHERE existing.baseline_code = configured.code AND existing.is_active
);

INSERT INTO public.inventory_items (
  code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold, is_provisional
)
VALUES
  ('a4_matte_photo_paper', 'A4 Matte Photo Paper', 'photo_paper', 'sheet', NULL, 1, 1, true),
  ('a4_glossy_photo_paper', 'A4 Glossy Photo Paper', 'photo_paper', 'sheet', NULL, 1, 1, true)
ON CONFLICT (code) DO UPDATE SET
  display_name = EXCLUDED.display_name,
  is_active = true,
  is_provisional = true;

UPDATE public.inventory_usage_rules
SET is_active = false
WHERE service_code = 'photo_print'
  AND is_active;

INSERT INTO public.inventory_usage_rules (
  service_code, inventory_item_id, photo_option_id, photo_material,
  consumption_basis, quantity_per_unit, formula_parameters,
  is_active, is_provisional
)
SELECT 'photo_print', inventory_record.id, option_record.id,
  configured.material, configured.basis, configured.coefficient,
  pg_catalog.jsonb_build_object(
    'policy', 'provisional_a4_sheet_equivalent',
    'a4_dimensions_mm', pg_catalog.jsonb_build_array(210, 297),
    'selector_unit', configured.selector_unit,
    'coefficient_source', 'approved_photo_vertical_2026_09',
    'confirmed_shop_stock_usage', false
  ), true, true
FROM (VALUES
  ('package_1x1', 'a4_matte_photo_paper', NULL::public.photo_material, 'per_package'::public.inventory_consumption_basis, 0.0796::numeric, 'complete_set'),
  ('package_2x2', 'a4_matte_photo_paper', NULL::public.photo_material, 'per_package'::public.inventory_consumption_basis, 0.2000::numeric, 'complete_set'),
  ('package_passport', 'a4_matte_photo_paper', NULL::public.photo_material, 'per_package'::public.inventory_consumption_basis, 0.1389::numeric, 'complete_set'),
  ('package_combination', 'a4_matte_photo_paper', NULL::public.photo_material, 'per_package'::public.inventory_consumption_basis, 0.1682::numeric, 'complete_set'),
  ('loose_cute', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.0834::numeric, 'physical_piece'),
  ('loose_cute', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.0834::numeric, 'physical_piece'),
  ('loose_wallet', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.1112::numeric, 'physical_piece'),
  ('loose_wallet', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.1112::numeric, 'physical_piece'),
  ('loose_3r', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.2500::numeric, 'physical_piece'),
  ('loose_3r', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.2500::numeric, 'physical_piece'),
  ('loose_4r', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.5000::numeric, 'physical_piece'),
  ('loose_4r', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.5000::numeric, 'physical_piece'),
  ('loose_5r', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.5000::numeric, 'physical_piece'),
  ('loose_5r', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 0.5000::numeric, 'physical_piece'),
  ('loose_8r', 'a4_glossy_photo_paper', 'glossy'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 1.0000::numeric, 'physical_piece'),
  ('loose_8r', 'a4_matte_photo_paper', 'matte'::public.photo_material, 'per_printed_piece'::public.inventory_consumption_basis, 1.0000::numeric, 'physical_piece')
) AS configured(option_code, item_code, material, basis, coefficient, selector_unit)
JOIN public.photo_print_options AS option_record ON option_record.code = configured.option_code
JOIN public.inventory_items AS inventory_record ON inventory_record.code = configured.item_code
ON CONFLICT DO NOTHING;

CREATE OR REPLACE FUNCTION public.validate_photo_option_configuration()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_component jsonb;
  v_component_total integer := 0;
  v_expected record;
BEGIN
  IF pg_catalog.jsonb_typeof(NEW.configuration) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Photo Print option configuration must be a JSON object' USING ERRCODE = '23514';
  END IF;

  IF NEW.category = 'package' AND (
    NEW.code IN ('package_1x1','package_2x2','package_passport','package_combination')
    OR NEW.configuration <> '{}'::jsonb
  ) THEN
    IF pg_catalog.jsonb_typeof(NEW.configuration->'components') IS DISTINCT FROM 'array'
       OR pg_catalog.jsonb_array_length(NEW.configuration->'components') = 0 THEN
      RAISE EXCEPTION 'Photo Package configuration requires components' USING ERRCODE = '23514';
    END IF;
    FOR v_component IN SELECT value FROM pg_catalog.jsonb_array_elements(NEW.configuration->'components') LOOP
      IF pg_catalog.jsonb_typeof(v_component) IS DISTINCT FROM 'object'
         OR NOT (v_component ? 'size_code' AND v_component ? 'quantity')
         OR v_component->>'size_code' !~ '^[a-z0-9]+$'
         OR v_component->>'quantity' !~ '^[1-9][0-9]*$' THEN
        RAISE EXCEPTION 'Photo Package component configuration is invalid' USING ERRCODE = '23514';
      END IF;
      v_component_total := v_component_total + (v_component->>'quantity')::integer;
    END LOOP;
    IF v_component_total IS DISTINCT FROM NEW.included_quantity THEN
      RAISE EXCEPTION 'Photo Package components must match included quantity' USING ERRCODE = '23514';
    END IF;
  END IF;

  SELECT * INTO v_expected FROM (VALUES
    ('package_1x1', 'package', 7, 'matte', 420, 45),
    ('package_2x2', 'package', 4, 'matte', 420, 45),
    ('package_passport', 'package', 5, 'matte', 420, 45),
    ('package_combination', 'package', 8, 'matte', 420, 45),
    ('loose_cute', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_wallet', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_3r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_4r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_5r', 'loose_print', NULL, NULL, NULL, 45),
    ('loose_8r', 'loose_print', NULL, NULL, NULL, 45),
    ('studio_display', 'studio_display_only', NULL, NULL, NULL, NULL)
  ) AS expected(code, category, included_quantity, material, preparation_seconds, per_piece_seconds)
  WHERE expected.code = NEW.code;

  IF FOUND THEN
    IF NEW.category::text IS DISTINCT FROM v_expected.category
       OR NEW.included_quantity IS DISTINCT FROM v_expected.included_quantity
       OR NEW.default_material::text IS DISTINCT FROM v_expected.material
       OR (NEW.code = 'studio_display' AND NEW.is_orderable)
       OR (NEW.code = 'studio_display' AND NEW.configuration IS DISTINCT FROM '{}'::jsonb)
       OR (NEW.code <> 'studio_display' AND (NOT NEW.is_orderable OR NOT NEW.is_active))
       OR (v_expected.preparation_seconds IS NOT NULL AND NEW.configuration->>'preparation_seconds' IS DISTINCT FROM v_expected.preparation_seconds::text)
       OR (v_expected.per_piece_seconds IS NOT NULL AND NEW.configuration->>'per_piece_seconds' IS DISTINCT FROM v_expected.per_piece_seconds::text)
       OR NEW.configuration->>'dimensions' IS DISTINCT FROM (CASE NEW.code
         WHEN 'package_1x1' THEN '1 × 1 in' WHEN 'package_2x2' THEN '2 × 2 in'
         WHEN 'package_passport' THEN '35 × 45 mm' WHEN 'package_combination' THEN 'Combination'
         WHEN 'loose_cute' THEN '2 × 3 in' WHEN 'loose_wallet' THEN '2.5 × 3.5 in'
         WHEN 'loose_3r' THEN '3.5 × 5 in' WHEN 'loose_4r' THEN '4 × 6 in'
         WHEN 'loose_5r' THEN '5 × 7 in' WHEN 'loose_8r' THEN '8 × 10 in'
         ELSE NULL END)
       OR (NEW.category = 'loose_print' AND NEW.configuration IS DISTINCT FROM pg_catalog.jsonb_build_object(
         'dimensions', CASE NEW.code
           WHEN 'loose_cute' THEN '2 × 3 in' WHEN 'loose_wallet' THEN '2.5 × 3.5 in'
           WHEN 'loose_3r' THEN '3.5 × 5 in' WHEN 'loose_4r' THEN '4 × 6 in'
           WHEN 'loose_5r' THEN '5 × 7 in' WHEN 'loose_8r' THEN '8 × 10 in' END,
         'per_piece_seconds', 45))
       OR (NEW.category = 'package' AND (
         (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(NEW.configuration)) <> 7
         OR NEW.configuration->'add_ons' IS DISTINCT FROM '{"with_name":{"display_name":"With Name","amount":10.00,"etc_seconds":240},"formal_attire":{"display_name":"Formal Attire","amount":20.00,"etc_seconds":240},"toga":{"display_name":"Toga","amount":70.00,"etc_seconds":240}}'::jsonb
         OR
         NEW.configuration->'components' IS DISTINCT FROM (CASE NEW.code
           WHEN 'package_1x1' THEN '[{"size_code":"1x1","display_name":"1×1","quantity":7}]'::jsonb
           WHEN 'package_2x2' THEN '[{"size_code":"2x2","display_name":"2×2","quantity":4}]'::jsonb
           WHEN 'package_passport' THEN '[{"size_code":"passport","display_name":"Passport (35 × 45 mm)","quantity":5}]'::jsonb
           WHEN 'package_combination' THEN '[{"size_code":"2x2","display_name":"2×2","quantity":2},{"size_code":"1x1","display_name":"1×1","quantity":6}]'::jsonb
         END)
         OR
         NEW.configuration->>'white_background_required' IS DISTINCT FROM 'true'
         OR NEW.configuration->>'material_display_name' IS DISTINCT FROM 'Matte Photo Paper'
         OR pg_catalog.jsonb_typeof(NEW.configuration->'add_ons') IS DISTINCT FROM 'object'
         OR NEW.configuration->'add_ons'->'with_name'->>'amount' IS DISTINCT FROM '10.00'
         OR NEW.configuration->'add_ons'->'formal_attire'->>'amount' IS DISTINCT FROM '20.00'
         OR NEW.configuration->'add_ons'->'toga'->>'amount' IS DISTINCT FROM '70.00'
         OR NEW.configuration->'add_ons'->'with_name'->>'etc_seconds' IS DISTINCT FROM '240'
         OR NEW.configuration->'add_ons'->'formal_attire'->>'etc_seconds' IS DISTINCT FROM '240'
         OR NEW.configuration->'add_ons'->'toga'->>'etc_seconds' IS DISTINCT FROM '240'
       )) THEN
      RAISE EXCEPTION 'Protected Photo Print option configuration is invalid' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.validate_photo_option_configuration() FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS validate_photo_option_configuration ON public.photo_print_options;
CREATE TRIGGER validate_photo_option_configuration
BEFORE INSERT OR UPDATE ON public.photo_print_options
FOR EACH ROW EXECUTE FUNCTION public.validate_photo_option_configuration();

GRANT USAGE ON TYPE public.photo_material, public.photo_option_category TO swiftpress_customer_configuration_owner, swiftpress_registered_order_owner;
GRANT SELECT ON public.photo_print_options, public.photo_print_rates TO swiftpress_customer_configuration_owner, swiftpress_registered_order_owner;
GRANT SELECT (photo_option_id, photo_material, calculation_snapshot) ON public.order_submissions TO swiftpress_customer_configuration_owner;
GRANT UPDATE (photo_option_id, photo_material, calculation_snapshot, subtotal_amount, finishing_amount, addon_amount, total_amount) ON public.order_submissions TO swiftpress_customer_configuration_owner;
GRANT SELECT (mime_type, extension, sha256_hex, original_bucket, original_object_path) ON public.order_files TO swiftpress_customer_configuration_owner, swiftpress_registered_order_owner;

CREATE POLICY file_analyses_photo_registered_owner_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  service_code = 'photo_print'
  AND (
    public.swiftpress_is_service_role_request()
    OR EXISTS (
      SELECT 1
      FROM public.order_files AS file_record
      JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
      WHERE file_record.id = file_analyses.file_id
        AND submission_record.customer_id = public.current_profile_id()
        AND submission_record.order_type = 'registered'
        AND submission_record.service_code = 'photo_print'
        AND public.current_user_role() = 'customer'
    )
  )
);

CREATE POLICY order_submissions_photo_configuration_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_customer_configuration_owner
USING (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL AND service_code = 'photo_print'
  AND status = 'draft' AND configuration_locked_at IS NULL);
CREATE POLICY order_submissions_photo_configuration_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_customer_configuration_owner
USING (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL AND service_code = 'photo_print'
  AND status = 'draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL)
WITH CHECK (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL AND service_code = 'photo_print'
  AND status = 'draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL);
CREATE POLICY order_files_photo_configuration_owner_select
ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner
USING (storage_scope = 'registered' AND deleted_at IS NULL AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = order_files.submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.service_code = 'photo_print'
    AND public.current_user_role() = 'customer'));

CREATE POLICY order_submissions_photo_registered_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (service_code = 'photo_print' AND (
  (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id() AND order_type = 'registered')
  OR public.can_access_branch(branch_id) OR public.swiftpress_is_service_role_request()));
CREATE POLICY order_submissions_photo_registered_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
USING (service_code = 'photo_print' AND (
  (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id() AND order_type = 'registered')
  OR public.swiftpress_is_service_role_request()))
WITH CHECK (service_code = 'photo_print' AND (
  (public.current_user_role() = 'customer' AND customer_id = public.current_profile_id() AND order_type = 'registered')
  OR public.swiftpress_is_service_role_request()));
CREATE POLICY order_files_photo_registered_owner_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (storage_scope = 'registered' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = order_files.submission_id
    AND submission_record.service_code = 'photo_print'
    AND ((submission_record.customer_id = public.current_profile_id() AND public.current_user_role() = 'customer')
      OR public.can_access_branch(submission_record.branch_id)
      OR public.swiftpress_is_service_role_request())));
CREATE POLICY order_files_photo_registered_owner_update
ON public.order_files FOR UPDATE TO swiftpress_registered_order_owner
USING (storage_scope = 'registered' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = order_files.submission_id
    AND submission_record.service_code = 'photo_print'
    AND public.swiftpress_is_service_role_request()))
WITH CHECK (storage_scope = 'registered' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = order_files.submission_id
    AND submission_record.service_code = 'photo_print'
    AND public.swiftpress_is_service_role_request()));
CREATE POLICY submission_cost_items_photo_registered_owner_select
ON public.submission_cost_items FOR SELECT TO swiftpress_registered_order_owner
USING (service_code = 'photo_print' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_cost_items.submission_id
    AND ((submission_record.customer_id = public.current_profile_id() AND public.current_user_role() = 'customer')
      OR public.can_access_branch(submission_record.branch_id)
      OR public.swiftpress_is_service_role_request())));
CREATE POLICY submission_cost_items_photo_registered_owner_insert
ON public.submission_cost_items FOR INSERT TO swiftpress_registered_order_owner
WITH CHECK (service_code = 'photo_print' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_cost_items.submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.status = 'draft' AND submission_record.configuration_locked_at IS NULL
    AND public.current_user_role() = 'customer'));
CREATE POLICY submission_cost_items_photo_registered_owner_delete
ON public.submission_cost_items FOR DELETE TO swiftpress_registered_order_owner
USING (service_code = 'photo_print' AND EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_cost_items.submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.status = 'draft' AND submission_record.configuration_locked_at IS NULL
    AND public.current_user_role() = 'customer'));

GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_customer_configuration_owner;

CREATE FUNCTION public.get_registered_customer_photo_print_configuration(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'selected_option_code', option_record.code,
    'selected_material', submission_record.photo_material,
    'quantity', submission_record.quantity,
    'selected_add_ons', COALESCE(submission_record.calculation_snapshot->'draft_photo_configuration'->'selected_add_ons', '[]'::jsonb),
    'name_to_display', submission_record.calculation_snapshot->'draft_photo_configuration'->>'name_to_display',
    'options', (SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'code', option_catalog.code, 'category', option_catalog.category,
      'display_name', option_catalog.display_name, 'description', option_catalog.description,
      'included_quantity', option_catalog.included_quantity,
      'default_material', option_catalog.default_material,
      'configuration', option_catalog.configuration,
      'rates', COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'material', rate_record.material, 'amount', rate_record.amount
      ) ORDER BY rate_record.material NULLS FIRST) FROM public.photo_print_rates AS rate_record
      WHERE rate_record.photo_option_id = option_catalog.id AND rate_record.is_active), '[]'::jsonb)
    ) ORDER BY option_catalog.sort_order) FROM public.photo_print_options AS option_catalog
    WHERE option_catalog.is_active AND option_catalog.is_orderable
      AND option_catalog.category IN ('package', 'loose_print')),
    'file', (SELECT pg_catalog.jsonb_build_object(
      'id', file_record.id, 'original_file_name', file_record.original_file_name,
      'mime_type', file_record.mime_type, 'validation_status', file_record.validation_status
    ) FROM public.order_files AS file_record WHERE file_record.submission_id = submission_record.id
      AND file_record.deleted_at IS NULL ORDER BY file_record.file_sequence LIMIT 1)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  LEFT JOIN public.photo_print_options AS option_record ON option_record.id = submission_record.photo_option_id
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered'
    AND submission_record.service_code = 'photo_print'
    AND submission_record.status = 'draft'
    AND submission_record.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE = 'P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.set_registered_customer_photo_print_configuration(
  p_submission_id uuid, p_mode text, p_option_code text,
  p_material public.photo_material, p_quantity integer,
  p_add_ons jsonb, p_name_to_display text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_option public.photo_print_options%ROWTYPE; v_add_on text; v_add_on_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  IF p_mode NOT IN ('package', 'loose_print') OR p_quantity IS NULL OR p_quantity < 1
     OR p_add_ons IS NULL OR pg_catalog.jsonb_typeof(p_add_ons) <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration is invalid' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_option FROM public.photo_print_options
  WHERE code = p_option_code AND category::text = p_mode AND is_active AND is_orderable;
  IF NOT FOUND THEN RAISE EXCEPTION 'The selected Photo Print option is unavailable' USING ERRCODE = '22023'; END IF;

  SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT value)
  INTO v_add_on_count, v_distinct_count FROM pg_catalog.jsonb_array_elements_text(p_add_ons);
  IF v_add_on_count <> v_distinct_count OR EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_array_elements_text(p_add_ons) AS selected(value)
    WHERE selected.value NOT IN ('with_name', 'formal_attire', 'toga')) THEN
    RAISE EXCEPTION 'Photo Package add-on selection is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_add_ons ? 'formal_attire' AND p_add_ons ? 'toga' THEN
    RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE = '22023';
  END IF;
  IF p_mode = 'package' THEN
    IF p_material IS NOT NULL OR v_option.default_material <> 'matte' THEN
      RAISE EXCEPTION 'Photo Packages use Matte Photo Paper' USING ERRCODE = '22023';
    END IF;
    FOR v_add_on IN SELECT value FROM pg_catalog.jsonb_array_elements_text(p_add_ons) LOOP
      IF NOT (v_option.configuration->'add_ons' ? v_add_on) THEN
        RAISE EXCEPTION 'Photo Package add-on is unavailable' USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF p_add_ons ? 'with_name' AND (p_name_to_display IS NULL OR pg_catalog.btrim(p_name_to_display) = '') THEN
      RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE = '22023';
    END IF;
    IF NOT (p_add_ons ? 'with_name') AND p_name_to_display IS NOT NULL THEN
      RAISE EXCEPTION 'Name to Display requires the With Name add-on' USING ERRCODE = '22023';
    END IF;
  ELSE
    IF p_material IS NULL OR v_add_on_count <> 0 OR p_name_to_display IS NOT NULL THEN
      RAISE EXCEPTION 'Loose Photo Print requires one material and no Package add-ons' USING ERRCODE = '22023';
    END IF;
  END IF;
  IF p_name_to_display IS NOT NULL AND pg_catalog.length(p_name_to_display) > 120 THEN
    RAISE EXCEPTION 'Name to Display is too long' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.service_code = 'photo_print'
    AND submission_record.order_type = 'registered' AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE = 'P0002'; END IF;
  IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id = p_submission_id
      AND deleted_at IS NULL AND validation_status = 'valid') <> 1 THEN
    RAISE EXCEPTION 'One valid customer photo is required' USING ERRCODE = '55000';
  END IF;
  UPDATE public.order_submissions SET
    photo_option_id = v_option.id,
    photo_material = CASE WHEN p_mode = 'loose_print' THEN p_material ELSE NULL END,
    quantity = p_quantity,
    paper_size = NULL,
    book_title_line_count = 0,
    book_name_count = 0,
    subtotal_amount = 0,
    finishing_amount = 0,
    addon_amount = 0,
    total_amount = 0,
    calculation_snapshot = pg_catalog.jsonb_build_object('draft_photo_configuration', pg_catalog.jsonb_build_object(
      'mode', p_mode, 'option_code', p_option_code,
      'material', CASE WHEN p_mode = 'loose_print' THEN p_material::text ELSE 'matte' END,
      'quantity', p_quantity, 'selected_add_ons', p_add_ons,
      'name_to_display', p_name_to_display
    ))
  WHERE id = p_submission_id;
  RETURN public.get_registered_customer_photo_print_configuration(p_submission_id);
END;$function$;

REVOKE ALL ON FUNCTION public.get_registered_customer_photo_print_configuration(uuid),
  public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_photo_print_configuration(uuid),
  public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text)
TO authenticated;

RESET ROLE;
ALTER FUNCTION public.get_registered_customer_photo_print_configuration(uuid) OWNER TO swiftpress_customer_configuration_owner;
ALTER FUNCTION public.set_registered_customer_photo_print_configuration(uuid,text,text,public.photo_material,integer,jsonb,text) OWNER TO swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_registered_customer_photo_print_cost_preview(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Photo preview requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id, 'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object('id', branch_record.id, 'name', branch_record.name, 'address', branch_record.address),
    'service', pg_catalog.jsonb_build_object('code', service_record.code, 'display_name', service_record.display_name),
    'photo_configuration', submission_record.calculation_snapshot->'photo_configuration',
    'files', COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', file_record.id, 'file_sequence', file_record.file_sequence,
      'original_file_name', file_record.original_file_name, 'mime_type', file_record.mime_type
    ) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id AND file_record.deleted_at IS NULL), '[]'::jsonb),
    'cost_items', COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', item.id, 'item_type', item.item_type, 'description', item.description,
      'quantity', item.quantity, 'unit_amount', item.unit_amount,
      'line_amount', item.line_amount, 'metadata', item.metadata
    ) ORDER BY item.id) FROM public.submission_cost_items AS item
      WHERE item.submission_id = submission_record.id), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'addon_amount', submission_record.addon_amount,
    'total_amount', submission_record.total_amount,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered' AND submission_record.service_code = 'photo_print'
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'photo_configuration') = 'object';
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo preview is unavailable' USING ERRCODE = 'P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.calculate_registered_customer_photo_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_option public.photo_print_options%ROWTYPE;
  v_rate public.photo_print_rates%ROWTYPE;
  v_draft jsonb; v_add_on text; v_add_on_amount numeric(12,2); v_addon_total numeric(12,2) := 0;
  v_add_on_seconds integer := 0;
  v_physical_pieces integer; v_etc_seconds integer; v_add_on_count integer;
  v_components jsonb; v_file jsonb; v_inventory_usage jsonb; v_rate_material public.photo_material;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Photo costing requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_submission FROM public.order_submissions
  WHERE id = p_submission_id AND customer_id = public.current_profile_id()
    AND order_type = 'registered' AND service_code = 'photo_print'
    AND status = 'draft' AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE = 'P0002'; END IF;
  v_draft := v_submission.calculation_snapshot->'draft_photo_configuration';
  IF pg_catalog.jsonb_typeof(v_draft) <> 'object' OR v_draft->>'quantity' IS DISTINCT FROM v_submission.quantity::text THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration is incomplete' USING ERRCODE = '55000';
  END IF;
  SELECT * INTO v_option FROM public.photo_print_options
  WHERE id = v_submission.photo_option_id AND code = v_draft->>'option_code'
    AND category::text = v_draft->>'mode' AND is_active AND is_orderable;
  IF NOT FOUND OR v_option.category = 'studio_display_only' THEN
    RAISE EXCEPTION 'SwiftPress Photo option is unavailable' USING ERRCODE = '55000';
  END IF;
  IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id = p_submission_id
      AND deleted_at IS NULL AND validation_status = 'valid'
      AND mime_type IN ('image/jpeg','image/png') AND extension IN ('jpg','jpeg','png')) <> 1
     OR EXISTS (SELECT 1 FROM public.file_analyses AS analysis_record
       JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
       WHERE file_record.submission_id = p_submission_id) THEN
    RAISE EXCEPTION 'Exactly one validated Photo image without AFA is required' USING ERRCODE = '55000';
  END IF;
  v_rate_material := CASE WHEN v_option.category = 'loose_print' THEN v_submission.photo_material ELSE NULL END;
  IF (v_option.category = 'package' AND (v_submission.photo_material IS NOT NULL OR v_option.default_material <> 'matte'))
     OR (v_option.category = 'loose_print' AND v_submission.photo_material IS NULL) THEN
    RAISE EXCEPTION 'SwiftPress Photo material selection is invalid' USING ERRCODE = '55000';
  END IF;
  SELECT * INTO v_rate FROM public.photo_print_rates
  WHERE photo_option_id = v_option.id AND material IS NOT DISTINCT FROM v_rate_material AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo rate is unavailable' USING ERRCODE = '55000'; END IF;
  IF pg_catalog.jsonb_typeof(v_draft->'selected_add_ons') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE = '55000';
  END IF;
  SELECT pg_catalog.jsonb_array_length(v_draft->'selected_add_ons') INTO v_add_on_count;
  IF v_draft->'selected_add_ons' ? 'formal_attire' AND v_draft->'selected_add_ons' ? 'toga' THEN
    RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE = '22023';
  END IF;
  IF v_option.category = 'loose_print' AND v_add_on_count <> 0 THEN
    RAISE EXCEPTION 'Loose Photo Print cannot use Package add-ons' USING ERRCODE = '55000';
  END IF;
  IF v_draft->'selected_add_ons' ? 'with_name'
     AND (v_draft->>'name_to_display' IS NULL OR pg_catalog.btrim(v_draft->>'name_to_display') = '') THEN
    RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE = '22023';
  END IF;
  DELETE FROM public.submission_cost_items WHERE submission_id = p_submission_id;
  INSERT INTO public.submission_cost_items (
    submission_id, item_type, service_code, photo_print_rate_id,
    description, quantity, unit_amount, is_provisional_snapshot, metadata
  ) VALUES (
    p_submission_id,
    (CASE WHEN v_option.category = 'package' THEN 'photo_package' ELSE 'photo_loose_print' END)::public.cost_item_type,
    'photo_print', v_rate.id,
    CASE WHEN v_option.category = 'package' THEN v_option.display_name || ' base' ELSE v_option.display_name || ' - ' ||
      CASE v_submission.photo_material WHEN 'glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END END,
    v_submission.quantity, v_rate.amount, v_rate.is_provisional,
    pg_catalog.jsonb_build_object('charge_basis', CASE WHEN v_option.category = 'package' THEN 'complete_set' ELSE 'physical_piece' END)
  );
  FOR v_add_on IN SELECT value FROM pg_catalog.jsonb_array_elements_text(v_draft->'selected_add_ons') LOOP
    IF v_add_on NOT IN ('with_name','formal_attire','toga') OR NOT (v_option.configuration->'add_ons' ? v_add_on) THEN
      RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE = '55000';
    END IF;
    v_add_on_amount := (v_option.configuration->'add_ons'->v_add_on->>'amount')::numeric;
    v_addon_total := v_addon_total + v_add_on_amount;
    v_add_on_seconds := v_add_on_seconds + (v_option.configuration->'add_ons'->v_add_on->>'etc_seconds')::integer;
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, photo_print_rate_id,
      description, quantity, unit_amount, is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'photo_package', 'photo_print', v_rate.id,
      v_option.configuration->'add_ons'->v_add_on->>'display_name', 1, v_add_on_amount,
      false, pg_catalog.jsonb_build_object('charge_basis','once_per_order','add_on_code',v_add_on)
    );
  END LOOP;
  v_physical_pieces := CASE WHEN v_option.category = 'package'
    THEN v_option.included_quantity * v_submission.quantity ELSE v_submission.quantity END;
  v_components := CASE WHEN v_option.category = 'package' THEN (
    SELECT pg_catalog.jsonb_agg(component.value || pg_catalog.jsonb_build_object(
      'total_quantity', (component.value->>'quantity')::integer * v_submission.quantity
    )) FROM pg_catalog.jsonb_array_elements(v_option.configuration->'components') AS component(value)
  ) ELSE '[]'::jsonb END;
  IF (SELECT pg_catalog.count(*)
      FROM public.inventory_usage_rules AS usage_record
      JOIN public.inventory_items AS inventory_record ON inventory_record.id = usage_record.inventory_item_id
      WHERE usage_record.service_code = 'photo_print'
        AND usage_record.photo_option_id = v_option.id
        AND usage_record.photo_material IS NOT DISTINCT FROM v_rate_material
        AND usage_record.is_active AND inventory_record.is_active) <> 1 THEN
    RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE = '55000';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'usage_rule_id', usage_record.id,
    'inventory_item_id', inventory_record.id,
    'inventory_item_code', inventory_record.code,
    'consumption_basis', usage_record.consumption_basis,
    'quantity_per_unit', usage_record.quantity_per_unit,
    'is_provisional', usage_record.is_provisional,
    'formula_parameters', usage_record.formula_parameters
  ) INTO v_inventory_usage
  FROM public.inventory_usage_rules AS usage_record
  JOIN public.inventory_items AS inventory_record ON inventory_record.id = usage_record.inventory_item_id
  WHERE usage_record.service_code = 'photo_print'
    AND usage_record.photo_option_id = v_option.id
    AND usage_record.photo_material IS NOT DISTINCT FROM v_rate_material
    AND usage_record.is_active AND inventory_record.is_active;
  IF v_inventory_usage IS NULL OR v_inventory_usage->>'is_provisional' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE = '55000';
  END IF;
  v_etc_seconds := CASE WHEN v_option.category = 'package'
    THEN (v_option.configuration->>'preparation_seconds')::integer
      + v_add_on_seconds
      + v_physical_pieces * (v_option.configuration->>'per_piece_seconds')::integer
    ELSE v_physical_pieces * (v_option.configuration->>'per_piece_seconds')::integer END;
  SELECT pg_catalog.jsonb_build_object(
    'id', file_record.id, 'original_file_name', file_record.original_file_name,
    'mime_type', file_record.mime_type, 'extension', file_record.extension,
    'sha256_hex', file_record.sha256_hex
  ) INTO v_file FROM public.order_files AS file_record
  WHERE file_record.submission_id = p_submission_id AND file_record.deleted_at IS NULL;
  UPDATE public.order_submissions SET
    subtotal_amount = v_rate.amount * quantity,
    finishing_amount = 0,
    addon_amount = v_addon_total,
    total_amount = v_rate.amount * quantity + v_addon_total,
    total_pages = NULL,
    uses_provisional_configuration = true,
    calculation_snapshot = pg_catalog.jsonb_build_object(
      'version', 1, 'service_code', 'photo_print', 'branch_id', branch_id,
      'draft_photo_configuration', v_draft,
      'photo_configuration', pg_catalog.jsonb_build_object(
        'mode', v_option.category, 'option_id', v_option.id, 'option_code', v_option.code,
        'option_name', v_option.display_name, 'dimensions', v_option.configuration->>'dimensions',
        'sets_or_pieces', quantity, 'quantity_label', CASE WHEN v_option.category = 'package' THEN 'Sets' ELSE 'Pieces' END,
        'included_quantity_per_set', v_option.included_quantity,
        'components', v_components, 'total_physical_pieces', v_physical_pieces,
        'material', CASE WHEN v_option.category = 'package' THEN 'matte' ELSE photo_material::text END,
        'material_display_name', CASE WHEN v_option.category = 'package' THEN 'Matte Photo Paper' WHEN photo_material = 'glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END,
        'white_background_required', v_option.category = 'package',
        'selected_add_ons', v_draft->'selected_add_ons',
        'name_to_display', v_draft->>'name_to_display',
        'base_rate_id', v_rate.id, 'base_unit_amount', v_rate.amount,
        'preparation_seconds', CASE WHEN v_option.category = 'package' THEN (v_option.configuration->>'preparation_seconds')::integer ELSE 0 END,
        'add_on_seconds', v_add_on_seconds,
        'per_piece_seconds', (v_option.configuration->>'per_piece_seconds')::integer,
        'etc_seconds', v_etc_seconds
      ),
      'file', v_file,
      'inventory_usage', v_inventory_usage,
      'subtotal_amount', v_rate.amount * quantity,
      'addon_amount', v_addon_total,
      'total_amount', v_rate.amount * quantity + v_addon_total
    )
  WHERE id = p_submission_id;
  RETURN public.get_registered_customer_photo_print_cost_preview(p_submission_id);
END;$function$;

CREATE FUNCTION public.proceed_registered_customer_photo_print_submission(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_submission public.order_submissions%ROWTYPE; v_items numeric(12,2);
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_submission FROM public.order_submissions
  WHERE id = p_submission_id AND customer_id = public.current_profile_id()
    AND service_code = 'photo_print' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE = 'P0002'; END IF;
  IF v_submission.status = 'payment_pending' AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_photo_print_cost_preview(p_submission_id);
  END IF;
  PERFORM public.calculate_registered_customer_photo_print_cost(p_submission_id);
  SELECT * INTO v_submission FROM public.order_submissions WHERE id = p_submission_id FOR UPDATE;
  SELECT pg_catalog.sum(line_amount) INTO v_items FROM public.submission_cost_items
  WHERE submission_id = p_submission_id AND service_code = 'photo_print';
  IF v_submission.status <> 'draft' OR v_submission.configuration_locked_at IS NOT NULL
     OR v_submission.total_amount <= 0 OR v_items IS DISTINCT FROM v_submission.total_amount
     OR pg_catalog.jsonb_typeof(v_submission.calculation_snapshot->'photo_configuration') <> 'object' THEN
    RAISE EXCEPTION 'SwiftPress Photo submission is not eligible to Proceed' USING ERRCODE = '55000';
  END IF;
  UPDATE public.order_submissions SET status = 'payment_pending',
    configuration_locked_at = pg_catalog.clock_timestamp(),
    calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
      'locked_at', pg_catalog.clock_timestamp(), 'locked_total_amount', total_amount)
  WHERE id = p_submission_id AND status = 'draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission changed concurrently' USING ERRCODE = '40001'; END IF;
  RETURN public.get_registered_customer_photo_print_cost_preview(p_submission_id);
END;$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_review_service(p_submission_id uuid)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_service_code text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress review requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  SELECT service_code INTO v_service_code FROM public.order_submissions
  WHERE id = p_submission_id AND customer_id = public.current_profile_id()
    AND order_type = 'registered' AND guest_session_id IS NULL
    AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND status IN ('draft','payment_pending') AND branch_locked_at IS NOT NULL;
  IF v_service_code IS NULL THEN RAISE EXCEPTION 'SwiftPress review is unavailable' USING ERRCODE = 'P0002'; END IF;
  RETURN v_service_code;
END;$function$;

CREATE OR REPLACE FUNCTION public.get_or_create_registered_customer_paymongo_payment(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog SET statement_timeout = '60s' AS $function$
DECLARE v_customer_id uuid; v_submission public.order_submissions%ROWTYPE; v_payment public.payments%ROWTYPE; v_service_name text;
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer_id AND guest_session_id IS NULL AND order_type='registered' AND service_code IN('book_binding','bw_print','colored_print','photo_print');
  IF NOT FOUND OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<=0 THEN RAISE EXCEPTION 'SwiftPress submission is not eligible for payment' USING ERRCODE='55000'; END IF;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code AND is_active;
  SELECT * INTO v_payment FROM public.payments WHERE submission_id=p_submission_id AND method='gcash_online' AND status='pending' ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN INSERT INTO public.payments(submission_id,branch_id,method,amount,provider,idempotency_key,metadata) VALUES(p_submission_id,v_submission.branch_id,'gcash_online',v_submission.total_amount,'paymongo','paymongo-checkout:'||p_submission_id::text||':'||pg_catalog.gen_random_uuid()::text,pg_catalog.jsonb_build_object('provider_api_version','v2')) RETURNING * INTO v_payment;
  ELSIF v_payment.amount<>v_submission.total_amount OR v_payment.branch_id<>v_submission.branch_id OR v_payment.provider<>'paymongo' THEN RAISE EXCEPTION 'SwiftPress pending payment is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'submission_id',v_payment.submission_id,'service_code',v_submission.service_code,'service_display_name',v_service_name,'amount',v_payment.amount,'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,'checkout_url',v_payment.metadata->>'checkout_url');
END;$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'submission_status',s.status,'total_amount',s.total_amount,'payment_id',p.id,'payment_status',p.status,'provider_reference',p.provider_reference,'order_id',o.id,'order_reference',o.order_reference,'order_status',o.status) INTO v_result FROM public.order_submissions AS s LEFT JOIN LATERAL(SELECT * FROM public.payments WHERE submission_id=s.id ORDER BY created_at DESC LIMIT 1) AS p ON true LEFT JOIN public.orders AS o ON o.id=p.order_id WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.service_code IN('book_binding','bw_print','colored_print','photo_print') AND s.status IN('payment_pending','converted');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress payment state is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

ALTER FUNCTION public.swiftpress_order_duration_seconds(uuid) RENAME TO swiftpress_order_duration_seconds_before_photo;
CREATE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_seconds integer;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id;
  IF NOT FOUND OR v_order.queue_lane <> 'standard' THEN RETURN NULL; END IF;
  IF v_order.service_code <> 'photo_print' THEN
    RETURN public.swiftpress_order_duration_seconds_before_photo(p_order_id);
  END IF;
  IF v_order.pricing_snapshot->>'service_code' IS DISTINCT FROM 'photo_print'
     OR pg_catalog.jsonb_typeof(v_order.pricing_snapshot->'photo_configuration'->'etc_seconds') <> 'number' THEN
    RETURN NULL;
  END IF;
  v_seconds := (v_order.pricing_snapshot->'photo_configuration'->>'etc_seconds')::integer;
  RETURN CASE WHEN v_seconds > 0 THEN v_seconds ELSE NULL END;
END;$function$;

CREATE FUNCTION public.swiftpress_photo_submission_ready_for_finalization(p_submission_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = p_submission_id
      AND submission_record.service_code = 'photo_print'
      AND submission_record.calculation_snapshot->>'service_code' = 'photo_print'
      AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'photo_configuration') = 'object'
      AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot->'inventory_usage') = 'object'
      AND submission_record.calculation_snapshot->>'branch_id' = submission_record.branch_id::text
      AND submission_record.calculation_snapshot->'photo_configuration'->>'sets_or_pieces' = submission_record.quantity::text
      AND COALESCE(submission_record.calculation_snapshot->'photo_configuration'->>'etc_seconds', '') ~ '^[1-9][0-9]*$'
      AND (SELECT pg_catalog.sum(item.line_amount)
           FROM public.submission_cost_items AS item
           WHERE item.submission_id = submission_record.id
             AND item.service_code = 'photo_print') = submission_record.total_amount
      AND (SELECT pg_catalog.count(*)
           FROM public.order_files AS file_record
           WHERE file_record.submission_id = submission_record.id
             AND file_record.deleted_at IS NULL
             AND file_record.validation_status = 'valid'
             AND file_record.mime_type IN ('image/jpeg', 'image/png')
             AND file_record.extension IN ('jpg', 'jpeg', 'png')
             AND file_record.id::text = submission_record.calculation_snapshot->'file'->>'id') = 1
      AND NOT EXISTS (
        SELECT 1
        FROM public.file_analyses AS analysis_record
        JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
        WHERE file_record.submission_id = submission_record.id
      )
  );
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_photo_submission_ready_for_finalization(uuid)
FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(
  p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text,
  p_amount_centavos bigint, p_paid_at timestamptz, p_event_id text, p_livemode boolean
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
SET statement_timeout = '60s'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order_id uuid;
  v_order_reference text;
  v_queue_position integer;
  v_customer_name text;
  v_service_name text;
  v_snapshot jsonb;
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_black numeric;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary'
      USING ERRCODE = '42501';
  END IF;
  IF p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos <= 0 OR p_paid_at IS NULL
     OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id) = '' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_payment FROM public.payments WHERE id = p_payment_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF v_payment.status = 'successful' THEN
    SELECT id, order_reference INTO v_order_id, v_order_reference
    FROM public.orders WHERE id = v_payment.order_id;
    RETURN pg_catalog.jsonb_build_object(
      'payment_id', v_payment.id, 'order_id', v_order_id,
      'order_reference', v_order_reference, 'status', 'successful',
      'already_finalized', true
    );
  END IF;
  IF v_payment.status <> 'pending' OR v_payment.method <> 'gcash_online'
     OR v_payment.provider <> 'paymongo'
     OR v_payment.provider_reference <> p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions WHERE id = v_payment.submission_id FOR UPDATE;
  IF NOT FOUND OR v_submission.order_type <> 'registered'
     OR v_submission.guest_session_id IS NOT NULL
     OR v_submission.service_code NOT IN ('book_binding', 'bw_print', 'colored_print', 'photo_print')
     OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount <> v_payment.amount
     OR (v_submission.total_amount * 100)::bigint <> p_amount_centavos
     OR v_submission.branch_id <> v_payment.branch_id
     OR v_submission.calculation_snapshot->>'locked_total_amount'
       IS DISTINCT FROM v_submission.total_amount::text THEN
    RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment'
      USING ERRCODE = '55000';
  END IF;

  IF v_submission.service_code = 'bw_print' THEN
    SELECT counts.source_pages, counts.printable_pages, counts.blank_pages,
      counts.physical_black_coverage_pct
    INTO v_source, v_printable, v_blank, v_black
    FROM public.swiftpress_bw_snapshot_production_counts(
      v_submission.calculation_snapshot
    ) AS counts;
    IF v_printable IS NULL OR v_printable <= 0
       OR v_source IS DISTINCT FROM v_submission.total_pages
       OR v_submission.calculation_snapshot->>'copies'
            IS DISTINCT FROM v_submission.quantity::text
       OR v_submission.calculation_snapshot->>'locked_at' IS NULL THEN
      RAISE EXCEPTION 'SwiftPress B&W production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'colored_print' THEN
    v_snapshot := v_submission.calculation_snapshot;
    IF pg_catalog.jsonb_typeof(v_snapshot) IS DISTINCT FROM 'object'
       OR v_snapshot->>'version' IS DISTINCT FROM '5'
       OR v_snapshot->>'service_code' IS DISTINCT FROM 'colored_print'
       OR v_snapshot->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v5'
       OR v_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_snapshot->>'paper_size' IS DISTINCT FROM v_submission.paper_size::text
       OR v_snapshot->>'paper_stock' IS DISTINCT FROM v_submission.colored_paper_stock::text
       OR v_snapshot->>'copies' IS DISTINCT FROM v_submission.quantity::text
       OR v_snapshot->>'paper_stock_display_name' IS NULL
       OR v_snapshot->>'locked_at' IS NULL
       OR pg_catalog.jsonb_typeof(v_snapshot->'source_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'printable_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'blank_pages_skipped_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'monochrome_pages_per_copy') IS DISTINCT FROM 'number'
       OR pg_catalog.jsonb_typeof(v_snapshot->'actual_color_pages_per_copy') IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
    v_source := (v_snapshot->>'source_pages_per_copy')::integer;
    v_printable := (v_snapshot->>'printable_pages_per_copy')::integer;
    v_blank := (v_snapshot->>'blank_pages_skipped_per_copy')::integer;
    v_mono := (v_snapshot->>'monochrome_pages_per_copy')::integer;
    v_color := (v_snapshot->>'actual_color_pages_per_copy')::integer;
    IF v_source <= 0 OR v_printable <= 0 OR v_blank < 0 OR v_mono < 0 OR v_color < 0
       OR v_source <> v_printable + v_blank OR v_printable <> v_mono + v_color
       OR v_submission.total_pages IS DISTINCT FROM v_source THEN
      RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  ELSIF v_submission.service_code = 'photo_print' THEN
    IF NOT public.swiftpress_photo_submission_ready_for_finalization(v_submission.id) THEN
      RAISE EXCEPTION 'SwiftPress Photo production snapshot is invalid'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  SELECT full_name INTO v_customer_name FROM public.profiles
  WHERE id = v_submission.customer_id AND role = 'customer' AND is_active;
  SELECT display_name INTO v_service_name FROM public.services
  WHERE code = v_submission.service_code;
  IF v_customer_name IS NULL OR v_service_name IS NULL THEN
    RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_order_id := pg_catalog.gen_random_uuid();
  v_order_reference := 'ORD-' || pg_catalog.to_char(pg_catalog.clock_timestamp(), 'YYYY')
    || '-' || pg_catalog.upper(pg_catalog.substr(
      pg_catalog.replace(v_order_id::text, '-', ''), 1, 8
    ));
  INSERT INTO public.orders(
    id, order_reference, submission_id, branch_id, customer_id, service_code,
    order_type, status, queue_lane, quantity, paper_size, total_pages,
    total_amount, uses_provisional_configuration, customer_display_name_snapshot,
    service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at
  ) VALUES (
    v_order_id, v_order_reference, v_submission.id, v_submission.branch_id,
    v_submission.customer_id, v_submission.service_code, 'registered', 'confirmed',
    'standard', v_submission.quantity, v_submission.paper_size,
    v_submission.total_pages, v_submission.total_amount,
    v_submission.uses_provisional_configuration, v_customer_name, v_service_name,
    v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
      'cost_items', (
        SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
        FROM public.submission_cost_items AS item
        WHERE item.submission_id = v_submission.id
      )
    ), p_paid_at, p_paid_at
  );
  UPDATE public.order_files SET order_id = v_order_id
  WHERE submission_id = v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, reason, changed_at
  ) VALUES (
    v_order_id, NULL, 'confirmed', 'payment_gateway',
    'Authoritative PayMongo payment confirmation', p_paid_at
  );
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':standard', 0)
  );
  SELECT COALESCE(pg_catalog.max(position), 0) + 1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id = v_submission.branch_id
    AND queue_lane = 'standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
  VALUES (v_order_id, v_submission.branch_id, 'standard', v_queue_position, p_paid_at);
  UPDATE public.payments
  SET status = 'successful', order_id = v_order_id, paid_at = p_paid_at,
      metadata = metadata || pg_catalog.jsonb_build_object(
        'provider_payment_id', p_provider_payment_id,
        'provider_event_id', p_event_id, 'livemode', p_livemode,
        'verified_at', pg_catalog.clock_timestamp()
      )
  WHERE id = v_payment.id;
  UPDATE public.order_submissions SET status = 'converted' WHERE id = v_submission.id;
  INSERT INTO public.notifications(customer_id, order_id, type, title, body, data)
  VALUES (
    v_submission.customer_id, v_order_id, 'confirmed', 'Order confirmed',
    pg_catalog.format(
      'Your %s order has been paid and added to the Standard queue.', v_service_name
    ),
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id, 'order_id', v_order_id,
    'order_reference', v_order_reference, 'status', 'successful',
    'already_finalized', false
  );
END;
$function$;

CREATE FUNCTION public.get_branch_photo_print_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_branch uuid; v_result jsonb;
BEGIN
  v_branch:=public.current_branch_id();
  IF v_branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id',o.id,'order_reference',o.order_reference,'customer_name',o.customer_display_name_snapshot,
    'status',o.status,'quantity',o.quantity,'position',q.position,'earliest_ready_at',e.earliest_ready_at,
    'photo_configuration',o.pricing_snapshot->'photo_configuration',
    'file', (SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name)
      FROM public.order_files AS f WHERE f.order_id=o.id AND f.deleted_at IS NULL LIMIT 1)
  ) ORDER BY CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,q.position NULLS FIRST),'[]'::jsonb)
  INTO v_result FROM public.orders AS o
  LEFT JOIN public.queue_entries AS q ON q.order_id=o.id AND q.removed_at IS NULL
  LEFT JOIN public.order_estimates AS e ON e.order_id=o.id
  WHERE o.branch_id=v_branch AND o.service_code='photo_print' AND o.queue_lane='standard'
    AND o.status IN('confirmed','processing','ready_for_claiming');
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.start_next_photo_print_order(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_branch uuid; v_expected uuid; v_now timestamptz:=pg_catalog.clock_timestamp(); v_duration integer; v_walk_in_streak integer:=0; v_recent record;
BEGIN
  v_branch:=public.current_branch_id();
  IF v_branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_branch::text||':standard',0));
  IF EXISTS(SELECT 1 FROM public.orders WHERE branch_id=v_branch AND queue_lane='standard' AND status='processing') THEN RAISE EXCEPTION 'SwiftPress Standard lane already has a Processing order' USING ERRCODE='55000'; END IF;
  FOR v_recent IN SELECT order_type FROM public.orders WHERE branch_id=v_branch AND queue_lane='standard' AND processing_started_at IS NOT NULL ORDER BY processing_started_at DESC LIMIT 5 LOOP EXIT WHEN v_recent.order_type<>'walk_in'; v_walk_in_streak:=v_walk_in_streak+1; END LOOP;
  IF v_walk_in_streak>=5 AND EXISTS(SELECT 1 FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE q.branch_id=v_branch AND q.queue_lane='standard' AND q.removed_at IS NULL AND o.status='confirmed' AND o.order_type='registered') THEN
    SELECT q.order_id INTO v_expected FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE q.branch_id=v_branch AND q.queue_lane='standard' AND q.removed_at IS NULL AND o.status='confirmed' AND o.order_type='registered' ORDER BY q.position LIMIT 1 FOR UPDATE OF q;
  ELSE
    SELECT q.order_id INTO v_expected FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE q.branch_id=v_branch AND q.queue_lane='standard' AND q.removed_at IS NULL AND o.status='confirmed' ORDER BY CASE WHEN o.order_type='walk_in' THEN 0 ELSE 1 END,q.position LIMIT 1 FOR UPDATE OF q;
  END IF;
  IF v_expected IS NULL OR v_expected<>p_order_id THEN RAISE EXCEPTION 'Only the next eligible Standard order may start Processing' USING ERRCODE='55000'; END IF;
  PERFORM 1 FROM public.orders WHERE id=p_order_id AND branch_id=v_branch AND service_code='photo_print' AND status='confirmed' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo order is unavailable' USING ERRCODE='P0002'; END IF;
  UPDATE public.orders SET status='processing',processing_started_at=v_now WHERE id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'confirmed','processing','admin',public.current_profile_id(),'Production started',v_now);
  UPDATE public.queue_entries SET removed_at=v_now,removal_reason='processing_started' WHERE order_id=p_order_id AND removed_at IS NULL;
  UPDATE public.queue_entries SET position=position+1000000 WHERE branch_id=v_branch AND queue_lane='standard' AND removed_at IS NULL;
  WITH normalized AS(SELECT id,pg_catalog.row_number() OVER(ORDER BY position)::integer AS next_position FROM public.queue_entries WHERE branch_id=v_branch AND queue_lane='standard' AND removed_at IS NULL)
  UPDATE public.queue_entries q SET position=normalized.next_position FROM normalized WHERE normalized.id=q.id;
  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch); v_duration:=public.swiftpress_order_duration_seconds(p_order_id);
  IF v_duration IS NOT NULL THEN
    INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,earliest_ready_at,latest_ready_at,calculation_snapshot,calculated_at)
    VALUES(p_order_id,v_branch,'standard','queue_based','available',0,v_duration,v_now+pg_catalog.make_interval(secs=>v_duration),v_now+pg_catalog.make_interval(secs=>v_duration),pg_catalog.jsonb_build_object('job_duration_seconds',v_duration),v_now)
    ON CONFLICT(order_id) DO UPDATE SET status='available',queue_wait_seconds=0,job_duration_seconds=v_duration,earliest_ready_at=EXCLUDED.earliest_ready_at,latest_ready_at=EXCLUDED.latest_ready_at,unavailable_reason=NULL,calculation_snapshot=EXCLUDED.calculation_snapshot,calculated_at=v_now;
  END IF;
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','processing');
END;$function$;

CREATE FUNCTION public.mark_photo_print_order_ready(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_now timestamptz:=pg_catalog.clock_timestamp(); v_token text; v_hash text; v_fingerprint text; v_key text;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id AND status='processing' AND service_code='photo_print' FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress Ready transition is unavailable' USING ERRCODE='42501'; END IF;
  v_key:=pg_catalog.current_setting('app.settings.jwt_secret',true); IF v_key IS NULL OR pg_catalog.length(v_key)<32 THEN RAISE EXCEPTION 'SwiftPress claim-token encryption is not configured' USING ERRCODE='55000'; END IF;
  v_token:=pg_catalog.lpad((100000+((('x'||pg_catalog.encode(extensions.gen_random_bytes(4),'hex'))::bit(32)::bigint%900000)))::text,6,'0');
  v_hash:=extensions.crypt(v_token,extensions.gen_salt('bf',10)); v_fingerprint:=pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token,'sha256'),'hex'),1,12);
  UPDATE public.orders SET status='ready_for_claiming',ready_at=v_now WHERE id=p_order_id; DELETE FROM public.order_estimates WHERE order_id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'processing','ready_for_claiming','admin',public.current_profile_id(),'Production completed',v_now);
  INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by) VALUES(p_order_id,1,'active',v_hash,pg_catalog.encode(extensions.pgp_sym_encrypt(v_token,v_key,'cipher-algo=aes256,compress-algo=0'),'base64'),v_fingerprint,public.current_profile_id());
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'ready_for_claiming','Order ready for claiming','Your Photo Print order is ready. Open the order to view your secure claim PIN.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','ready_for_claiming');
END;$function$;

CREATE FUNCTION public.release_photo_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_inventory_usage jsonb; v_inventory_item_id uuid; v_inventory_item_code text;
  v_coefficient numeric(14,4); v_quantity integer;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'photo_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Photo order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  v_quantity := (v_order.pricing_snapshot->'photo_configuration'->>'sets_or_pieces')::integer;
  v_inventory_usage := v_order.pricing_snapshot->'inventory_usage';
  IF pg_catalog.jsonb_typeof(v_inventory_usage) IS DISTINCT FROM 'object'
     OR v_inventory_usage->>'is_provisional' IS DISTINCT FROM 'true'
     OR v_inventory_usage->>'consumption_basis' NOT IN ('per_package','per_printed_piece') THEN
    RAISE EXCEPTION 'SwiftPress locked Photo inventory snapshot is invalid' USING ERRCODE='55000';
  END IF;
  v_inventory_item_id := (v_inventory_usage->>'inventory_item_id')::uuid;
  v_inventory_item_code := v_inventory_usage->>'inventory_item_code';
  v_coefficient := (v_inventory_usage->>'quantity_per_unit')::numeric;
  v_required := pg_catalog.round(v_quantity * v_coefficient,4);
  IF v_quantity < 1 OR v_coefficient <= 0 OR v_required <= 0 THEN
    RAISE EXCEPTION 'SwiftPress Photo inventory requirement is invalid' USING ERRCODE='55000';
  END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','photo_print'),v_now) RETURNING id INTO v_release_id;
  SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
  WHERE branch_id=v_order.branch_id AND inventory_item_id=v_inventory_item_id FOR UPDATE;
  IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_inventory_item_code USING ERRCODE='23514'; END IF;
  v_after:=v_before-v_required;
  UPDATE public.branch_inventory SET quantity_on_hand=v_after
  WHERE branch_id=v_order.branch_id AND inventory_item_id=v_inventory_item_id;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
  VALUES(v_order.branch_id,v_inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_inventory_item_id::text,'Photo Print order release',pg_catalog.jsonb_build_object('usage_rule_id',v_inventory_usage->>'usage_rule_id','is_provisional',true,'policy','provisional_a4_sheet_equivalent','locked_quantity_per_unit',v_coefficient));
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Photo Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;$function$;

CREATE FUNCTION public.can_access_photo_original(p_order_id uuid,p_file_id uuid)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_allowed boolean := false;
BEGIN
  IF public.current_profile_id() IS NULL THEN RETURN false; END IF;
  IF public.current_user_role() = 'branch_admin' THEN
    SELECT EXISTS(SELECT 1 FROM public.order_files f JOIN public.orders o ON o.id=f.order_id
      WHERE f.id=p_file_id AND o.id=p_order_id AND o.service_code='photo_print'
        AND f.submission_id=o.submission_id AND f.deleted_at IS NULL
        AND f.validation_status='valid' AND f.original_bucket='order-files'
        AND o.status IN('confirmed','processing','ready_for_claiming','completed')
        AND public.is_branch_admin_for(o.branch_id)) INTO v_allowed;
  ELSIF public.current_user_role() = 'customer' THEN
    SELECT EXISTS(SELECT 1 FROM public.order_files f JOIN public.orders o ON o.id=f.order_id
      WHERE f.id=p_file_id AND o.id=p_order_id AND o.service_code='photo_print'
        AND f.submission_id=o.submission_id AND f.deleted_at IS NULL
        AND f.validation_status='valid' AND o.customer_id=public.current_profile_id()) INTO v_allowed;
  END IF;
  RETURN v_allowed;
END;$function$;

CREATE FUNCTION public.get_photo_original_for_secure_download(p_order_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'SwiftPress original Photo resolver requires the trusted service boundary' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('file_id',f.id,'order_id',o.id,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'bucket',f.original_bucket,'object_path',f.original_object_path,'sha256_hex',f.sha256_hex)
  INTO v_result FROM public.order_files f JOIN public.orders o ON o.id=f.order_id
  WHERE f.id=p_file_id AND o.id=p_order_id AND o.service_code='photo_print'
    AND f.submission_id=o.submission_id AND f.deleted_at IS NULL AND f.validation_status='valid'
    AND f.original_bucket='order-files' AND f.original_object_path IS NOT NULL
    AND f.mime_type IN('image/jpeg','image/png') AND f.extension IN('jpg','jpeg','png');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress original Photo is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_order_detail(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress order details require an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('id',o.id,'order_reference',o.order_reference,'status',o.status,'service_code',o.service_code,'service_display_name',o.service_display_name_snapshot,'branch_name',b.name,'quantity',o.quantity,'paper_size',o.paper_size,'paper_stock_display_name',CASE WHEN o.service_code='colored_print' THEN o.pricing_snapshot->>'paper_stock_display_name' ELSE NULL END,'total_pages',o.total_pages,'printable_pages',CASE WHEN o.service_code IN('bw_print','colored_print') THEN (o.pricing_snapshot->>'printable_pages_per_copy')::integer ELSE NULL END,'blank_pages',CASE WHEN o.service_code IN('bw_print','colored_print') THEN (o.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer ELSE NULL END,'photo_configuration',CASE WHEN o.service_code='photo_print' THEN o.pricing_snapshot->'photo_configuration' ELSE NULL END,'total_amount',o.total_amount,'created_at',o.created_at,'confirmed_at',o.confirmed_at,'processing_started_at',o.processing_started_at,'ready_at',o.ready_at,'completed_at',o.completed_at,'estimate',CASE WHEN e.order_id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object('status',e.status,'earliest_ready_at',e.earliest_ready_at,'latest_ready_at',e.latest_ready_at,'unavailable_reason',e.unavailable_reason) END,'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'page_count',f.page_count,'created_at',f.created_at) ORDER BY f.file_sequence) FROM public.order_files AS f WHERE f.order_id=o.id),'[]'::jsonb),'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('from_status',h.from_status,'to_status',h.to_status,'changed_at',h.changed_at,'reason',h.reason) ORDER BY h.changed_at) FROM public.order_status_history AS h WHERE h.order_id=o.id),'[]'::jsonb),'cost_items',COALESCE(o.pricing_snapshot->'cost_items','[]'::jsonb),'page_analyses',COALESCE(o.pricing_snapshot->'page_analyses','[]'::jsonb),'finishing_items',COALESCE(o.pricing_snapshot->'finishing_items','[]'::jsonb)) INTO v_result FROM public.orders AS o JOIN public.branches AS b ON b.id=o.branch_id LEFT JOIN public.order_estimates AS e ON e.order_id=o.id WHERE o.id=p_order_id AND o.customer_id=public.current_profile_id() AND o.order_type='registered';
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

REVOKE ALL ON FUNCTION
  public.get_registered_customer_photo_print_cost_preview(uuid),
  public.calculate_registered_customer_photo_print_cost(uuid),
  public.proceed_registered_customer_photo_print_submission(uuid),
  public.get_branch_photo_print_queue(), public.start_next_photo_print_order(uuid),
  public.mark_photo_print_order_ready(uuid), public.release_photo_print_order(uuid,text,public.verification_method),
  public.can_access_photo_original(uuid,uuid), public.get_photo_original_for_secure_download(uuid,uuid),
  public.swiftpress_order_duration_seconds_before_photo(uuid)
FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.swiftpress_order_duration_seconds(uuid),
  public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.get_registered_customer_photo_print_cost_preview(uuid),
  public.calculate_registered_customer_photo_print_cost(uuid),
  public.proceed_registered_customer_photo_print_submission(uuid),
  public.get_branch_photo_print_queue(), public.start_next_photo_print_order(uuid),
  public.mark_photo_print_order_ready(uuid), public.release_photo_print_order(uuid,text,public.verification_method),
  public.can_access_photo_original(uuid,uuid)
TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_photo_original_for_secure_download(uuid,uuid),
  public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
TO service_role;

RESET ROLE;

ALTER FUNCTION public.get_registered_customer_photo_print_cost_preview(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.calculate_registered_customer_photo_print_cost(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.proceed_registered_customer_photo_print_submission(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_review_service(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_or_create_registered_customer_paymongo_payment(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_payment_state(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_order_duration_seconds_before_photo(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_order_duration_seconds(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_photo_submission_ready_for_finalization(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_branch_photo_print_queue() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.start_next_photo_print_order(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.mark_photo_print_order_ready(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.release_photo_print_order(uuid,text,public.verification_method) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.can_access_photo_original(uuid,uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_photo_original_for_secure_download(uuid,uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_order_detail(uuid) OWNER TO swiftpress_registered_order_owner;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
