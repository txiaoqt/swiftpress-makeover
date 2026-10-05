BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_registered_order_owner;

-- Preserve the original brief when the costing path invokes the legacy setter.
CREATE OR REPLACE FUNCTION public.set_registered_customer_tarpaulin_configuration(p_submission_id uuid, p_size_id uuid, p_material_id uuid, p_landscape boolean, p_quantity integer, p_eyelets text, p_hemming boolean, p_layout boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE z public.tarpaulin_sizes%ROWTYPE; m public.tarpaulin_materials%ROWTYPE; t public.tarpaulin_settings%ROWTYPE; a text[];
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id()
  AND service_code='tarpaulin_printing' AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL
  AND branch_locked_at IS NOT NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin configuration unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO t FROM public.tarpaulin_settings WHERE id=1;
 IF p_quantity IS NULL OR p_quantity NOT BETWEEN 1 AND t.maximum_quantity OR p_landscape IS NULL OR p_hemming IS NULL OR p_layout IS NULL
  OR p_eyelets IS NULL OR p_eyelets NOT IN ('four_corner_eyelets','perimeter_eyelets') THEN
  RAISE EXCEPTION 'Invalid Tarpaulin selection' USING ERRCODE='22023'; END IF;
 SELECT * INTO z FROM public.tarpaulin_sizes WHERE id=p_size_id AND is_active;
 IF NOT FOUND OR z.short_side_ft<t.minimum_short_side_ft OR z.long_side_ft<t.minimum_long_side_ft
  OR z.short_side_ft>t.maximum_short_side_ft OR z.long_side_ft>t.maximum_long_side_ft
  OR mod(z.short_side_ft,t.dimension_increment_ft)<>0 OR mod(z.long_side_ft,t.dimension_increment_ft)<>0 THEN
  RAISE EXCEPTION 'Configured Tarpaulin size unavailable' USING ERRCODE='22023'; END IF;
 SELECT * INTO m FROM public.tarpaulin_materials WHERE id=p_material_id AND is_active;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.tarpaulin_rates WHERE tarpaulin_size_id=p_size_id AND tarpaulin_material_id=p_material_id AND is_active) THEN
  RAISE EXCEPTION 'Configured fixed material rate unavailable' USING ERRCODE='22023'; END IF;
 a:=ARRAY[p_eyelets]; IF p_hemming THEN a:=array_append(a,'hemming_all_sides'); END IF; IF p_layout THEN a:=array_append(a,'layout_design'); END IF;
 IF (SELECT count(*) FROM public.tarpaulin_addon_options o JOIN public.tarpaulin_addon_rates r ON r.addon_code=o.code AND r.is_active
  WHERE o.code=ANY(a) AND o.is_active)<>cardinality(a) THEN RAISE EXCEPTION 'Tarpaulin add-on unavailable' USING ERRCODE='22023'; END IF;
 PERFORM public.swiftpress_tarpaulin_source(p_submission_id);
 INSERT INTO public.submission_tarpaulin_details(submission_id,tarpaulin_size_id,tarpaulin_material_id,requested_width_ft,requested_height_ft,
  size_label_snapshot,material_name_snapshot,material_weight_oz_snapshot,is_provisional_snapshot)
 VALUES(p_submission_id,z.id,m.id,CASE WHEN p_landscape THEN z.long_side_ft ELSE z.short_side_ft END,
  CASE WHEN p_landscape THEN z.short_side_ft ELSE z.long_side_ft END,z.display_label,m.display_name,m.weight_oz,t.is_provisional OR z.is_provisional OR m.is_provisional)
 ON CONFLICT(submission_id) DO UPDATE SET tarpaulin_size_id=EXCLUDED.tarpaulin_size_id,tarpaulin_material_id=EXCLUDED.tarpaulin_material_id,
  requested_width_ft=EXCLUDED.requested_width_ft,requested_height_ft=EXCLUDED.requested_height_ft,size_label_snapshot=EXCLUDED.size_label_snapshot,
  material_name_snapshot=EXCLUDED.material_name_snapshot,material_weight_oz_snapshot=EXCLUDED.material_weight_oz_snapshot,is_provisional_snapshot=EXCLUDED.is_provisional_snapshot;
 DELETE FROM public.submission_tarpaulin_addons WHERE submission_id=p_submission_id;
 INSERT INTO public.submission_tarpaulin_addons(submission_id,addon_code,selected_units,display_name_snapshot,charging_basis_snapshot,
  minimum_extra_seconds_snapshot,maximum_extra_seconds_snapshot,is_provisional_snapshot)
 SELECT p_submission_id,o.code,CASE o.code WHEN 'four_corner_eyelets' THEN 4*p_quantity
  WHEN 'perimeter_eyelets' THEN greatest(4,ceil(z.short_side_ft+z.long_side_ft))*p_quantity
  WHEN 'hemming_all_sides' THEN 2*(z.short_side_ft+z.long_side_ft)*p_quantity ELSE 1 END,
  o.display_name,o.charging_basis,r.minimum_extra_seconds,r.maximum_extra_seconds,o.is_provisional OR r.is_provisional
 FROM public.tarpaulin_addon_options o JOIN public.tarpaulin_addon_rates r ON r.addon_code=o.code AND r.is_active WHERE o.code=ANY(a) AND o.is_active;
 DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
 UPDATE public.order_submissions SET quantity=p_quantity,total_pages=1,subtotal_amount=0,addon_amount=0,finishing_amount=0,total_amount=0,
  calculation_snapshot=jsonb_build_object('draft_tarpaulin_configuration',jsonb_build_object('size_id',z.id,'material_id',m.id,
   'landscape',p_landscape,'quantity',p_quantity,'eyelets',p_eyelets,'hemming',p_hemming,'layout_design',p_layout,
   'layout_design_instructions',CASE WHEN p_layout THEN COALESCE(calculation_snapshot->'draft_tarpaulin_configuration'->'layout_design_instructions','null'::jsonb) ELSE 'null'::jsonb END)) WHERE id=p_submission_id;
 RETURN public.get_registered_customer_tarpaulin_configuration(p_submission_id);
END;$function$;

CREATE FUNCTION public.set_registered_customer_tarpaulin_configuration_with_instructions(
 p_submission_id uuid, p_size_id uuid, p_material_id uuid, p_landscape boolean,
 p_quantity integer, p_eyelets text, p_hemming boolean, p_layout boolean, p_layout_instructions text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE normalized text;
BEGIN
 normalized := NULLIF(pg_catalog.btrim(normalize(p_layout_instructions,NFKC)), '');
 IF normalized ~ '^[[:space:]]*$' THEN normalized := NULL; END IF;
 IF pg_catalog.char_length(normalized)>1000 THEN
  RAISE EXCEPTION 'Layout / Design instructions must be at most 1000 characters' USING ERRCODE='22023';
 END IF;
 PERFORM public.set_registered_customer_tarpaulin_configuration(
  p_submission_id,p_size_id,p_material_id,p_landscape,p_quantity,p_eyelets,p_hemming,p_layout);
 UPDATE public.order_submissions SET calculation_snapshot=pg_catalog.jsonb_set(
  calculation_snapshot,'{draft_tarpaulin_configuration,layout_design_instructions}',
  CASE WHEN p_layout THEN COALESCE(pg_catalog.to_jsonb(normalized),'null'::jsonb) ELSE 'null'::jsonb END)
 WHERE id=p_submission_id;
 RETURN public.get_registered_customer_tarpaulin_configuration(p_submission_id);
END;
$function$;
REVOKE ALL ON FUNCTION public.set_registered_customer_tarpaulin_configuration_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.set_registered_customer_tarpaulin_configuration_with_instructions(uuid,uuid,uuid,boolean,integer,text,boolean,boolean,text) TO authenticated;

-- Read the original brief separately from locked prices and later revision feedback.
CREATE OR REPLACE FUNCTION public.get_tarpaulin_order_artwork(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE result jsonb;
BEGIN
 SELECT pg_catalog.jsonb_build_object(
  'order_id',o.id,'configuration',(o.pricing_snapshot->'tarpaulin_configuration') || pg_catalog.jsonb_build_object(
   'layout_design_instructions',CASE WHEN (o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design')::boolean THEN
    COALESCE(s.calculation_snapshot->'draft_tarpaulin_configuration'->'layout_design_instructions','null'::jsonb) ELSE 'null'::jsonb END),
  'file_id',f.id,'original_file_name',f.original_file_name,
  'source_mime_type',public.swiftpress_tarpaulin_source(o.submission_id)->>'canonical_mime_type',
  'version',f.tarpaulin_layout_revision_version,
  'revision_file_name',f.tarpaulin_layout_revision_file_name,
  'revision_mime_type',f.tarpaulin_layout_revision_mime_type,
  'revision_sha256_hex',f.tarpaulin_layout_revision_sha256_hex,
  'uploaded_at',f.tarpaulin_layout_revision_uploaded_at,
  'approved_at',f.tarpaulin_layout_revision_approved_at,
  'changes_requested_at',f.tarpaulin_layout_revision_changes_requested_at,
  'change_request',f.tarpaulin_layout_revision_change_request,
  'production_ready',public.swiftpress_tarpaulin_production_ready(o.id)) INTO result
 FROM public.orders o JOIN public.order_submissions s ON s.id=o.submission_id JOIN public.order_files f ON f.order_id=o.id AND f.deleted_at IS NULL
 WHERE o.id=p_order_id AND o.service_code='tarpaulin_printing' AND o.order_type='registered'
  AND ((public.current_user_role()='customer' AND o.customer_id=public.current_profile_id())
    OR public.is_branch_admin_for(o.branch_id));
 IF result IS NULL THEN RAISE EXCEPTION 'Tarpaulin artwork unavailable' USING ERRCODE='42501'; END IF;
 RETURN result;
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
