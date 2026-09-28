BEGIN;

DO $guard$
DECLARE r pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT * INTO r FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_super_admin_configuration_owner';
  IF NOT FOUND THEN
    CREATE ROLE swiftpress_super_admin_configuration_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
  ELSIF r.rolcanlogin OR r.rolinherit OR r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolbypassrls THEN
    RAISE EXCEPTION 'Unsafe configuration owner' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members m WHERE m.member = 'swiftpress_super_admin_configuration_owner'::pg_catalog.regrole OR (m.roleid = 'swiftpress_super_admin_configuration_owner'::pg_catalog.regrole AND (m.member <> 'postgres'::pg_catalog.regrole OR m.inherit_option OR m.set_option))) THEN
    RAISE EXCEPTION 'Unexpected configuration owner membership' USING ERRCODE = '55000';
  END IF;
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_class WHERE relnamespace = 'public'::pg_catalog.regnamespace AND relkind = 'r') <> 40 THEN
    RAISE EXCEPTION 'Unexpected public application table count' USING ERRCODE = '55000';
  END IF;
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)','swiftpress_book_binding_cost_owner'),
      ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)','swiftpress_bw_cost_owner'),
      ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)','swiftpress_colored_cost_owner'),
      ('public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)','swiftpress_photo_cost_owner'),
      ('public.proceed_registered_customer_colored_print_submission(uuid)','swiftpress_registered_order_owner')
    ) expected(signature,owner_name)
    LEFT JOIN pg_catalog.pg_proc p ON p.oid = pg_catalog.to_regprocedure(expected.signature)
    WHERE p.oid IS NULL OR pg_catalog.pg_get_userbyid(p.proowner) <> expected.owner_name OR NOT p.prosecdef OR p.provolatile <> 'v'
      OR p.proconfig <> ARRAY['search_path=pg_catalog','statement_timeout=60s']::text[] OR p.prorettype <> 'jsonb'::pg_catalog.regtype
  ) OR EXISTS (SELECT 1 FROM (VALUES ('swiftpress_function_owner'),('swiftpress_book_binding_cost_owner'),('swiftpress_bw_cost_owner'),('swiftpress_colored_cost_owner'),('swiftpress_photo_cost_owner'),('swiftpress_registered_order_owner')) owners(name) WHERE NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname=owners.name)) THEN
    RAISE EXCEPTION 'Proceed function security contract changed' USING ERRCODE = '55000';
  END IF;
END;
$guard$;

-- The base schema defines defaults but does not seed this singleton.
INSERT INTO public.shop_settings(id) VALUES (1) ON CONFLICT (id) DO NOTHING;

GRANT USAGE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
GRANT USAGE ON TYPE public.book_binding_block_policy TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,full_name) ON public.profiles TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,shop_name,tagline,logo_bucket,logo_object_path,show_pricing,currency_code,created_at,updated_at) ON public.shop_settings TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (shop_name,tagline,show_pricing) ON public.shop_settings TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (code,display_name,is_active,allows_registered_orders,allows_walk_in_orders,requires_afa,maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types,queue_lane,estimate_mode,is_provisional,provisional_note,sort_order) ON public.services TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.services TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,service_code,tier_code,display_name,trigger_type,minimum_coverage_pct,maximum_coverage_pct,sort_order,is_active,is_provisional) ON public.coverage_tiers TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_provisional) ON public.coverage_tiers TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) ON public.document_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) ON public.document_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.document_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional) ON public.book_binding_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional) ON public.book_binding_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.book_binding_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,code,category,display_name,description,included_quantity,default_material,configuration,is_orderable,is_active,is_provisional,sort_order) ON public.photo_print_options TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_provisional) ON public.photo_print_options TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,photo_option_id,material,amount,is_active,is_provisional) ON public.photo_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (photo_option_id,material,amount,is_active,is_provisional) ON public.photo_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.photo_print_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (code,display_name,charging_basis,is_active,sort_order) ON public.finishing_options TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active) ON public.finishing_options TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,finishing_code,amount,is_active,is_provisional) ON public.finishing_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (finishing_code,amount,is_active,is_provisional) ON public.finishing_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.finishing_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,measurement_unit,minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,minimum_billable_area_sq_ft,dimension_increment_ft,maximum_quantity,recommended_resolution_dpi,production_day_basis,is_provisional,updated_at) ON public.tarpaulin_settings TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,minimum_billable_area_sq_ft,dimension_increment_ft,maximum_quantity,recommended_resolution_dpi,is_provisional) ON public.tarpaulin_settings TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,code,short_side_ft,long_side_ft,area_sq_ft,display_label,is_active,is_provisional,sort_order) ON public.tarpaulin_sizes TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (code,short_side_ft,long_side_ft,display_label,is_active,is_provisional,sort_order) ON public.tarpaulin_sizes TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.tarpaulin_sizes TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,code,display_name,weight_oz,description,inventory_item_id,is_default,is_active,is_provisional) ON public.tarpaulin_materials TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_default,is_provisional) ON public.tarpaulin_materials TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) ON public.tarpaulin_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) ON public.tarpaulin_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.tarpaulin_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (code,display_name,description,charging_basis,is_default,is_active,is_provisional,sort_order) ON public.tarpaulin_addon_options TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.tarpaulin_addon_options TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional) ON public.tarpaulin_addon_rates TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional) ON public.tarpaulin_addon_rates TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.tarpaulin_addon_rates TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) ON public.etc_baselines TO swiftpress_super_admin_configuration_owner;
GRANT INSERT (baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) ON public.etc_baselines TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active,is_provisional) ON public.etc_baselines TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,service_code,inventory_item_id,tarpaulin_material_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,paper_size,coverage_tier_id,photo_option_id,photo_material,finishing_code,tarpaulin_addon_code) ON public.inventory_usage_rules TO swiftpress_super_admin_configuration_owner;
GRANT UPDATE (is_active) ON public.inventory_usage_rules TO swiftpress_super_admin_configuration_owner;
GRANT SELECT (id,is_active) ON public.inventory_items TO swiftpress_super_admin_configuration_owner;
CREATE POLICY inventory_usage_rules_sa3_material_select ON public.inventory_usage_rules FOR SELECT TO swiftpress_super_admin_configuration_owner USING (service_code = 'tarpaulin_printing' AND tarpaulin_material_id IS NOT NULL);
CREATE POLICY inventory_usage_rules_sa3_material_update ON public.inventory_usage_rules FOR UPDATE TO swiftpress_super_admin_configuration_owner USING (service_code = 'tarpaulin_printing' AND tarpaulin_material_id IS NOT NULL) WITH CHECK (service_code = 'tarpaulin_printing' AND tarpaulin_material_id IS NOT NULL);

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_user_role(),public.is_super_admin() TO swiftpress_super_admin_configuration_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

GRANT USAGE ON TYPE public.paper_size,public.photo_material,public.photo_option_category,public.coverage_trigger,
  public.finishing_charging_basis,public.tarpaulin_addon_charging_basis,public.day_basis,public.etc_baseline_type,
  public.queue_lane,public.estimate_mode,public.inventory_consumption_basis TO swiftpress_super_admin_configuration_owner;

CREATE FUNCTION public.get_super_admin_global_configuration() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $f$
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501'; END IF;
  IF (SELECT count(*) FROM public.shop_settings WHERE id=1) <> 1
     OR (SELECT count(*) FROM public.services WHERE code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')) <> 5
     OR (SELECT count(*) FROM public.tarpaulin_settings WHERE id=1) <> 1
     OR (SELECT count(*) FROM public.tarpaulin_materials WHERE is_active AND is_default) <> 1 THEN
    RAISE EXCEPTION 'Global configuration is inconsistent' USING ERRCODE='55000';
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'display_name',(SELECT full_name FROM public.profiles WHERE id=public.current_profile_id()),
    'shop_settings',(SELECT pg_catalog.to_jsonb(x) FROM (SELECT id,shop_name,tagline,logo_bucket,logo_object_path,show_pricing,currency_code,updated_at FROM public.shop_settings WHERE id=1) x),
    'services',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.sort_order,x.code),'[]'::jsonb) FROM (SELECT code,display_name,is_active,allows_registered_orders,allows_walk_in_orders,requires_afa,maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types,queue_lane,estimate_mode,is_provisional,provisional_note,sort_order FROM public.services) x),
    'coverage_tiers',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.service_code,x.sort_order,x.id),'[]'::jsonb) FROM (SELECT id,service_code,tier_code,display_name,trigger_type,minimum_coverage_pct,maximum_coverage_pct,sort_order,is_active,is_provisional FROM public.coverage_tiers) x),
    'document_print_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.service_code,x.paper_size,x.coverage_tier_id,x.id),'[]'::jsonb) FROM (SELECT id,service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional FROM public.document_print_rates WHERE is_active) x),
    'book_binding_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.paper_size,x.id),'[]'::jsonb) FROM (SELECT id,paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional FROM public.book_binding_rates WHERE is_active) x),
    'photo_print_options',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.sort_order,x.id),'[]'::jsonb) FROM (SELECT id,code,category,display_name,description,included_quantity,default_material,configuration,is_orderable,is_active,is_provisional,sort_order FROM public.photo_print_options) x),
    'photo_print_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.photo_option_id,x.material,x.id),'[]'::jsonb) FROM (SELECT id,photo_option_id,material,amount,is_active,is_provisional FROM public.photo_print_rates WHERE is_active) x),
    'finishing_options',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.sort_order,x.code),'[]'::jsonb) FROM (SELECT code,display_name,charging_basis,is_active,sort_order FROM public.finishing_options) x),
    'finishing_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.finishing_code,x.id),'[]'::jsonb) FROM (SELECT id,finishing_code,amount,is_active,is_provisional FROM public.finishing_rates WHERE is_active) x),
    'tarpaulin_settings',(SELECT pg_catalog.to_jsonb(x) FROM (SELECT id,measurement_unit,minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,minimum_billable_area_sq_ft,dimension_increment_ft,maximum_quantity,recommended_resolution_dpi,production_day_basis,is_provisional,updated_at FROM public.tarpaulin_settings WHERE id=1) x),
    'tarpaulin_sizes',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.sort_order,x.id),'[]'::jsonb) FROM (SELECT id,code,short_side_ft,long_side_ft,area_sq_ft,display_label,is_active,is_provisional,sort_order FROM public.tarpaulin_sizes) x),
    'tarpaulin_materials',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.code,x.id),'[]'::jsonb) FROM (SELECT id,code,display_name,weight_oz,description,inventory_item_id,is_default,is_active,is_provisional FROM public.tarpaulin_materials) x),
    'tarpaulin_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.tarpaulin_size_id,x.tarpaulin_material_id,x.id),'[]'::jsonb) FROM (SELECT id,tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note FROM public.tarpaulin_rates WHERE is_active) x),
    'tarpaulin_addon_options',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.sort_order,x.code),'[]'::jsonb) FROM (SELECT code,display_name,description,charging_basis,is_default,is_active,is_provisional,sort_order FROM public.tarpaulin_addon_options) x),
    'tarpaulin_addon_rates',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.addon_code,x.id),'[]'::jsonb) FROM (SELECT id,addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional FROM public.tarpaulin_addon_rates WHERE is_active) x),
    'etc_baselines',(SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.baseline_code,x.id),'[]'::jsonb) FROM (SELECT id,baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional FROM public.etc_baselines WHERE branch_id IS NULL AND is_active) x),
    'provisional_summary',pg_catalog.jsonb_build_object(
      'services',(SELECT count(*) FROM public.services WHERE is_provisional),
      'coverage_tiers',(SELECT count(*) FROM public.coverage_tiers WHERE is_provisional),
      'document_print_rates',(SELECT count(*) FROM public.document_print_rates WHERE is_active AND is_provisional),
      'book_binding_rates',(SELECT count(*) FROM public.book_binding_rates WHERE is_active AND is_provisional),
      'photo_print_options',(SELECT count(*) FROM public.photo_print_options WHERE is_provisional),
      'photo_print_rates',(SELECT count(*) FROM public.photo_print_rates WHERE is_active AND is_provisional),
      'finishing_rates',(SELECT count(*) FROM public.finishing_rates WHERE is_active AND is_provisional),
      'tarpaulin_settings',(SELECT count(*) FROM public.tarpaulin_settings WHERE id=1 AND is_provisional),
      'tarpaulin_sizes',(SELECT count(*) FROM public.tarpaulin_sizes WHERE is_provisional),
      'tarpaulin_materials',(SELECT count(*) FROM public.tarpaulin_materials WHERE is_provisional),
      'tarpaulin_rates',(SELECT count(*) FROM public.tarpaulin_rates WHERE is_active AND is_provisional),
      'tarpaulin_addon_options',(SELECT count(*) FROM public.tarpaulin_addon_options WHERE is_provisional),
      'tarpaulin_addon_rates',(SELECT count(*) FROM public.tarpaulin_addon_rates WHERE is_active AND is_provisional),
      'etc_baselines',(SELECT count(*) FROM public.etc_baselines WHERE branch_id IS NULL AND is_active AND is_provisional)
    )
  );
END;$f$;

CREATE FUNCTION public.update_super_admin_shop_settings(p_shop_name text,p_tagline text,p_show_pricing boolean,p_expected_updated_at timestamptz) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_updated_at timestamptz;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_shop_name IS NULL OR length(pg_catalog.btrim(p_shop_name)) NOT BETWEEN 1 AND 200 OR p_tagline IS NULL OR length(pg_catalog.btrim(p_tagline)) > 500 OR p_show_pricing IS NULL OR p_expected_updated_at IS NULL THEN RAISE EXCEPTION 'Invalid shop settings' USING ERRCODE='22023'; END IF;
  SELECT updated_at INTO v_updated_at FROM public.shop_settings WHERE id=1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Shop settings missing' USING ERRCODE='55000'; END IF;
  IF v_updated_at IS DISTINCT FROM p_expected_updated_at THEN RAISE EXCEPTION 'Shop settings changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.shop_settings SET shop_name=pg_catalog.btrim(p_shop_name),tagline=pg_catalog.btrim(p_tagline),show_pricing=p_show_pricing WHERE id=1;
END;$f$;

CREATE FUNCTION public.set_super_admin_service_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid service activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.services WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Service missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Service changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.services SET is_active=p_target WHERE code=p_code; END IF;
END;$f$;

CREATE FUNCTION public.replace_super_admin_document_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_tier text;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid rate' USING ERRCODE='22023'; END IF;
  SELECT service_code,paper_size,coverage_tier_id INTO v_row FROM public.document_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Rate changed; refresh and retry' USING ERRCODE='40001'; END IF;
  SELECT tier_code INTO v_tier FROM public.coverage_tiers WHERE id=v_row.coverage_tier_id;
  IF v_tier IN ('bw_blank','bw_logo','colored_blank') THEN RAISE EXCEPTION 'Fixed document rate cannot be replaced' USING ERRCODE='55000'; END IF;
  UPDATE public.document_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) VALUES(v_row.service_code,v_row.paper_size,v_row.coverage_tier_id,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.replace_super_admin_book_binding_rate(p_id uuid,p_base_page_limit integer,p_base_amount numeric,p_additional_block_pages integer,p_additional_block_amount numeric,p_policy public.book_binding_block_policy,p_title_line_threshold smallint,p_name_count_threshold smallint,p_cover_surcharge_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_base_page_limit IS NULL OR p_base_amount IS NULL OR p_additional_block_pages IS NULL OR p_additional_block_amount IS NULL OR p_policy IS NULL OR p_title_line_threshold IS NULL OR p_name_count_threshold IS NULL OR p_cover_surcharge_amount IS NULL OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Book Binding rule' USING ERRCODE='22023'; END IF;
  SELECT paper_size INTO v_row FROM public.book_binding_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Book Binding rule changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.book_binding_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.book_binding_rates(paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional) VALUES(v_row.paper_size,p_base_page_limit,p_base_amount,p_additional_block_pages,p_additional_block_amount,p_policy,p_title_line_threshold,p_name_count_threshold,p_cover_surcharge_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.replace_super_admin_photo_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Photo rate' USING ERRCODE='22023'; END IF;
  SELECT photo_option_id,material INTO v_row FROM public.photo_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Photo rate changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.photo_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.photo_print_rates(photo_option_id,material,amount,is_active,is_provisional) VALUES(v_row.photo_option_id,v_row.material,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.set_super_admin_finishing_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('staple','folder','lamination') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid finishing activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.finishing_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing option missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Finishing option changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.finishing_rates WHERE finishing_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active finishing rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.finishing_options SET is_active=p_target WHERE code=p_code; END IF;
END;$f$;

CREATE FUNCTION public.replace_super_admin_finishing_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid finishing rate' USING ERRCODE='22023'; END IF;
  SELECT finishing_code INTO v_row FROM public.finishing_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing rate changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.finishing_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES(v_row.finishing_code,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.swiftpress_validate_tarpaulin_rate_matrix(p_rates jsonb,p_axis text) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_count integer;v_expected integer;
BEGIN
  IF p_axis NOT IN ('material_id','size_id') OR p_rates IS NULL OR pg_catalog.jsonb_typeof(p_rates)<>'array' THEN RAISE EXCEPTION 'Invalid Tarpaulin rate matrix' USING ERRCODE='22023'; END IF;
  SELECT count(*) INTO v_count FROM pg_catalog.jsonb_array_elements(p_rates);
  IF p_axis='material_id' THEN SELECT count(*) INTO v_expected FROM public.tarpaulin_materials WHERE is_active;
  ELSE SELECT count(*) INTO v_expected FROM public.tarpaulin_sizes WHERE is_active; END IF;
  IF v_count<>v_expected OR v_expected=0 THEN RAISE EXCEPTION 'Incomplete Tarpaulin rate matrix' USING ERRCODE='22023'; END IF;
  IF EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_array_elements(p_rates) e(value)
    WHERE pg_catalog.jsonb_typeof(e.value)<>'object'
      OR pg_catalog.jsonb_typeof(e.value->p_axis)<>'string'
      OR (e.value->>p_axis) !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR pg_catalog.jsonb_typeof(e.value->'amount')<>'number'
      OR (e.value->>'amount')::numeric<=0
      OR pg_catalog.jsonb_typeof(e.value->'is_provisional')<>'boolean'
  ) THEN RAISE EXCEPTION 'Invalid Tarpaulin rate matrix entry' USING ERRCODE='22023'; END IF;
  IF (SELECT count(DISTINCT (e.value->>p_axis)::uuid) FROM pg_catalog.jsonb_array_elements(p_rates) e(value))<>v_count THEN RAISE EXCEPTION 'Duplicate Tarpaulin rate matrix entry' USING ERRCODE='22023'; END IF;
  IF p_axis='material_id' AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_rates) e(value) LEFT JOIN public.tarpaulin_materials m ON m.id=(e.value->>p_axis)::uuid AND m.is_active WHERE m.id IS NULL) THEN RAISE EXCEPTION 'Unknown Tarpaulin material' USING ERRCODE='22023'; END IF;
  IF p_axis='size_id' AND EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(p_rates) e(value) LEFT JOIN public.tarpaulin_sizes s ON s.id=(e.value->>p_axis)::uuid AND s.is_active WHERE s.id IS NULL) THEN RAISE EXCEPTION 'Unknown Tarpaulin size' USING ERRCODE='22023'; END IF;
END;$f$;

CREATE FUNCTION public.update_super_admin_tarpaulin_settings(p_min_short numeric,p_min_long numeric,p_max_short numeric,p_max_long numeric,p_min_area numeric,p_increment numeric,p_max_quantity integer,p_dpi integer,p_expected_updated_at timestamptz) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_updated_at timestamptz;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_min_short IS NULL OR p_min_long IS NULL OR p_max_short IS NULL OR p_max_long IS NULL OR p_min_area IS NULL OR p_increment IS NULL OR p_max_quantity IS NULL OR p_dpi IS NULL OR p_expected_updated_at IS NULL OR p_min_short<=0 OR p_min_long<p_min_short OR p_max_short<p_min_short OR p_max_long<p_min_long OR p_max_short>p_max_long OR p_min_area<=0 OR p_increment<=0 OR p_max_quantity<=0 OR p_dpi<=0 THEN RAISE EXCEPTION 'Invalid Tarpaulin settings' USING ERRCODE='22023'; END IF;
  SELECT updated_at INTO v_updated_at FROM public.tarpaulin_settings WHERE id=1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin settings missing' USING ERRCODE='55000'; END IF;
  IF v_updated_at IS DISTINCT FROM p_expected_updated_at THEN RAISE EXCEPTION 'Tarpaulin settings changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF EXISTS(SELECT 1 FROM public.tarpaulin_sizes s WHERE s.is_active AND (s.short_side_ft<p_min_short OR s.short_side_ft>p_max_short OR s.long_side_ft<p_min_long OR s.long_side_ft>p_max_long OR pg_catalog.mod(s.short_side_ft-p_min_short,p_increment)<>0 OR pg_catalog.mod(s.long_side_ft-p_min_long,p_increment)<>0)) THEN RAISE EXCEPTION 'Active Tarpaulin size conflicts with proposed settings' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_settings SET minimum_short_side_ft=p_min_short,minimum_long_side_ft=p_min_long,maximum_short_side_ft=p_max_short,maximum_long_side_ft=p_max_long,minimum_billable_area_sq_ft=p_min_area,dimension_increment_ft=p_increment,maximum_quantity=p_max_quantity,recommended_resolution_dpi=p_dpi WHERE id=1;
END;$f$;

CREATE FUNCTION public.create_super_admin_tarpaulin_size(p_code text,p_short numeric,p_long numeric,p_label text,p_sort integer,p_provisional boolean,p_rates jsonb) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_settings record;v_id uuid;v_entry jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code !~ '^[a-z0-9_]+$' OR length(p_code)>60 OR p_label IS NULL OR length(pg_catalog.btrim(p_label)) NOT BETWEEN 1 AND 120 OR p_sort IS NULL OR p_sort<0 OR p_sort>32767 OR p_provisional IS NULL OR p_short IS NULL OR p_long IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin size' USING ERRCODE='22023'; END IF;
  SELECT minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,dimension_increment_ft INTO v_settings FROM public.tarpaulin_settings WHERE id=1;
  IF p_short<v_settings.minimum_short_side_ft OR p_short>v_settings.maximum_short_side_ft OR p_long<v_settings.minimum_long_side_ft OR p_long>v_settings.maximum_long_side_ft OR p_short>p_long OR pg_catalog.mod(p_short-v_settings.minimum_short_side_ft,v_settings.dimension_increment_ft)<>0 OR pg_catalog.mod(p_long-v_settings.minimum_long_side_ft,v_settings.dimension_increment_ft)<>0 THEN RAISE EXCEPTION 'Tarpaulin size outside current settings' USING ERRCODE='22023'; END IF;
  PERFORM public.swiftpress_validate_tarpaulin_rate_matrix(p_rates,'material_id');
  INSERT INTO public.tarpaulin_sizes(code,short_side_ft,long_side_ft,display_label,sort_order,is_active,is_provisional) VALUES(p_code,p_short,p_long,pg_catalog.btrim(p_label),p_sort,true,p_provisional) RETURNING id INTO v_id;
  FOR v_entry IN SELECT value FROM pg_catalog.jsonb_array_elements(p_rates) LOOP
    INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(v_id,(v_entry->>'material_id')::uuid,(v_entry->>'amount')::numeric,true,(v_entry->>'is_provisional')::boolean,nullif(pg_catalog.btrim(v_entry->>'provisional_note'),''));
  END LOOP;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.set_super_admin_tarpaulin_size_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_entry jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid size activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_row FROM public.tarpaulin_sizes WHERE id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Size missing' USING ERRCODE='22023'; END IF;
  IF v_row.is_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Size changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF p_target=v_row.is_active THEN RETURN; END IF;
  IF p_target THEN
    PERFORM public.swiftpress_validate_tarpaulin_rate_matrix(p_rates,'material_id');
    UPDATE public.tarpaulin_sizes SET is_active=true WHERE id=p_id;
    FOR v_entry IN SELECT value FROM pg_catalog.jsonb_array_elements(p_rates) LOOP
      INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(p_id,(v_entry->>'material_id')::uuid,(v_entry->>'amount')::numeric,true,(v_entry->>'is_provisional')::boolean,nullif(pg_catalog.btrim(v_entry->>'provisional_note'),''));
    END LOOP;
  ELSE
    IF (SELECT count(*) FROM public.tarpaulin_sizes WHERE is_active)<=1 THEN RAISE EXCEPTION 'Final active Tarpaulin size cannot be deactivated' USING ERRCODE='55000'; END IF;
    UPDATE public.tarpaulin_rates SET is_active=false WHERE tarpaulin_size_id=p_id AND is_active;
    UPDATE public.tarpaulin_sizes SET is_active=false WHERE id=p_id;
  END IF;
END;$f$;

CREATE FUNCTION public.set_super_admin_tarpaulin_material_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_rule record;v_entry jsonb;v_inventory_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid material activation' USING ERRCODE='22023'; END IF;
  SELECT inventory_item_id,is_default,is_active INTO v_row FROM public.tarpaulin_materials WHERE id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Material missing' USING ERRCODE='22023'; END IF;
  IF v_row.is_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Material changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF v_row.is_active=p_target THEN RETURN; END IF;
  IF v_row.inventory_item_id IS NULL THEN RAISE EXCEPTION 'Material inventory mapping missing' USING ERRCODE='55000'; END IF;
  IF (SELECT count(*) FROM public.inventory_usage_rules WHERE service_code='tarpaulin_printing' AND tarpaulin_material_id=p_id)<>1 THEN RAISE EXCEPTION 'Material usage rule missing or ambiguous' USING ERRCODE='55000'; END IF;
  SELECT id,inventory_item_id,consumption_basis,quantity_per_unit,formula_parameters,paper_size,coverage_tier_id,photo_option_id,photo_material,finishing_code,tarpaulin_addon_code,is_active INTO v_rule FROM public.inventory_usage_rules WHERE service_code='tarpaulin_printing' AND tarpaulin_material_id=p_id FOR UPDATE;
  IF v_rule.inventory_item_id IS DISTINCT FROM v_row.inventory_item_id OR v_rule.consumption_basis IS DISTINCT FROM 'per_square_foot'::public.inventory_consumption_basis OR v_rule.quantity_per_unit IS DISTINCT FROM 1 OR v_rule.formula_parameters IS DISTINCT FROM '{"policy":"printed_area"}'::jsonb OR v_rule.paper_size IS NOT NULL OR v_rule.coverage_tier_id IS NOT NULL OR v_rule.photo_option_id IS NOT NULL OR v_rule.photo_material IS NOT NULL OR v_rule.finishing_code IS NOT NULL OR v_rule.tarpaulin_addon_code IS NOT NULL OR v_rule.is_active IS DISTINCT FROM v_row.is_active THEN RAISE EXCEPTION 'Material usage rule contract changed' USING ERRCODE='55000'; END IF;
  IF p_target THEN
    SELECT is_active INTO v_inventory_active FROM public.inventory_items WHERE id=v_row.inventory_item_id;
    IF NOT FOUND OR NOT v_inventory_active THEN RAISE EXCEPTION 'Material inventory item unavailable' USING ERRCODE='55000'; END IF;
    PERFORM public.swiftpress_validate_tarpaulin_rate_matrix(p_rates,'size_id');
    UPDATE public.tarpaulin_materials SET is_active=true WHERE id=p_id;
    UPDATE public.inventory_usage_rules SET is_active=true WHERE id=v_rule.id;
    FOR v_entry IN SELECT value FROM pg_catalog.jsonb_array_elements(p_rates) LOOP
      INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES((v_entry->>'size_id')::uuid,p_id,(v_entry->>'amount')::numeric,true,(v_entry->>'is_provisional')::boolean,nullif(pg_catalog.btrim(v_entry->>'provisional_note'),''));
    END LOOP;
  ELSE
    IF v_row.is_default THEN RAISE EXCEPTION 'Default Tarpaulin material cannot be deactivated' USING ERRCODE='55000'; END IF;
    IF (SELECT count(*) FROM public.tarpaulin_materials WHERE is_active)<=1 THEN RAISE EXCEPTION 'Final active Tarpaulin material cannot be deactivated' USING ERRCODE='55000'; END IF;
    UPDATE public.tarpaulin_rates SET is_active=false WHERE tarpaulin_material_id=p_id AND is_active;
    UPDATE public.inventory_usage_rules SET is_active=false WHERE id=v_rule.id;
    UPDATE public.tarpaulin_materials SET is_active=false WHERE id=p_id;
  END IF;
END;$f$;

CREATE FUNCTION public.set_super_admin_tarpaulin_default_material(p_expected uuid,p_target uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_current uuid;v_target_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Material identifiers required' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_current FROM public.tarpaulin_materials WHERE is_active AND is_default FOR UPDATE;
  IF NOT FOUND OR v_current IS DISTINCT FROM p_expected OR (SELECT count(*) FROM public.tarpaulin_materials WHERE is_active AND is_default)<>1 THEN RAISE EXCEPTION 'Default material changed; refresh and retry' USING ERRCODE='40001'; END IF;
  SELECT is_active INTO v_target_active FROM public.tarpaulin_materials WHERE id=p_target FOR UPDATE;
  IF NOT FOUND OR NOT v_target_active THEN RAISE EXCEPTION 'Target material must be active' USING ERRCODE='22023'; END IF;
  IF v_current=p_target THEN RETURN; END IF;
  UPDATE public.tarpaulin_materials SET is_default=false WHERE id=v_current;
  UPDATE public.tarpaulin_materials SET is_default=true WHERE id=p_target;
END;$f$;

CREATE FUNCTION public.replace_super_admin_tarpaulin_rate(p_id uuid,p_amount numeric,p_provisional boolean,p_note text) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_provisional IS NULL OR length(coalesce(p_note,''))>500 THEN RAISE EXCEPTION 'Invalid Tarpaulin rate' USING ERRCODE='22023'; END IF;
  SELECT tarpaulin_size_id,tarpaulin_material_id INTO v_row FROM public.tarpaulin_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin rate changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.tarpaulin_sizes WHERE id=v_row.tarpaulin_size_id AND is_active) OR NOT EXISTS(SELECT 1 FROM public.tarpaulin_materials WHERE id=v_row.tarpaulin_material_id AND is_active) THEN RAISE EXCEPTION 'Tarpaulin selector inactive' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(v_row.tarpaulin_size_id,v_row.tarpaulin_material_id,p_amount,true,p_provisional,nullif(pg_catalog.btrim(p_note),'')) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.set_super_admin_tarpaulin_addon_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('four_corner_eyelets','perimeter_eyelets','hemming_all_sides','layout_design') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on activation' USING ERRCODE='22023'; END IF;
  IF p_code='four_corner_eyelets' AND NOT p_target THEN RAISE EXCEPTION 'Included add-on cannot be deactivated' USING ERRCODE='55000'; END IF;
  SELECT is_active INTO v_active FROM public.tarpaulin_addon_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Tarpaulin add-on changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.tarpaulin_addon_rates WHERE addon_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active Tarpaulin add-on rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.tarpaulin_addon_options SET is_active=p_target WHERE code=p_code; END IF;
END;$f$;

CREATE FUNCTION public.replace_super_admin_tarpaulin_addon_rate(p_id uuid,p_amount numeric,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<0 OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on rate' USING ERRCODE='22023'; END IF;
  SELECT addon_code INTO v_row FROM public.tarpaulin_addon_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on rate changed; refresh and retry' USING ERRCODE='40001'; END IF;
  IF v_row.addon_code='four_corner_eyelets' THEN RAISE EXCEPTION 'Included add-on rate is fixed' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_addon_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_addon_rates(addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional) VALUES(v_row.addon_code,p_amount,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.replace_super_admin_global_etc_baseline(p_id uuid,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid global ETC baseline' USING ERRCODE='22023'; END IF;
  SELECT baseline_code,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis INTO v_row FROM public.etc_baselines WHERE id=p_id AND branch_id IS NULL AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Global ETC baseline changed; refresh and retry' USING ERRCODE='40001'; END IF;
  UPDATE public.etc_baselines SET is_active=false WHERE id=p_id;
  INSERT INTO public.etc_baselines(baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) VALUES(v_row.baseline_code,NULL,v_row.baseline_type,v_row.service_code,v_row.finishing_code,v_row.queue_lane,v_row.calculation_mode,v_row.calculation_basis,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

CREATE FUNCTION public.promote_super_admin_configuration_item(p_kind text,p_identifier text) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_id uuid;v_rows integer;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_kind IS NULL OR p_identifier IS NULL THEN RAISE EXCEPTION 'Invalid provisional item' USING ERRCODE='22023'; END IF;
  IF p_kind NOT IN ('service','tarpaulin_addon_option','tarpaulin_settings') THEN
    IF p_identifier !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RAISE EXCEPTION 'Invalid provisional identifier' USING ERRCODE='22023'; END IF;
    v_id:=p_identifier::uuid;
  END IF;
  CASE p_kind
    WHEN 'service' THEN
      IF p_identifier NOT IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing') THEN RAISE EXCEPTION 'Invalid service' USING ERRCODE='22023'; END IF;
      UPDATE public.services SET is_provisional=false WHERE code=p_identifier AND is_provisional;
    WHEN 'coverage_tier' THEN UPDATE public.coverage_tiers SET is_provisional=false WHERE id=v_id AND is_provisional;
    WHEN 'document_rate' THEN UPDATE public.document_print_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'book_binding_rate' THEN UPDATE public.book_binding_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'photo_option' THEN UPDATE public.photo_print_options SET is_provisional=false WHERE id=v_id AND is_provisional;
    WHEN 'photo_print_rate' THEN UPDATE public.photo_print_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'finishing_rate' THEN UPDATE public.finishing_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'tarpaulin_settings' THEN
      IF p_identifier<>'1' THEN RAISE EXCEPTION 'Invalid Tarpaulin settings identifier' USING ERRCODE='22023'; END IF;
      UPDATE public.tarpaulin_settings SET is_provisional=false WHERE id=1 AND is_provisional;
    WHEN 'tarpaulin_size' THEN UPDATE public.tarpaulin_sizes SET is_provisional=false WHERE id=v_id AND is_provisional;
    WHEN 'tarpaulin_material' THEN UPDATE public.tarpaulin_materials SET is_provisional=false WHERE id=v_id AND is_provisional;
    WHEN 'tarpaulin_rate' THEN UPDATE public.tarpaulin_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'tarpaulin_addon_option' THEN
      IF p_identifier NOT IN ('four_corner_eyelets','perimeter_eyelets','hemming_all_sides','layout_design') THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on' USING ERRCODE='22023'; END IF;
      UPDATE public.tarpaulin_addon_options SET is_provisional=false WHERE code=p_identifier AND is_provisional;
    WHEN 'tarpaulin_addon_rate' THEN UPDATE public.tarpaulin_addon_rates SET is_provisional=false WHERE id=v_id AND is_active AND is_provisional;
    WHEN 'etc_baseline' THEN UPDATE public.etc_baselines SET is_provisional=false WHERE id=v_id AND branch_id IS NULL AND is_active AND is_provisional;
    ELSE RAISE EXCEPTION 'Unsupported provisional kind' USING ERRCODE='22023';
  END CASE;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows<>1 THEN RAISE EXCEPTION 'Provisional item changed; refresh and retry' USING ERRCODE='40001'; END IF;
END;$f$;

CREATE FUNCTION public.swiftpress_require_active_service_for_proceed(p_code text) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
  IF p_code IS NULL OR p_code NOT IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing') OR NOT EXISTS(SELECT 1 FROM public.services WHERE code=p_code AND is_active) THEN
    RAISE EXCEPTION 'Service is unavailable for Proceed' USING ERRCODE='55000';
  END IF;
END;$f$;

REVOKE ALL ON FUNCTION public.swiftpress_validate_tarpaulin_rate_matrix(jsonb,text),public.swiftpress_require_active_service_for_proceed(text) FROM PUBLIC,anon,authenticated,service_role;

GRANT swiftpress_super_admin_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.swiftpress_require_active_service_for_proceed(text) OWNER TO swiftpress_super_admin_configuration_owner;
SET ROLE swiftpress_super_admin_configuration_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_require_active_service_for_proceed(text) TO swiftpress_book_binding_cost_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_photo_cost_owner,swiftpress_registered_order_owner;
RESET ROLE;

ALTER FUNCTION public.get_super_admin_global_configuration() OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.update_super_admin_shop_settings(text,text,boolean,timestamptz) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_service_active(text,boolean,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_document_print_rate(uuid,numeric,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_photo_print_rate(uuid,numeric,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_finishing_active(text,boolean,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_finishing_rate(uuid,numeric,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.swiftpress_validate_tarpaulin_rate_matrix(jsonb,text) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.create_super_admin_tarpaulin_size(text,numeric,numeric,text,integer,boolean,jsonb) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_tarpaulin_default_material(uuid,uuid) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.promote_super_admin_configuration_item(text,text) OWNER TO swiftpress_super_admin_configuration_owner;
ALTER FUNCTION public.swiftpress_require_active_service_for_proceed(text) OWNER TO swiftpress_super_admin_configuration_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
SET ROLE swiftpress_super_admin_configuration_owner;
REVOKE ALL ON FUNCTION public.get_super_admin_global_configuration(),public.update_super_admin_shop_settings(text,text,boolean,timestamptz),public.set_super_admin_service_active(text,boolean,boolean),public.replace_super_admin_document_print_rate(uuid,numeric,boolean),public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean),public.replace_super_admin_photo_print_rate(uuid,numeric,boolean),public.set_super_admin_finishing_active(text,boolean,boolean),public.replace_super_admin_finishing_rate(uuid,numeric,boolean),public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz),public.create_super_admin_tarpaulin_size(text,numeric,numeric,text,integer,boolean,jsonb),public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb),public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb),public.set_super_admin_tarpaulin_default_material(uuid,uuid),public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text),public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean),public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean),public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean),public.promote_super_admin_configuration_item(text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_global_configuration(),public.update_super_admin_shop_settings(text,text,boolean,timestamptz),public.set_super_admin_service_active(text,boolean,boolean),public.replace_super_admin_document_print_rate(uuid,numeric,boolean),public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean),public.replace_super_admin_photo_print_rate(uuid,numeric,boolean),public.set_super_admin_finishing_active(text,boolean,boolean),public.replace_super_admin_finishing_rate(uuid,numeric,boolean),public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz),public.create_super_admin_tarpaulin_size(text,numeric,numeric,text,integer,boolean,jsonb),public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb),public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb),public.set_super_admin_tarpaulin_default_material(uuid,uuid),public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text),public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean),public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean),public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean),public.promote_super_admin_configuration_item(text,text) TO authenticated;
RESET ROLE;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres;

-- The five current final Proceed definitions below are copied from the reset local database.
-- Their only behavioral addition is the active-service gate after actor-bound draft validation.


GRANT CREATE ON SCHEMA public TO swiftpress_book_binding_cost_owner;
GRANT swiftpress_book_binding_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_book_binding_cost_owner;
CREATE OR REPLACE FUNCTION public.proceed_book_binding_submission_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission record;
  v_item_total numeric(12,2);
BEGIN
  IF p_submission_id IS NULL
     OR (
       p_customer_id IS NOT NULL
       AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL)
     )
     OR (
       p_customer_id IS NULL
       AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL)
     ) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT
    submission_record.id,
    submission_record.branch_id,
    submission_record.customer_id,
    submission_record.guest_session_id,
    submission_record.service_code,
    submission_record.order_type,
    submission_record.status,
    submission_record.total_pages,
    submission_record.subtotal_amount,
    submission_record.finishing_amount,
    submission_record.addon_amount,
    submission_record.total_amount,
    submission_record.calculation_snapshot,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at,
    submission_record.expires_at
  INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'book_binding'
    AND (
      (
        p_customer_id IS NOT NULL
        AND submission_record.customer_id = p_customer_id
        AND submission_record.guest_session_id IS NULL
        AND submission_record.order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND submission_record.customer_id IS NULL
        AND submission_record.guest_session_id = p_guest_session_id
        AND submission_record.branch_id = p_guest_branch_id
        AND submission_record.order_type = 'walk_in'
        AND submission_record.expires_at > pg_catalog.clock_timestamp()
      )
    )
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_book_binding_cost_preview_engine(
      p_submission_id,
      p_customer_id,
      p_guest_session_id,
      p_guest_branch_id
    );
  END IF;

  IF v_submission.status <> 'draft'
     OR v_submission.branch_locked_at IS NULL
     OR v_submission.configuration_locked_at IS NOT NULL
     OR v_submission.total_pages IS NULL
     OR v_submission.total_amount <= 0
     OR v_submission.calculation_snapshot = '{}'::jsonb THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_require_active_service_for_proceed('book_binding');
  SELECT pg_catalog.sum(cost_record.line_amount)::numeric(12,2)
  INTO v_item_total
  FROM public.submission_cost_items AS cost_record
  WHERE cost_record.submission_id = p_submission_id
    AND cost_record.service_code = 'book_binding';

  IF v_item_total IS NULL OR v_item_total <> v_submission.total_amount
     OR v_submission.subtotal_amount <> v_submission.total_amount
     OR v_submission.finishing_amount <> 0
     OR v_submission.addon_amount <> 0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding total does not reconcile with cost items'
      USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    LEFT JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id = file_record.id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
      AND (
        file_record.order_id IS NOT NULL
        OR file_record.validation_status <> 'valid'
        OR file_record.page_count IS NULL
        OR analysis_record.status <> 'completed'
        OR analysis_record.total_pages <> file_record.page_count
        OR NOT EXISTS (
          SELECT 1
          FROM pg_catalog.jsonb_array_elements(
            v_submission.calculation_snapshot -> 'files'
          ) AS snapshot_file(value)
          WHERE snapshot_file.value ->> 'file_id' = file_record.id::text
            AND snapshot_file.value ->> 'sha256_hex' = file_record.sha256_hex
            AND (snapshot_file.value ->> 'page_count')::integer
              = file_record.page_count
            AND snapshot_file.value ->> 'analysis_id'
              = analysis_record.id::text
        )
      )
  ) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding files or analyses changed after costing'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = pg_catalog.clock_timestamp(),
      calculation_snapshot = calculation_snapshot ||
        pg_catalog.jsonb_build_object(
          'locked_at', pg_catalog.clock_timestamp(),
          'locked_total_amount', total_amount
        )
  WHERE id = p_submission_id
    AND status = 'draft'
    AND configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN public.get_book_binding_cost_preview_engine(
    p_submission_id,
    p_customer_id,
    p_guest_session_id,
    p_guest_branch_id
  );
END;
$function$
;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_book_binding_cost_owner;
REVOKE swiftpress_book_binding_cost_owner FROM postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
GRANT swiftpress_bw_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_bw_cost_owner;
CREATE OR REPLACE FUNCTION public.proceed_bw_print_submission_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_locked_at timestamptz;
BEGIN
  IF p_submission_id IS NULL
     OR (
       p_customer_id IS NOT NULL
       AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL)
     )
     OR (
       p_customer_id IS NULL
       AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL)
     ) THEN
    RAISE EXCEPTION 'SwiftPress B&W engine input is invalid' USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND customer_id = p_customer_id
        AND guest_session_id IS NULL
        AND order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND customer_id IS NULL
        AND order_type = 'walk_in'
        AND guest_session_id = p_guest_session_id
        AND branch_id = p_guest_branch_id
        AND expires_at > pg_catalog.clock_timestamp()
      )
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_bw_print_cost_preview_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND customer_id = p_customer_id
        AND guest_session_id IS NULL
        AND order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND customer_id IS NULL
        AND order_type = 'walk_in'
        AND guest_session_id = p_guest_session_id
        AND branch_id = p_guest_branch_id
        AND expires_at > pg_catalog.clock_timestamp()
      )
    )
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_require_active_service_for_proceed('bw_print');
  v_cost_preview :=
    public.calculate_bw_print_cost_engine(p_submission_id, p_customer_id, p_guest_session_id, p_guest_branch_id);

  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'bw_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_cost_preview->'calculation_snapshot'->>'version' IS DISTINCT FROM '4'
     OR v_cost_preview->'calculation_snapshot'->>'service_code' IS DISTINCT FROM 'bw_print'
     OR v_cost_preview->'calculation_snapshot'->>'algorithm_version'
       IS DISTINCT FROM 'bw-printable-visual-v8'
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress B&W submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND service_code = 'bw_print'
    AND (
      (
        p_customer_id IS NOT NULL
        AND customer_id = p_customer_id
        AND guest_session_id IS NULL
        AND order_type = 'registered'
      )
      OR
      (
        p_customer_id IS NULL
        AND customer_id IS NULL
        AND order_type = 'walk_in'
        AND guest_session_id = p_guest_session_id
        AND branch_id = p_guest_branch_id
        AND expires_at > pg_catalog.clock_timestamp()
      )
    )
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$
;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
GRANT swiftpress_colored_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_colored_cost_owner;
CREATE OR REPLACE FUNCTION public.proceed_colored_print_submission_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_printable integer;
  v_locked_at timestamptz;
BEGIN
  IF p_submission_id IS NULL OR p_customer_id IS NOT NULL
     OR p_guest_session_id IS NULL OR p_guest_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_colored_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_require_active_service_for_proceed('colored_print');
  v_cost_preview :=
    public.calculate_colored_print_cost_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);

  v_printable := (v_cost_preview->>'printable_pages')::integer;
  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'colored_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_printable IS NULL
     OR v_printable <= 0
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND service_code = 'colored_print'
    AND customer_id IS NULL
    AND order_type = 'walk_in'
    AND guest_session_id = p_guest_session_id
    AND branch_id = p_guest_branch_id
    AND expires_at > pg_catalog.clock_timestamp()
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$
;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_photo_cost_owner;
GRANT swiftpress_photo_cost_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_photo_cost_owner;
CREATE OR REPLACE FUNCTION public.proceed_photo_print_submission_engine(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE s record;items numeric(12,2);
BEGIN
 IF p_submission_id IS NULL
    OR (p_customer_id IS NOT NULL AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL))
    OR (p_customer_id IS NULL AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL))
 THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT x.status,x.configuration_locked_at,x.total_amount,x.calculation_snapshot INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND ((p_customer_id IS NOT NULL AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL AND x.order_type='registered') OR (p_customer_id IS NULL AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp())) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002';END IF;
 IF s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL THEN RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);END IF;
 IF s.status='draft' AND s.configuration_locked_at IS NULL THEN PERFORM public.swiftpress_require_active_service_for_proceed('photo_print'); END IF;
 PERFORM public.calculate_photo_print_cost_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
 SELECT x.status,x.configuration_locked_at,x.total_amount,x.calculation_snapshot INTO s FROM public.order_submissions x WHERE x.id=p_submission_id FOR UPDATE;SELECT pg_catalog.sum(line_amount) INTO items FROM public.submission_cost_items WHERE submission_id=p_submission_id AND service_code='photo_print';
 IF s.status<>'draft' OR s.configuration_locked_at IS NOT NULL OR s.total_amount<=0 OR items IS DISTINCT FROM s.total_amount OR pg_catalog.jsonb_typeof(s.calculation_snapshot->'photo_configuration')<>'object' THEN RAISE EXCEPTION 'SwiftPress Photo submission is not eligible to Proceed' USING ERRCODE='55000';END IF;
 UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=pg_catalog.clock_timestamp(),calculation_snapshot=calculation_snapshot||pg_catalog.jsonb_build_object('locked_at',pg_catalog.clock_timestamp(),'locked_total_amount',total_amount) WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission changed concurrently' USING ERRCODE='40001';END IF;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$function$
;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_photo_cost_owner;
REVOKE swiftpress_photo_cost_owner FROM postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.proceed_registered_customer_colored_print_submission(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
  v_submission public.order_submissions%ROWTYPE;
  v_cost_preview jsonb;
  v_locked_snapshot jsonb;
  v_items numeric(12,2);
  v_calculated_total numeric(12,2);
  v_printable integer;
  v_locked_at timestamptz;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
  END IF;

  SELECT *
  INTO v_submission
  FROM public.order_submissions
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print'
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  PERFORM public.swiftpress_require_active_service_for_proceed('colored_print');
  v_cost_preview :=
    public.calculate_registered_customer_colored_print_cost(p_submission_id);

  v_printable := (v_cost_preview->>'printable_pages')::integer;
  v_calculated_total := (v_cost_preview->>'total_amount')::numeric;

  SELECT pg_catalog.sum(line_amount)
  INTO v_items
  FROM public.submission_cost_items
  WHERE submission_id = p_submission_id
    AND service_code = 'colored_print';

  IF pg_catalog.jsonb_typeof(v_cost_preview) IS DISTINCT FROM 'object'
     OR v_cost_preview->>'submission_id' IS DISTINCT FROM p_submission_id::text
     OR v_cost_preview->>'status' IS DISTINCT FROM 'draft'
     OR (v_cost_preview->>'is_locked')::boolean IS DISTINCT FROM false
     OR v_printable IS NULL
     OR v_printable <= 0
     OR v_calculated_total IS NULL
     OR v_calculated_total <= 0
     OR v_items IS DISTINCT FROM v_calculated_total THEN
    RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed'
      USING ERRCODE = '55000';
  END IF;

  v_locked_at := pg_catalog.clock_timestamp();

  UPDATE public.order_submissions
  SET status = 'payment_pending',
      configuration_locked_at = v_locked_at,
      calculation_snapshot = calculation_snapshot || pg_catalog.jsonb_build_object(
        'locked_at', v_locked_at,
        'locked_total_amount', total_amount
      )
  WHERE id = p_submission_id
    AND customer_id = v_profile_id
    AND service_code = 'colored_print'
    AND order_type = 'registered'
    AND guest_session_id IS NULL
    AND status = 'draft'
    AND branch_locked_at IS NOT NULL
    AND configuration_locked_at IS NULL
    AND total_amount = v_calculated_total
    AND total_amount > 0
    AND calculation_snapshot = v_cost_preview->'calculation_snapshot'
  RETURNING calculation_snapshot
  INTO v_locked_snapshot;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored submission changed concurrently'
      USING ERRCODE = '40001';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$
;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
