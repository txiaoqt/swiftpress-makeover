BEGIN;

-- Registered-Customer B&W Print: configuration, authoritative costing,
-- PayMongo finalization reuse, Standard operations, claim/release, and inventory.

INSERT INTO public.coverage_tiers (
  service_code, tier_code, display_name, trigger_type,
  minimum_coverage_pct, maximum_coverage_pct, sort_order, is_provisional
)
VALUES
  ('bw_print', 'bw_minimum', 'Minimum', 'percentage_range', 0.00, 25.00, 10, false),
  ('bw_print', 'bw_quarter', 'Quarter Page', 'percentage_range', 25.01, 50.00, 20, false),
  ('bw_print', 'bw_half', 'Half Page', 'percentage_range', 50.01, 75.00, 30, false),
  ('bw_print', 'bw_whole', 'Whole Page', 'percentage_range', 75.01, 100.00, 40, false),
  ('bw_print', 'bw_visual_content', 'Scanned/Image Content', 'graphic_presence', NULL, NULL, 50, false),
  ('bw_print', 'bw_visual_low', 'Visual Surcharge - Low', 'graphic_presence', NULL, NULL, 51, false),
  ('bw_print', 'bw_visual_high', 'Visual Surcharge - High', 'graphic_presence', NULL, NULL, 52, false),
  ('bw_print', 'bw_logo', 'Logo', 'graphic_presence', NULL, NULL, 60, false)
ON CONFLICT (service_code, tier_code) DO NOTHING;

INSERT INTO public.document_print_rates (
  service_code, paper_size, coverage_tier_id, amount, is_provisional
)
SELECT 'bw_print', NULL, tier_record.id, configured.amount, false
FROM (VALUES
  ('bw_minimum', 1.50::numeric),
  ('bw_quarter', 3.00::numeric),
  ('bw_half', 4.00::numeric),
  ('bw_whole', 5.00::numeric),
  ('bw_visual_low', 1.00::numeric),
  ('bw_visual_high', 2.00::numeric),
  ('bw_logo', 2.00::numeric)
) AS configured(tier_code, amount)
JOIN public.coverage_tiers AS tier_record
  ON tier_record.service_code = 'bw_print'
 AND tier_record.tier_code = configured.tier_code
WHERE NOT EXISTS (
  SELECT 1 FROM public.document_print_rates AS existing_rate
  WHERE existing_rate.service_code = 'bw_print'
    AND existing_rate.paper_size IS NULL
    AND existing_rate.coverage_tier_id = tier_record.id
    AND existing_rate.is_active = true
);

INSERT INTO public.finishing_options (code, display_name, charging_basis)
VALUES
  ('staple', 'Staple', 'per_copy'),
  ('folder', 'Folder', 'manual_quantity'),
  ('lamination', 'Lamination', 'per_selected_piece')
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.finishing_rates (finishing_code, amount, is_provisional)
SELECT configured.code, configured.amount, false
FROM (VALUES
  ('staple', 0.00::numeric),
  ('folder', 7.00::numeric),
  ('lamination', 30.00::numeric)
) AS configured(code, amount)
WHERE NOT EXISTS (
  SELECT 1 FROM public.finishing_rates AS existing_rate
  WHERE existing_rate.finishing_code = configured.code
    AND existing_rate.is_active = true
);

INSERT INTO public.etc_baselines (
  baseline_code, baseline_type, service_code, queue_lane,
  calculation_mode, calculation_basis,
  minimum_duration_seconds, maximum_duration_seconds, is_provisional
)
SELECT configured.code, configured.baseline_type, 'bw_print', 'standard',
       'queue_based', configured.basis, configured.seconds, configured.seconds, false
FROM (VALUES
  ('bw_print_setup', 'service_setup'::public.etc_baseline_type, 'per_order', 60),
  ('bw_print_per_page', 'service_per_page'::public.etc_baseline_type, 'per_page', 3)
) AS configured(code, baseline_type, basis, seconds)
WHERE NOT EXISTS (
  SELECT 1 FROM public.etc_baselines AS existing_baseline
  WHERE existing_baseline.baseline_code = configured.code
    AND existing_baseline.is_active = true
);

INSERT INTO public.etc_baselines (
  baseline_code, baseline_type, finishing_code, queue_lane,
  calculation_mode, calculation_basis,
  minimum_duration_seconds, maximum_duration_seconds, is_provisional
)
SELECT configured.code, 'finishing', configured.finishing_code, 'standard',
       'queue_based', configured.basis, configured.seconds, configured.seconds, false
FROM (VALUES
  ('finishing_staple', 'staple', 'per_order', 30),
  ('finishing_folder', 'folder', 'per_order', 30),
  ('finishing_lamination', 'lamination', 'per_selected_piece', 180)
) AS configured(code, finishing_code, basis, seconds)
WHERE NOT EXISTS (
  SELECT 1 FROM public.etc_baselines AS existing_baseline
  WHERE existing_baseline.baseline_code = configured.code
    AND existing_baseline.is_active = true
);

INSERT INTO public.inventory_items (
  code, display_name, category, base_unit, reporting_unit,
  units_per_reporting_unit, default_minimum_threshold, is_provisional
)
VALUES
  ('short_bond_paper', 'Short Bond Paper', 'paper', 'sheet', 'ream', 500, 1, false),
  ('long_bond_paper', 'Long Bond Paper', 'paper', 'sheet', 'ream', 500, 1, false),
  ('a4_bond_paper', 'A4 Bond Paper', 'paper', 'sheet', 'ream', 500, 1, false),
  ('black_toner_yield', 'Black Toner / Ink Yield', 'ink_toner', 'page_yield_unit', NULL, 1, 1, true),
  ('staple_piece', 'Staple', 'finishing', 'piece', NULL, 1, 1, true),
  ('lamination_unit', 'Lamination Film', 'finishing', 'unit', NULL, 1, 1, true)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.inventory_usage_rules (
  service_code, inventory_item_id, paper_size, finishing_code,
  consumption_basis, quantity_per_unit, formula_parameters, is_provisional
)
SELECT 'bw_print', inventory_record.id, configured.paper_size,
       configured.finishing_code, configured.basis, 1.0000,
       configured.parameters, configured.is_provisional
FROM (VALUES
  ('short_bond_paper', 'short'::public.paper_size, NULL::text, 'per_printed_page'::public.inventory_consumption_basis, '{}'::jsonb, false),
  ('long_bond_paper', 'long'::public.paper_size, NULL::text, 'per_printed_page'::public.inventory_consumption_basis, '{}'::jsonb, false),
  ('a4_bond_paper', 'a4'::public.paper_size, NULL::text, 'per_printed_page'::public.inventory_consumption_basis, '{}'::jsonb, false),
  ('black_toner_yield', NULL::public.paper_size, NULL::text, 'per_printed_page'::public.inventory_consumption_basis, '{"coverage_divisor_pct":5,"measurement":"black_coverage_pct"}'::jsonb, true),
  ('staple_piece', NULL::public.paper_size, 'staple', 'per_copy'::public.inventory_consumption_basis, '{}'::jsonb, true),
  ('lamination_unit', NULL::public.paper_size, 'lamination', 'per_selected_item'::public.inventory_consumption_basis, '{}'::jsonb, true)
) AS configured(item_code, paper_size, finishing_code, basis, parameters, is_provisional)
JOIN public.inventory_items AS inventory_record ON inventory_record.code = configured.item_code
ON CONFLICT DO NOTHING;

-- Narrow dependencies for the existing dedicated owners.
GRANT USAGE ON TYPE public.finishing_charging_basis
TO swiftpress_customer_configuration_owner;
GRANT USAGE ON TYPE public.coverage_trigger, public.finishing_charging_basis
TO swiftpress_registered_order_owner;
GRANT SELECT (id, submission_id, file_sequence, original_file_name, page_count,
  validation_status, deleted_at)
ON public.order_files TO swiftpress_customer_configuration_owner;
GRANT SELECT, INSERT, DELETE ON public.submission_finishing_items
TO swiftpress_customer_configuration_owner;

GRANT SELECT ON public.coverage_tiers, public.document_print_rates,
  public.finishing_options, public.finishing_rates,
  public.submission_finishing_items, public.file_page_analyses
TO swiftpress_registered_order_owner;

ALTER TABLE public.submission_finishing_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY order_submissions_bw_configuration_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_customer_configuration_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print' AND status = 'draft'
  AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL
);

CREATE POLICY order_submissions_bw_configuration_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_customer_configuration_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print' AND status = 'draft'
  AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print' AND status = 'draft'
  AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL
);

CREATE POLICY order_files_bw_configuration_owner_select
ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner
USING (
  storage_scope = 'registered' AND deleted_at IS NULL
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'bw_print'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY submission_finishing_items_bw_configuration_owner_all
ON public.submission_finishing_items FOR ALL TO swiftpress_customer_configuration_owner
USING (
  EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_finishing_items.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND submission_record.service_code = 'bw_print'
      AND submission_record.status = 'draft'
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_finishing_items.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND submission_record.service_code = 'bw_print'
      AND submission_record.status = 'draft'
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY order_submissions_bw_registered_order_owner_customer_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print'
);

CREATE POLICY order_files_bw_registered_order_owner_customer_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (
  storage_scope = 'registered'
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.order_type = 'registered'
      AND submission_record.service_code = 'bw_print'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY file_analyses_bw_registered_order_owner_customer_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  service_code = 'bw_print'
  AND EXISTS (
    SELECT 1 FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'bw_print'
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY file_page_analyses_bw_registered_order_owner_customer_select
ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  EXISTS (
    SELECT 1 FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    JOIN public.order_submissions AS submission_record ON submission_record.id = file_record.submission_id
    WHERE analysis_record.id = file_page_analyses.file_analysis_id
      AND analysis_record.service_code = 'bw_print'
      AND submission_record.customer_id = public.current_profile_id()
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY file_analyses_bw_registered_order_owner_operations_select
ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  service_code = 'bw_print'
  AND EXISTS (
    SELECT 1 FROM public.order_files AS file_record
    JOIN public.orders AS order_record ON order_record.id = file_record.order_id
    WHERE file_record.id = file_analyses.file_id
      AND public.can_access_branch(order_record.branch_id)
  )
);

CREATE POLICY file_page_analyses_bw_registered_order_owner_operations_select
ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner
USING (
  EXISTS (
    SELECT 1 FROM public.file_analyses AS analysis_record
    JOIN public.order_files AS file_record ON file_record.id = analysis_record.file_id
    JOIN public.orders AS order_record ON order_record.id = file_record.order_id
    WHERE analysis_record.id = file_page_analyses.file_analysis_id
      AND analysis_record.service_code = 'bw_print'
      AND public.can_access_branch(order_record.branch_id)
  )
);

CREATE POLICY submission_finishing_items_bw_registered_order_owner_select
ON public.submission_finishing_items FOR SELECT TO swiftpress_registered_order_owner
USING (
  EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_finishing_items.submission_id
      AND (
        public.swiftpress_is_service_role_request()
        OR (submission_record.customer_id = public.current_profile_id()
            AND public.current_user_role() = 'customer')
        OR public.can_access_branch(submission_record.branch_id)
      )
  )
);

CREATE POLICY submission_cost_items_bw_commercial_owner_insert
ON public.submission_cost_items FOR INSERT TO swiftpress_registered_order_owner
WITH CHECK (
  service_code = 'bw_print'
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_cost_items.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'bw_print'
      AND submission_record.status = 'draft'
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY submission_cost_items_bw_commercial_owner_delete
ON public.submission_cost_items FOR DELETE TO swiftpress_registered_order_owner
USING (
  EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_cost_items.submission_id
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'bw_print'
      AND submission_record.status = 'draft'
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY order_submissions_bw_commercial_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print' AND status = 'draft'
  AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered' AND guest_session_id IS NULL
  AND service_code = 'bw_print' AND branch_locked_at IS NOT NULL
  AND ((status = 'draft' AND configuration_locked_at IS NULL)
    OR (status = 'payment_pending' AND configuration_locked_at IS NOT NULL))
);

CREATE FUNCTION public.get_registered_customer_bw_print_configuration(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'service_code', submission_record.service_code,
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'finishing_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
        'finishing_code', finishing_record.finishing_code,
        'quantity', finishing_record.quantity,
        'target_file_id', finishing_record.target_file_id,
        'target_page_number', finishing_record.target_page_number
      ) ORDER BY finishing_record.finishing_code, finishing_record.target_file_id, finishing_record.target_page_number)
      FROM public.submission_finishing_items AS finishing_record
      WHERE finishing_record.submission_id = submission_record.id
    ), '[]'::jsonb)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code = 'bw_print' AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'bw_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis results are inconsistent' USING ERRCODE='55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_file_result)) <> 5
       OR NOT (v_file_result ? 'file_id' AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name' AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis')
       OR v_file_result ->> 'validation_status' <> 'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <> 'object' THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_analysis_result)) <> 3
       OR NOT (v_analysis_result ? 'status' AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages')
       OR v_analysis_result ->> 'status' <> 'completed'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'total_pages') <> 'number'
       OR v_analysis_result ->> 'total_pages' !~ '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'pages') <> 'array'
       OR pg_catalog.jsonb_array_length(v_analysis_result -> 'pages') <>
         (v_analysis_result ->> 'total_pages')::integer
       OR NOT EXISTS (
         SELECT 1
         FROM public.order_files AS file_record
         WHERE file_record.id = (v_file_result ->> 'file_id')::uuid
           AND file_record.submission_id = p_submission_id
           AND file_record.deleted_at IS NULL
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
       ) THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  SELECT v_result || pg_catalog.jsonb_build_object(
    'files', pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', file_record.value -> 'file_id',
      'file_sequence', file_record.value -> 'file_sequence',
      'original_file_name', file_record.value -> 'original_file_name',
      'page_count', file_record.value -> 'analysis' -> 'total_pages'
    ) ORDER BY (file_record.value ->> 'file_sequence')::integer)
  )
  INTO v_result
  FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value);

  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.set_registered_customer_bw_print_configuration(
  p_submission_id uuid, p_paper_size public.paper_size, p_quantity integer,
  p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_target_distinct_count integer;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
     OR p_quantity IS NULL OR p_quantity <= 0
     OR p_finishing_code IS NULL
     OR p_finishing_code NOT IN ('none','staple','folder','lamination')
     OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code='folder' AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code<>'folder' AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
     OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;

  SELECT submission_record.id INTO v_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id
    AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.order_type='registered' AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code='bw_print' AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'bw_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis results are inconsistent' USING ERRCODE='55000';
  END IF;

  FOR v_file_result IN
    SELECT file_record.value
    FROM pg_catalog.jsonb_array_elements(v_afa_results -> 'files') AS file_record(value)
  LOOP
    v_file_count := v_file_count + 1;

    IF pg_catalog.jsonb_typeof(v_file_result) <> 'object'
       OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_file_result)) <> 5
       OR NOT (v_file_result ? 'file_id' AND v_file_result ? 'file_sequence'
         AND v_file_result ? 'original_file_name' AND v_file_result ? 'validation_status'
         AND v_file_result ? 'analysis')
       OR v_file_result ->> 'validation_status' <> 'valid'
       OR pg_catalog.jsonb_typeof(v_file_result -> 'analysis') <> 'object' THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;

    v_analysis_result := v_file_result -> 'analysis';

    IF (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_analysis_result)) <> 3
       OR NOT (v_analysis_result ? 'status' AND v_analysis_result ? 'total_pages'
         AND v_analysis_result ? 'pages')
       OR v_analysis_result ->> 'status' <> 'completed'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'total_pages') <> 'number'
       OR v_analysis_result ->> 'total_pages' !~ '^[1-9][0-9]*$'
       OR pg_catalog.jsonb_typeof(v_analysis_result -> 'pages') <> 'array'
       OR pg_catalog.jsonb_array_length(v_analysis_result -> 'pages') <>
         (v_analysis_result ->> 'total_pages')::integer
       OR NOT EXISTS (
         SELECT 1
         FROM public.order_files AS file_record
         WHERE file_record.id = (v_file_result ->> 'file_id')::uuid
           AND file_record.submission_id = v_submission_id
           AND file_record.deleted_at IS NULL
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
       ) THEN
      RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_target_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
        AS target(file_id uuid, page_number integer, quantity integer)
      LEFT JOIN public.order_files AS file_record
        ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL
      WHERE file_record.id IS NULL OR target.page_number IS NULL OR target.page_number<1
        OR target.page_number>file_record.page_count OR target.quantity IS NULL
        OR target.quantity<1 OR target.quantity>p_quantity
    ) OR v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets)
      OR v_target_distinct_count<>v_target_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
  END IF;

  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code='folder' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity)
    VALUES(v_submission_id,'folder',p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
    SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid,page_number integer,quantity integer);
  END IF;

  UPDATE public.order_submissions SET paper_size=p_paper_size, quantity=p_quantity
  WHERE id=v_submission_id;
  RETURN public.get_registered_customer_bw_print_configuration(v_submission_id);
END;
$function$;

CREATE FUNCTION public.get_registered_customer_bw_print_analysis_results(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id, 'service_code', submission_record.service_code,
    'files', COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id',file_record.id,'file_sequence',file_record.file_sequence,
      'original_file_name',file_record.original_file_name,'validation_status',file_record.validation_status,
      'analysis',CASE WHEN analysis_record.id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
        'status',analysis_record.status,'total_pages',analysis_record.total_pages,
        'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'page_number',page_record.page_number,'tier_code_snapshot',page_record.tier_code_snapshot,
          'tier_name_snapshot',page_record.tier_name_snapshot,'has_graphic',page_record.has_graphic,
          'black_coverage_pct',page_record.black_coverage_pct,
          'commercial_coverage_pct',page_record.analysis_payload->'commercial_coverage_pct',
          'visual_content_state',page_record.analysis_payload->>'visual_content_state',
          'visual_content_union_pct',page_record.analysis_payload->'visual_content_union_pct',
          'visual_only',page_record.analysis_payload->'visual_only',
          'logo_state',page_record.analysis_payload->>'logo_state'
        ) ORDER BY page_record.page_number) FROM public.file_page_analyses AS page_record
          WHERE page_record.file_analysis_id=analysis_record.id),'[]'::jsonb)
      ) END
    ) ORDER BY file_record.file_sequence)
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
    WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb)
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.service_code='bw_print' AND submission_record.order_type='registered'
    AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W analysis is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.get_registered_customer_bw_print_cost_preview(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W preview requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id',submission_record.id,'status',submission_record.status,
    'is_locked',submission_record.configuration_locked_at IS NOT NULL,
    'branch',pg_catalog.jsonb_build_object('id',branch_record.id,'name',branch_record.name,'address',branch_record.address),
    'service',pg_catalog.jsonb_build_object('code',service_record.code,'display_name',service_record.display_name),
    'paper_size',submission_record.paper_size,'quantity',submission_record.quantity,
    'total_pages',submission_record.total_pages,'uses_provisional_configuration',submission_record.uses_provisional_configuration,
    'calculation_snapshot',submission_record.calculation_snapshot,
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,
      'mime_type',file_record.mime_type,'page_count',file_record.page_count,'has_preview',file_record.preview_object_path IS NOT NULL
    ) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record
      WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb),
    'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id)
      FROM public.submission_finishing_items AS finishing_record WHERE finishing_record.submission_id=submission_record.id),'[]'::jsonb),
    'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',cost_record.id,'item_type',cost_record.item_type,'description',cost_record.description,
      'quantity',cost_record.quantity,'unit_amount',cost_record.unit_amount,'line_amount',cost_record.line_amount,
      'is_provisional_snapshot',cost_record.is_provisional_snapshot,'metadata',cost_record.metadata
    ) ORDER BY cost_record.id) FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id=submission_record.id),'[]'::jsonb),
    'subtotal_amount',submission_record.subtotal_amount,'finishing_amount',submission_record.finishing_amount,
    'total_amount',submission_record.total_amount
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record ON branch_record.id=submission_record.branch_id
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.service_code='bw_print' AND submission_record.order_type='registered'
    AND submission_record.status IN ('draft','payment_pending')
    AND submission_record.total_pages IS NOT NULL AND submission_record.total_amount>0
    AND submission_record.calculation_snapshot<>'{}'::jsonb;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress B&W preview is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.calculate_registered_customer_bw_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE; v_page record; v_rate record;
  v_file_count integer; v_total_pages integer; v_page_subtotal numeric(12,2); v_finishing_total numeric(12,2);
  v_files_snapshot jsonb; v_pages_snapshot jsonb; v_finishing_snapshot jsonb; v_provisional boolean := false;
  v_description text; v_visual_tier_code text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress B&W costing requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_submission FROM public.order_submissions
  WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered'
    AND guest_session_id IS NULL AND service_code='bw_print' AND status='draft'
    AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity<=0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible for costing' USING ERRCODE='P0002';
  END IF;

  SELECT pg_catalog.count(*)::integer,pg_catalog.sum(file_record.page_count)::integer,
    pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'file_id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,
      'sha256_hex',file_record.sha256_hex,'page_count',file_record.page_count,'analysis_id',analysis_record.id,
      'analysis_engine_version',analysis_record.engine_version,'analysis_completed_at',analysis_record.completed_at
    ) ORDER BY file_record.file_sequence)
  INTO v_file_count,v_total_pages,v_files_snapshot
  FROM public.order_files AS file_record JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
   AND analysis_record.status='completed' AND analysis_record.total_pages=file_record.page_count
  WHERE file_record.submission_id=p_submission_id AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL AND file_record.validation_status='valid'
    AND file_record.sha256_hex IS NOT NULL;
  IF v_file_count IS NULL OR v_file_count=0 OR v_total_pages IS NULL
    OR v_file_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL)
    OR v_total_pages<>(SELECT pg_catalog.count(*) FROM public.file_page_analyses AS page_record
      JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
      JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
      WHERE file_record.submission_id=p_submission_id) THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis is incomplete' USING ERRCODE='55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    JOIN public.coverage_tiers AS tier_record ON tier_record.id=page_record.coverage_tier_id
    WHERE file_record.submission_id=p_submission_id
      AND (
        page_record.black_coverage_pct IS NULL
        OR
        pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct') IS DISTINCT FROM 'number'
        OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean'
        OR page_record.analysis_payload->>'visual_content_state' IS NULL
        OR page_record.analysis_payload->>'visual_content_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
        OR page_record.analysis_payload->>'logo_state' IS NULL
        OR page_record.analysis_payload->>'logo_state' NOT IN ('DETECTED','NOT_DETECTED','UNCERTAIN')
        OR CASE
          WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')='number'
            THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100
          ELSE true
        END
        OR CASE
          WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'visual_content_union_pct')='number' THEN
            (page_record.analysis_payload->>'visual_content_union_pct')::numeric NOT BETWEEN 0 AND 100
            OR (page_record.analysis_payload->>'visual_content_state'='DETECTED'
              AND (page_record.analysis_payload->>'visual_content_union_pct')::numeric < 30.00)
            OR (page_record.analysis_payload->>'visual_content_state'='NOT_DETECTED'
              AND (page_record.analysis_payload->>'visual_content_union_pct')::numeric >= 30.00)
          ELSE true
        END
        OR (page_record.analysis_payload->>'visual_only'='true' AND tier_record.tier_code<>'bw_visual_content')
        OR (page_record.analysis_payload->>'visual_only'='false' AND (
          tier_record.trigger_type<>'percentage_range'
          OR CASE
            WHEN pg_catalog.jsonb_typeof(page_record.analysis_payload->'commercial_coverage_pct')='number'
              THEN (page_record.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN tier_record.minimum_coverage_pct AND tier_record.maximum_coverage_pct
            ELSE true
          END
        ))
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W analysis evidence is incomplete or inconsistent' USING ERRCODE='55000';
  END IF;

  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  FOR v_page IN
    SELECT page_record.*,file_record.original_file_name,file_record.file_sequence
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
    JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
    WHERE file_record.submission_id=p_submission_id ORDER BY file_record.file_sequence,page_record.page_number
  LOOP
    IF v_page.analysis_payload->>'visual_only'='true' THEN
      IF v_page.tier_code_snapshot<>'bw_visual_content' THEN RAISE EXCEPTION 'SwiftPress B&W visual-only tier is inconsistent' USING ERRCODE='55000'; END IF;
    ELSE
      IF v_page.tier_code_snapshot NOT IN ('bw_minimum','bw_quarter','bw_half','bw_whole') THEN RAISE EXCEPTION 'SwiftPress B&W base tier is inconsistent' USING ERRCODE='55000'; END IF;
      v_description := pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,v_page.tier_name_snapshot);
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record
      JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL
        AND rate_record.coverage_tier_id=v_page.coverage_tier_id AND rate_record.is_active=true
        AND tier_record.is_active=true;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W page rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,v_description,v_submission.quantity,
        v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','file_sequence',v_page.file_sequence,'page_number',v_page.page_number));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;

    IF v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
      v_visual_tier_code := CASE
        WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric >= 50.00 THEN 'bw_visual_high'
        ELSE 'bw_visual_low'
      END;
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL AND rate_record.is_active
        AND tier_record.tier_code=v_visual_tier_code AND tier_record.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,
          CASE v_visual_tier_code WHEN 'bw_visual_high' THEN 'High visual content' ELSE 'Low visual content' END),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,
        pg_catalog.jsonb_build_object('component','visual_content','visual_tier',
          CASE v_visual_tier_code WHEN 'bw_visual_high' THEN 'HIGH' ELSE 'LOW' END));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
    IF v_page.analysis_payload->>'logo_state'='DETECTED' THEN
      SELECT rate_record.id,rate_record.amount,rate_record.is_provisional INTO v_rate
      FROM public.document_print_rates AS rate_record JOIN public.coverage_tiers AS tier_record ON tier_record.id=rate_record.coverage_tier_id
      WHERE rate_record.service_code='bw_print' AND rate_record.paper_size IS NULL AND rate_record.is_active
        AND tier_record.tier_code='bw_logo' AND tier_record.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,
        document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'document_page','bw_print',v_page.id,v_rate.id,
        pg_catalog.format('%s - Page %s - Logo',v_page.original_file_name,v_page.page_number),
        v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','logo'));
      v_provisional := v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM public.submission_finishing_items AS finishing_record
    WHERE finishing_record.submission_id=p_submission_id
      AND NOT EXISTS (
        SELECT 1 FROM public.finishing_rates AS rate_record
        WHERE rate_record.finishing_code=finishing_record.finishing_code
          AND rate_record.is_active
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing rate is unavailable' USING ERRCODE='55000';
  END IF;

  FOR v_rate IN
    SELECT finishing_record.*,rate_record.id AS rate_id,rate_record.amount,rate_record.is_provisional
    FROM public.submission_finishing_items AS finishing_record
    JOIN public.finishing_rates AS rate_record ON rate_record.finishing_code=finishing_record.finishing_code AND rate_record.is_active
    WHERE finishing_record.submission_id=p_submission_id ORDER BY finishing_record.id
  LOOP
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,finishing_rate_id,
      description,quantity,unit_amount,is_provisional_snapshot,metadata)
    VALUES(p_submission_id,v_rate.finishing_code::public.cost_item_type,'bw_print',v_rate.rate_id,
      CASE v_rate.finishing_code WHEN 'staple' THEN 'Staple' WHEN 'folder' THEN 'Folder'
        ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number) END,
      v_rate.quantity,v_rate.amount,v_rate.is_provisional,
      pg_catalog.jsonb_build_object('target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number));
    v_provisional := v_provisional OR v_rate.is_provisional;
  END LOOP;

  SELECT COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type='document_page'),0),
         COALESCE(pg_catalog.sum(line_amount) FILTER (WHERE item_type IN ('staple','folder','lamination')),0)
  INTO v_page_subtotal,v_finishing_total FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'file_id',file_record.id,'file_sequence',file_record.file_sequence,'page_number',page_record.page_number,
    'tier_code',page_record.tier_code_snapshot,'tier_name',page_record.tier_name_snapshot,
    'black_coverage_pct',page_record.black_coverage_pct,'analysis_payload',page_record.analysis_payload
  ) ORDER BY file_record.file_sequence,page_record.page_number)
  INTO v_pages_snapshot FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
  JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id WHERE file_record.submission_id=p_submission_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(finishing_record) ORDER BY finishing_record.id),'[]'::jsonb)
  INTO v_finishing_snapshot FROM public.submission_finishing_items AS finishing_record WHERE finishing_record.submission_id=p_submission_id;

  UPDATE public.order_submissions SET total_pages=v_total_pages,subtotal_amount=v_page_subtotal,
    finishing_amount=v_finishing_total,addon_amount=0,total_amount=v_page_subtotal+v_finishing_total,
    uses_provisional_configuration=v_provisional,
    calculation_snapshot=pg_catalog.jsonb_build_object('version',2,'calculated_at',pg_catalog.clock_timestamp(),
      'service_code','bw_print','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,
      'copies',v_submission.quantity,'total_pages_per_copy',v_total_pages,'files',v_files_snapshot,
      'page_analyses',v_pages_snapshot,'finishing_items',v_finishing_snapshot,
      'subtotal_amount',v_page_subtotal,'finishing_amount',v_finishing_total,'total_amount',v_page_subtotal+v_finishing_total)
  WHERE id=p_submission_id;
  RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
END;
$function$;

CREATE FUNCTION public.proceed_registered_customer_bw_print_submission(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE v_submission public.order_submissions%ROWTYPE; v_items numeric(12,2);
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id
    AND customer_id=public.current_profile_id() AND service_code='bw_print' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W submission is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_submission.status='payment_pending' AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
  END IF;
  PERFORM public.calculate_registered_customer_bw_print_cost(p_submission_id);
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
  SELECT pg_catalog.sum(line_amount) INTO v_items FROM public.submission_cost_items WHERE submission_id=p_submission_id AND service_code='bw_print';
  IF v_submission.status<>'draft' OR v_submission.configuration_locked_at IS NOT NULL
     OR v_submission.total_amount<=0 OR v_items IS DISTINCT FROM v_submission.total_amount THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed' USING ERRCODE='55000';
  END IF;
  UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=pg_catalog.clock_timestamp(),
    calculation_snapshot=calculation_snapshot||pg_catalog.jsonb_build_object('locked_at',pg_catalog.clock_timestamp(),'locked_total_amount',total_amount)
  WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W submission changed concurrently' USING ERRCODE='40001'; END IF;
  RETURN public.get_registered_customer_bw_print_cost_preview(p_submission_id);
END;
$function$;

-- Generalize the already protected payment functions to the two implemented
-- Registered-Customer verticals without changing their security boundary.
-- These existing functions are owned by the isolated Registered-order owner.
-- Use the repository's temporary, non-inherited SET ROLE pattern so PostgreSQL
-- permits replacement, then remove both migration-time capabilities below.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_or_create_registered_customer_paymongo_payment(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_customer_id uuid; v_submission public.order_submissions%ROWTYPE; v_payment public.payments%ROWTYPE; v_service_name text;
BEGIN
  v_customer_id:=public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer_id
    AND guest_session_id IS NULL AND order_type='registered' AND service_code IN ('book_binding','bw_print');
  IF NOT FOUND OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<=0 THEN RAISE EXCEPTION 'SwiftPress submission is not eligible for payment' USING ERRCODE='55000'; END IF;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code AND is_active;
  SELECT * INTO v_payment FROM public.payments WHERE submission_id=p_submission_id AND method='gcash_online' AND status='pending' ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN
    INSERT INTO public.payments(submission_id,branch_id,method,amount,provider,idempotency_key,metadata)
    VALUES(p_submission_id,v_submission.branch_id,'gcash_online',v_submission.total_amount,'paymongo',
      'paymongo-checkout:'||p_submission_id::text||':'||pg_catalog.gen_random_uuid()::text,
      pg_catalog.jsonb_build_object('provider_api_version','v2')) RETURNING * INTO v_payment;
  ELSIF v_payment.amount<>v_submission.total_amount OR v_payment.branch_id<>v_submission.branch_id OR v_payment.provider<>'paymongo' THEN RAISE EXCEPTION 'SwiftPress pending payment is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'submission_id',v_payment.submission_id,
    'service_code',v_submission.service_code,'service_display_name',v_service_name,'amount',v_payment.amount,
    'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,
    'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,
    'checkout_url',v_payment.metadata->>'checkout_url');
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',submission_record.id,'submission_status',submission_record.status,
    'total_amount',submission_record.total_amount,'payment_id',payment_record.id,'payment_status',payment_record.status,
    'provider_reference',payment_record.provider_reference,'order_id',order_record.id,'order_reference',order_record.order_reference,'order_status',order_record.status)
  INTO v_result FROM public.order_submissions AS submission_record
  LEFT JOIN LATERAL(SELECT * FROM public.payments WHERE submission_id=submission_record.id ORDER BY created_at DESC LIMIT 1) AS payment_record ON true
  LEFT JOIN public.orders AS order_record ON order_record.id=payment_record.order_id
  WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id()
    AND submission_record.order_type='registered' AND submission_record.service_code IN ('book_binding','bw_print')
    AND submission_record.status IN ('payment_pending','converted');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress payment state is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

-- Keep finalization atomic and service-generic for implemented Registered orders.
CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(
  p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,p_amount_centavos bigint,
  p_paid_at timestamptz,p_event_id text,p_livemode boolean
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_payment public.payments%ROWTYPE; v_submission public.order_submissions%ROWTYPE; v_order_id uuid;
  v_order_reference text; v_queue_position integer; v_customer_name text; v_service_name text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501'; END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$' OR p_provider_payment_id!~'^pay_[A-Za-z0-9]+$'
    OR p_amount_centavos<=0 OR p_paid_at IS NULL OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id)='' THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_payment.status='successful' THEN SELECT id,order_reference INTO v_order_id,v_order_reference FROM public.orders WHERE id=v_payment.order_id;
    RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',true); END IF;
  IF v_payment.status<>'pending' OR v_payment.method<>'gcash_online' OR v_payment.provider<>'paymongo' OR v_payment.provider_reference<>p_checkout_session_id THEN RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=v_payment.submission_id FOR UPDATE;
  IF NOT FOUND OR v_submission.order_type<>'registered' OR v_submission.guest_session_id IS NOT NULL
    OR v_submission.service_code NOT IN ('book_binding','bw_print') OR v_submission.status<>'payment_pending'
    OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<>v_payment.amount
    OR (v_submission.total_amount*100)::bigint<>p_amount_centavos OR v_submission.branch_id<>v_payment.branch_id THEN RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment' USING ERRCODE='55000'; END IF;
  SELECT full_name INTO v_customer_name FROM public.profiles WHERE id=v_submission.customer_id AND role='customer' AND is_active;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code;
  IF v_customer_name IS NULL OR v_service_name IS NULL THEN RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable' USING ERRCODE='55000'; END IF;
  v_order_id:=pg_catalog.gen_random_uuid(); v_order_reference:='ORD-'||pg_catalog.to_char(pg_catalog.clock_timestamp(),'YYYY')||'-'||pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(v_order_id::text,'-',''),1,8));
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at)
  VALUES(v_order_id,v_order_reference,v_submission.id,v_submission.branch_id,v_submission.customer_id,v_submission.service_code,'registered','confirmed','standard',v_submission.quantity,v_submission.paper_size,v_submission.total_pages,v_submission.total_amount,v_submission.uses_provisional_configuration,v_customer_name,v_service_name,
    v_submission.calculation_snapshot||pg_catalog.jsonb_build_object('cost_items',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(cost_record) ORDER BY cost_record.id) FROM public.submission_cost_items AS cost_record WHERE cost_record.submission_id=v_submission.id)),p_paid_at,p_paid_at);
  UPDATE public.order_files SET order_id=v_order_id WHERE submission_id=v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at) VALUES(v_order_id,NULL,'confirmed','payment_gateway','Authoritative PayMongo payment confirmation',p_paid_at);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_submission.branch_id::text||':standard',0));
  SELECT COALESCE(pg_catalog.max(position),0)+1 INTO v_queue_position FROM public.queue_entries WHERE branch_id=v_submission.branch_id AND queue_lane='standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES(v_order_id,v_submission.branch_id,'standard',v_queue_position,p_paid_at);
  UPDATE public.payments SET status='successful',order_id=v_order_id,paid_at=p_paid_at,metadata=metadata||pg_catalog.jsonb_build_object('provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,'livemode',p_livemode,'verified_at',pg_catalog.clock_timestamp()) WHERE id=v_payment.id;
  UPDATE public.order_submissions SET status='converted' WHERE id=v_submission.id;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_submission.customer_id,v_order_id,'confirmed','Order confirmed',
    pg_catalog.format('Your %s order has been paid and added to the Standard queue.',v_service_name),pg_catalog.jsonb_build_object('order_reference',v_order_reference));
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',false);
END;
$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_setup integer; v_unit integer; v_finishing integer := 0;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND OR v_order.queue_lane<>'standard' THEN RETURN NULL; END IF;
  SELECT maximum_duration_seconds INTO v_setup FROM public.etc_baselines WHERE is_active AND baseline_type='service_setup'
    AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis='per_order'
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;
  SELECT maximum_duration_seconds INTO v_unit FROM public.etc_baselines WHERE is_active AND baseline_type='service_per_page'
    AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis IN ('per_page','per_piece')
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;
  IF v_setup IS NULL OR v_unit IS NULL OR v_order.total_pages IS NULL THEN RETURN NULL; END IF;
  SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
    WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds*finishing_record.quantity ELSE 0 END),0)::integer
  INTO v_finishing FROM public.submission_finishing_items AS finishing_record
  JOIN LATERAL(SELECT * FROM public.etc_baselines WHERE is_active AND baseline_type='finishing'
    AND finishing_code=finishing_record.finishing_code AND queue_lane='standard' AND calculation_mode='queue_based'
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1) AS baseline_record ON true
  WHERE finishing_record.submission_id=v_order.submission_id;
  RETURN v_setup+(v_unit*v_order.total_pages*v_order.quantity)+v_finishing;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_order_detail(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress order details require an active Registered Customer profile' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'id',order_record.id,'order_reference',order_record.order_reference,'status',order_record.status,
    'service_code',order_record.service_code,'service_display_name',order_record.service_display_name_snapshot,
    'branch_name',branch_record.name,'quantity',order_record.quantity,'paper_size',order_record.paper_size,
    'total_pages',order_record.total_pages,'total_amount',order_record.total_amount,'created_at',order_record.created_at,
    'confirmed_at',order_record.confirmed_at,'processing_started_at',order_record.processing_started_at,
    'ready_at',order_record.ready_at,'completed_at',order_record.completed_at,
    'estimate',CASE WHEN estimate_record.order_id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object(
      'status',estimate_record.status,'earliest_ready_at',estimate_record.earliest_ready_at,
      'latest_ready_at',estimate_record.latest_ready_at,'unavailable_reason',estimate_record.unavailable_reason) END,
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',file_record.id,'original_file_name',file_record.original_file_name,
      'page_count',file_record.page_count,'created_at',file_record.created_at) ORDER BY file_record.file_sequence)
      FROM public.order_files AS file_record WHERE file_record.order_id=order_record.id),'[]'::jsonb),
    'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'from_status',history_record.from_status,'to_status',history_record.to_status,
      'changed_at',history_record.changed_at,'reason',history_record.reason) ORDER BY history_record.changed_at)
      FROM public.order_status_history AS history_record WHERE history_record.order_id=order_record.id),'[]'::jsonb),
    'cost_items',COALESCE(order_record.pricing_snapshot->'cost_items','[]'::jsonb),
    'page_analyses',COALESCE(order_record.pricing_snapshot->'page_analyses','[]'::jsonb),
    'finishing_items',COALESCE(order_record.pricing_snapshot->'finishing_items','[]'::jsonb)
  ) INTO v_result FROM public.orders AS order_record
  JOIN public.branches AS branch_record ON branch_record.id=order_record.branch_id
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id=order_record.id
  WHERE order_record.id=p_order_id AND order_record.customer_id=public.current_profile_id()
    AND order_record.order_type='registered';
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;
$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

CREATE FUNCTION public.get_branch_bw_print_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  v_branch_id:=public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',order_record.id,'order_reference',order_record.order_reference,
    'customer_name',order_record.customer_display_name_snapshot,'status',order_record.status,'quantity',order_record.quantity,
    'total_pages',order_record.total_pages,'paper_size',order_record.paper_size,'position',queue_record.position,
    'earliest_ready_at',estimate_record.earliest_ready_at) ORDER BY CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,queue_record.position NULLS FIRST),'[]'::jsonb)
  INTO v_result FROM public.orders AS order_record LEFT JOIN public.queue_entries AS queue_record ON queue_record.order_id=order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id=order_record.id
  WHERE order_record.branch_id=v_branch_id AND order_record.service_code='bw_print' AND order_record.queue_lane='standard'
    AND order_record.status IN ('confirmed','processing','ready_for_claiming');
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.start_next_bw_print_order(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_branch_id uuid; v_expected uuid; v_now timestamptz:=pg_catalog.clock_timestamp(); v_duration integer;
  v_walk_in_streak integer:=0; v_recent record;
BEGIN
  v_branch_id:=public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_branch_id::text||':standard',0));
  IF EXISTS(SELECT 1 FROM public.orders WHERE branch_id=v_branch_id AND queue_lane='standard' AND status='processing') THEN RAISE EXCEPTION 'SwiftPress Standard lane already has a Processing order' USING ERRCODE='55000'; END IF;
  FOR v_recent IN SELECT order_type FROM public.orders WHERE branch_id=v_branch_id AND queue_lane='standard'
    AND processing_started_at IS NOT NULL ORDER BY processing_started_at DESC LIMIT 5
  LOOP EXIT WHEN v_recent.order_type<>'walk_in'; v_walk_in_streak:=v_walk_in_streak+1; END LOOP;
  IF v_walk_in_streak>=5 AND EXISTS(SELECT 1 FROM public.queue_entries AS queue_record JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard' AND queue_record.removed_at IS NULL AND order_record.status='confirmed' AND order_record.order_type='registered') THEN
    SELECT queue_record.order_id INTO v_expected FROM public.queue_entries AS queue_record JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard' AND queue_record.removed_at IS NULL AND order_record.status='confirmed' AND order_record.order_type='registered'
    ORDER BY queue_record.position LIMIT 1 FOR UPDATE OF queue_record;
  ELSE
    SELECT queue_record.order_id INTO v_expected FROM public.queue_entries AS queue_record JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
    WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard' AND queue_record.removed_at IS NULL AND order_record.status='confirmed'
    ORDER BY CASE WHEN order_record.order_type='walk_in' THEN 0 ELSE 1 END,queue_record.position LIMIT 1 FOR UPDATE OF queue_record;
  END IF;
  IF v_expected IS NULL OR v_expected<>p_order_id THEN RAISE EXCEPTION 'Only the next eligible Standard order may start Processing' USING ERRCODE='55000'; END IF;
  PERFORM 1 FROM public.orders WHERE id=p_order_id AND branch_id=v_branch_id AND service_code='bw_print' AND status='confirmed' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W order is unavailable' USING ERRCODE='P0002'; END IF;
  UPDATE public.orders SET status='processing',processing_started_at=v_now WHERE id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'confirmed','processing','admin',public.current_profile_id(),'Production started',v_now);
  UPDATE public.queue_entries SET removed_at=v_now,removal_reason='processing_started' WHERE order_id=p_order_id AND removed_at IS NULL;
  UPDATE public.queue_entries SET position=position+1000000
  WHERE branch_id=v_branch_id AND queue_lane='standard' AND removed_at IS NULL;
  WITH normalized AS(SELECT id,pg_catalog.row_number() OVER(ORDER BY position)::integer AS next_position FROM public.queue_entries WHERE branch_id=v_branch_id AND queue_lane='standard' AND removed_at IS NULL)
  UPDATE public.queue_entries AS queue_record SET position=normalized.next_position FROM normalized WHERE normalized.id=queue_record.id;
  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id); v_duration:=public.swiftpress_order_duration_seconds(p_order_id);
  IF v_duration IS NOT NULL THEN INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,earliest_ready_at,latest_ready_at,calculation_snapshot,calculated_at)
    VALUES(p_order_id,v_branch_id,'standard','queue_based','available',0,v_duration,v_now+pg_catalog.make_interval(secs=>v_duration),v_now+pg_catalog.make_interval(secs=>v_duration),pg_catalog.jsonb_build_object('job_duration_seconds',v_duration),v_now)
    ON CONFLICT(order_id) DO UPDATE SET status='available',queue_wait_seconds=0,job_duration_seconds=v_duration,earliest_ready_at=EXCLUDED.earliest_ready_at,latest_ready_at=EXCLUDED.latest_ready_at,unavailable_reason=NULL,calculation_snapshot=EXCLUDED.calculation_snapshot,calculated_at=v_now;
  ELSE
    INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,unavailable_reason,calculation_snapshot,calculated_at)
    VALUES(p_order_id,v_branch_id,'standard','queue_based','unavailable',0,0,'missing_etc_baseline','{}'::jsonb,v_now)
    ON CONFLICT(order_id) DO UPDATE SET status='unavailable',queue_wait_seconds=0,job_duration_seconds=0,
      earliest_ready_at=NULL,latest_ready_at=NULL,unavailable_reason='missing_etc_baseline',calculation_snapshot='{}'::jsonb,calculated_at=v_now;
  END IF;
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','processing');
END;
$function$;

CREATE FUNCTION public.mark_bw_print_order_ready(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_now timestamptz:=pg_catalog.clock_timestamp(); v_token text; v_hash text; v_fingerprint text; v_key text;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id AND status='processing' AND service_code='bw_print' FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress Ready transition is unavailable' USING ERRCODE='42501'; END IF;
  v_key:=pg_catalog.current_setting('app.settings.jwt_secret',true); IF v_key IS NULL OR pg_catalog.length(v_key)<32 THEN RAISE EXCEPTION 'SwiftPress claim-token encryption is not configured' USING ERRCODE='55000'; END IF;
  v_token:=pg_catalog.lpad((100000+((('x'||pg_catalog.encode(extensions.gen_random_bytes(4),'hex'))::bit(32)::bigint%900000)))::text,6,'0');
  v_hash:=extensions.crypt(v_token,extensions.gen_salt('bf',10)); v_fingerprint:=pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token,'sha256'),'hex'),1,12);
  UPDATE public.orders SET status='ready_for_claiming',ready_at=v_now WHERE id=p_order_id; DELETE FROM public.order_estimates WHERE order_id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'processing','ready_for_claiming','admin',public.current_profile_id(),'Production completed',v_now);
  INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
  VALUES(p_order_id,1,'active',v_hash,pg_catalog.encode(extensions.pgp_sym_encrypt(v_token,v_key,'cipher-algo=aes256,compress-algo=0'),'base64'),v_fingerprint,public.current_profile_id());
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'ready_for_claiming','Order ready for claiming','Your B&W Print order is ready. Open the order to view your secure claim PIN.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','ready_for_claiming');
END;
$function$;

CREATE FUNCTION public.release_bw_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint; v_rule record;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_has_paper boolean:=false; v_has_toner boolean:=false; v_has_finishing boolean:=false;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'bw_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress B&W order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','bw_print'),v_now) RETURNING id INTO v_release_id;
  FOR v_rule IN SELECT usage_record.*,inventory_record.code FROM public.inventory_usage_rules AS usage_record JOIN public.inventory_items AS inventory_record ON inventory_record.id=usage_record.inventory_item_id
    WHERE usage_record.service_code='bw_print' AND usage_record.is_active AND inventory_record.is_active
      AND (usage_record.paper_size IS NULL OR usage_record.paper_size=v_order.paper_size)
      AND (usage_record.finishing_code IS NULL OR EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code=usage_record.finishing_code))
    ORDER BY usage_record.inventory_item_id
  LOOP
    IF v_rule.code='black_toner_yield' THEN
      v_has_toner:=true;
      SELECT pg_catalog.round(pg_catalog.sum(page_record.black_coverage_pct)/5.0*v_order.quantity,4) INTO v_required
      FROM public.file_page_analyses AS page_record JOIN public.file_analyses AS analysis_record ON analysis_record.id=page_record.file_analysis_id
      JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id WHERE file_record.order_id=p_order_id;
    ELSIF v_rule.finishing_code='staple' THEN v_has_finishing:=true; v_required:=v_order.quantity*v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code='lamination' THEN v_has_finishing:=true; SELECT pg_catalog.sum(quantity)*v_rule.quantity_per_unit INTO v_required FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code='lamination';
    ELSIF v_rule.consumption_basis='per_printed_page' THEN v_has_paper:=true; v_required:=v_order.total_pages*v_order.quantity*v_rule.quantity_per_unit;
    ELSE RAISE EXCEPTION 'SwiftPress B&W inventory rule is unsupported' USING ERRCODE='55000'; END IF;
    IF v_required IS NULL OR v_required<0 THEN RAISE EXCEPTION 'SwiftPress B&W inventory requirement is invalid' USING ERRCODE='55000'; END IF;
    IF v_required=0 THEN CONTINUE; END IF;
    SELECT quantity_on_hand INTO v_before FROM public.branch_inventory WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id FOR UPDATE;
    IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_rule.code USING ERRCODE='23514'; END IF;
    v_after:=v_before-v_required; UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id;
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES(v_order.branch_id,v_rule.inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_rule.inventory_item_id::text,'B&W Print order release',pg_catalog.jsonb_build_object('usage_rule_id',v_rule.id,'is_provisional',v_rule.is_provisional));
  END LOOP;
  IF NOT v_has_paper OR NOT v_has_toner OR (
    EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code IN('staple','lamination'))
    AND NOT v_has_finishing
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W inventory configuration is unavailable' USING ERRCODE='55000';
  END IF;
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your B&W Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_registered_customer_bw_print_configuration(uuid),
  public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb),
  public.get_registered_customer_bw_print_analysis_results(uuid),
  public.get_registered_customer_bw_print_cost_preview(uuid),
  public.calculate_registered_customer_bw_print_cost(uuid),
  public.proceed_registered_customer_bw_print_submission(uuid),
  public.get_branch_bw_print_queue(),
  public.start_next_bw_print_order(uuid),
  public.mark_bw_print_order_ready(uuid),
  public.release_bw_print_order(uuid,text,public.verification_method)
FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION
  public.get_registered_customer_bw_print_configuration(uuid),
  public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb),
  public.get_registered_customer_bw_print_analysis_results(uuid),
  public.get_registered_customer_bw_print_cost_preview(uuid),
  public.calculate_registered_customer_bw_print_cost(uuid),
  public.proceed_registered_customer_bw_print_submission(uuid),
  public.get_branch_bw_print_queue(),
  public.start_next_bw_print_order(uuid),
  public.mark_bw_print_order_ready(uuid),
  public.release_bw_print_order(uuid,text,public.verification_method)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_registered_customer_bw_print_configuration(uuid) OWNER TO swiftpress_customer_configuration_owner;
ALTER FUNCTION public.set_registered_customer_bw_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb) OWNER TO swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_registered_customer_bw_print_analysis_results(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_bw_print_cost_preview(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.calculate_registered_customer_bw_print_cost(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.proceed_registered_customer_bw_print_submission(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_branch_bw_print_queue() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.start_next_bw_print_order(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.mark_bw_print_order_ready(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.release_bw_print_order(uuid,text,public.verification_method) OWNER TO swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
