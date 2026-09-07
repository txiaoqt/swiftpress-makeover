BEGIN;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_file_validation_owner;
GRANT swiftpress_registered_order_owner,swiftpress_file_validation_owner TO postgres WITH INHERIT FALSE, SET TRUE;


-- Approved provisional Registered-Customer Tarpaulin configuration.
-- All prices are independent fixed records; no runtime interpolation.
UPDATE public.services SET is_active=true, allows_registered_orders=true,
  allows_walk_in_orders=false, requires_afa=false, maximum_files=1,
  maximum_file_size_bytes=104857600,
  allowed_extensions=ARRAY['pdf','docx','png','jpg','jpeg'],
  allowed_mime_types=ARRAY['application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document','image/png','image/jpeg'],
  queue_lane='tarpaulin', estimate_mode='production_window', is_provisional=true
WHERE code='tarpaulin_printing';

UPDATE public.tarpaulin_settings SET measurement_unit='ft',
  minimum_short_side_ft=1, minimum_long_side_ft=1,
  maximum_short_side_ft=10, maximum_long_side_ft=25,
  dimension_increment_ft=1, minimum_billable_area_sq_ft=1,
  maximum_quantity=10, recommended_resolution_dpi=150,
  production_day_basis='calendar_days', is_provisional=true WHERE id=1;

INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,is_active,is_provisional)
VALUES
 ('tarpaulin_vinyl_10oz','10 oz Economy Vinyl','tarpaulin','square_foot',NULL,1,true,true),
 ('tarpaulin_vinyl_13oz','13 oz Standard Scrim Vinyl','tarpaulin','square_foot',NULL,1,true,true),
 ('tarpaulin_vinyl_15oz','15 oz Heavy-Duty Vinyl','tarpaulin','square_foot',NULL,1,true,true),
 ('tarpaulin_eyelets','Tarpaulin Eyelets / Grommets','tarpaulin','piece',NULL,1,true,true),
 ('tarpaulin_hem_tape','Banner Hem Tape','tarpaulin','linear_foot',NULL,1,true,true),
 ('tarpaulin_ink_allowance','Large-Format Eco-Solvent Ink Allowance','tarpaulin','milliliter',NULL,1,true,true)
ON CONFLICT(code) DO UPDATE SET display_name=EXCLUDED.display_name,
 base_unit=EXCLUDED.base_unit, reporting_unit=NULL, units_per_reporting_unit=1,
 is_active=true,is_provisional=true;

UPDATE public.tarpaulin_rates SET is_active=false WHERE is_active;
UPDATE public.tarpaulin_materials SET is_default=false, is_active=false;
INSERT INTO public.tarpaulin_materials(code,display_name,weight_oz,inventory_item_id,is_default,is_active,is_provisional)
SELECT x.code,x.name,x.weight,i.id,x.weight=13,true,true FROM (VALUES
 ('vinyl_10oz','10 oz Economy Vinyl',10,'tarpaulin_vinyl_10oz'),
 ('vinyl_13oz','13 oz Standard Scrim Vinyl',13,'tarpaulin_vinyl_13oz'),
 ('vinyl_15oz','15 oz Heavy-Duty Vinyl',15,'tarpaulin_vinyl_15oz')
) x(code,name,weight,item) JOIN public.inventory_items i ON i.code=x.item
ON CONFLICT(code) DO UPDATE SET display_name=EXCLUDED.display_name,weight_oz=EXCLUDED.weight_oz,
 inventory_item_id=EXCLUDED.inventory_item_id,is_default=EXCLUDED.is_default,is_active=true,is_provisional=true;

UPDATE public.tarpaulin_sizes SET is_active=false WHERE is_active;
INSERT INTO public.tarpaulin_sizes(code,short_side_ft,long_side_ft,display_label,is_active,is_provisional,sort_order)
SELECT x.w||'x'||x.h,x.w,x.h,x.w||' × '||x.h||' ft',true,true,x.n FROM (VALUES
 (1,1,1),(2,3,2),(2,4,3),(2,5,4),(3,4,5),(3,5,6),(3,6,7),
 (4,6,8),(4,8,9),(5,8,10),(5,10,11),(6,10,12),(6,12,13),
 (6,15,14),(6,20,15),(6,25,16),(8,10,17),(8,20,18),(10,10,19),(10,20,20),(10,25,21)
) x(w,h,n)
ON CONFLICT(short_side_ft,long_side_ft) DO UPDATE SET
 display_label=EXCLUDED.display_label,is_active=true,is_provisional=true,sort_order=EXCLUDED.sort_order;

INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note)
SELECT s.id,m.id,CASE m.weight_oz WHEN 10 THEN x.p10 WHEN 13 THEN x.p13 WHEN 15 THEN x.p15 END,
 true,true,'Approved development / defense fixed price; independently configurable'
FROM (VALUES
 (1,1,150,170,190),(2,3,150,170,190),(2,4,180,210,230),(2,5,210,240,270),
 (3,4,250,290,320),(3,5,290,330,370),(3,6,340,390,430),(4,6,440,510,560),
 (4,8,570,660,720),(5,8,690,790,880),(5,10,850,980,1080),(6,10,1010,1160,1280),
 (6,12,1210,1390,1540),(6,15,1490,1710,1890),(6,20,1970,2270,2500),
 (6,25,2450,2820,3110),(8,10,1330,1530,1690),(8,20,2610,3000,3310),
 (10,10,1650,1900,2100),(10,20,3250,3740,4130),(10,25,4050,4660,5140)
) x(w,h,p10,p13,p15)
JOIN public.tarpaulin_sizes s ON s.short_side_ft=x.w AND s.long_side_ft=x.h AND s.is_active
CROSS JOIN public.tarpaulin_materials m WHERE m.is_active;

INSERT INTO public.tarpaulin_addon_options(code,display_name,charging_basis,is_default,is_active,is_provisional)
VALUES ('four_corner_eyelets','Four-corner eyelets','included_in_base',true,true,true),
 ('perimeter_eyelets','Perimeter eyelets','per_eyelet',false,true,true),
 ('hemming_all_sides','Hemming all sides','per_linear_foot',false,true,true),
 ('layout_design','Layout / Design','per_submission',false,true,true)
ON CONFLICT(code) DO UPDATE SET display_name=EXCLUDED.display_name,
 charging_basis=EXCLUDED.charging_basis,is_default=EXCLUDED.is_default,is_active=true,is_provisional=true;
UPDATE public.tarpaulin_addon_rates SET is_active=false WHERE is_active;
INSERT INTO public.tarpaulin_addon_rates(addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional)
VALUES ('four_corner_eyelets',0,0,0,true,true),('perimeter_eyelets',5,0,0,true,true),
 ('hemming_all_sides',10,0,0,true,true),('layout_design',300,0,86400,true,true);

UPDATE public.etc_baselines SET is_active=false WHERE service_code='tarpaulin_printing' AND is_active;
INSERT INTO public.etc_baselines(baseline_code,baseline_type,service_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_provisional)
VALUES('tarpaulin_production_window','production_window','tarpaulin_printing','tarpaulin','production_window','production_window',86400,86400,true);

UPDATE public.inventory_usage_rules SET is_active=false WHERE service_code='tarpaulin_printing' AND is_active;
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,tarpaulin_material_id,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional)
SELECT 'tarpaulin_printing',inventory_item_id,id,'per_square_foot',1,'{"policy":"printed_area"}',true,true
FROM public.tarpaulin_materials WHERE is_active;
INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,tarpaulin_addon_code,consumption_basis,quantity_per_unit,formula_parameters,is_active,is_provisional)
SELECT 'tarpaulin_printing',i.id,x.addon,x.basis::public.inventory_consumption_basis,1,
 pg_catalog.jsonb_build_object('policy',x.policy),true,true
FROM (VALUES
 ('tarpaulin_eyelets','four_corner_eyelets','per_eyelet','installed_eyelets'),
 ('tarpaulin_eyelets','perimeter_eyelets','per_eyelet','installed_eyelets'),
 ('tarpaulin_hem_tape','hemming_all_sides','per_linear_foot','hemmed_perimeter'),
 ('tarpaulin_ink_allowance',NULL,'per_square_foot','estimated_provisional_ink_allowance')
) x(item,addon,basis,policy) JOIN public.inventory_items i ON i.code=x.item;

ALTER TABLE public.order_files
 ADD COLUMN tarpaulin_layout_revision_version integer NOT NULL DEFAULT 0,
 ADD COLUMN tarpaulin_layout_revision_file_name text,
 ADD COLUMN tarpaulin_layout_revision_bucket text,
 ADD COLUMN tarpaulin_layout_revision_object_path text,
 ADD COLUMN tarpaulin_layout_revision_mime_type text,
 ADD COLUMN tarpaulin_layout_revision_size_bytes bigint,
 ADD COLUMN tarpaulin_layout_revision_sha256_hex text,
 ADD COLUMN tarpaulin_layout_revision_uploaded_at timestamptz,
 ADD COLUMN tarpaulin_layout_revision_uploaded_by uuid REFERENCES public.profiles(id) ON DELETE RESTRICT,
 ADD COLUMN tarpaulin_layout_revision_approved_at timestamptz,
 ADD COLUMN tarpaulin_layout_revision_approved_by uuid REFERENCES public.profiles(id) ON DELETE RESTRICT,
 ADD CONSTRAINT tarpaulin_revision_metadata_check CHECK (
  (tarpaulin_layout_revision_version=0 AND
   num_nonnulls(tarpaulin_layout_revision_file_name,tarpaulin_layout_revision_bucket,
    tarpaulin_layout_revision_object_path,tarpaulin_layout_revision_mime_type,
    tarpaulin_layout_revision_size_bytes,tarpaulin_layout_revision_sha256_hex,
    tarpaulin_layout_revision_uploaded_at,tarpaulin_layout_revision_uploaded_by,
    tarpaulin_layout_revision_approved_at,tarpaulin_layout_revision_approved_by)=0)
  OR (tarpaulin_layout_revision_version>0 AND
   num_nonnulls(tarpaulin_layout_revision_file_name,tarpaulin_layout_revision_bucket,
    tarpaulin_layout_revision_object_path,tarpaulin_layout_revision_mime_type,
    tarpaulin_layout_revision_size_bytes,tarpaulin_layout_revision_sha256_hex,
    tarpaulin_layout_revision_uploaded_at,tarpaulin_layout_revision_uploaded_by)=8
   AND btrim(tarpaulin_layout_revision_file_name)<>''
   AND tarpaulin_layout_revision_bucket='order-files'
   AND tarpaulin_layout_revision_object_path LIKE 'tarpaulin-revisions/%'
   AND tarpaulin_layout_revision_mime_type IN ('application/pdf','image/png','image/jpeg')
   AND tarpaulin_layout_revision_size_bytes BETWEEN 1 AND 104857600
   AND tarpaulin_layout_revision_sha256_hex ~ '^[0-9a-f]{64}$'
   AND ((tarpaulin_layout_revision_approved_at IS NULL AND tarpaulin_layout_revision_approved_by IS NULL)
    OR (tarpaulin_layout_revision_approved_at IS NOT NULL AND tarpaulin_layout_revision_approved_by IS NOT NULL
     AND tarpaulin_layout_revision_approved_at>=tarpaulin_layout_revision_uploaded_at))));
CREATE UNIQUE INDEX tarpaulin_revision_object_uidx ON public.order_files
 (tarpaulin_layout_revision_bucket,tarpaulin_layout_revision_object_path)
 WHERE tarpaulin_layout_revision_object_path IS NOT NULL;

-- Existing non-login function owner; no new authenticated table mutation grants.
GRANT SELECT ON public.tarpaulin_settings,public.tarpaulin_sizes,public.tarpaulin_materials,
 public.tarpaulin_rates,public.tarpaulin_addon_options,public.tarpaulin_addon_rates
 TO swiftpress_registered_order_owner;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.submission_tarpaulin_details,public.submission_tarpaulin_addons
 TO swiftpress_registered_order_owner;
GRANT SELECT ON public.order_files TO swiftpress_registered_order_owner;
GRANT SELECT ON public.profiles TO swiftpress_registered_order_owner;
GRANT UPDATE(tarpaulin_layout_revision_version,tarpaulin_layout_revision_file_name,
 tarpaulin_layout_revision_bucket,tarpaulin_layout_revision_object_path,
 tarpaulin_layout_revision_mime_type,tarpaulin_layout_revision_size_bytes,
 tarpaulin_layout_revision_sha256_hex,tarpaulin_layout_revision_uploaded_at,
 tarpaulin_layout_revision_uploaded_by,tarpaulin_layout_revision_approved_at,
 tarpaulin_layout_revision_approved_by) ON public.order_files TO swiftpress_registered_order_owner;

CREATE POLICY tarpaulin_submission_read ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
 USING(service_code='tarpaulin_printing' AND order_type='registered' AND
 ((public.current_user_role()='customer' AND customer_id=public.current_profile_id())
 OR public.is_branch_admin_for(branch_id) OR public.swiftpress_is_service_role_request()));
CREATE POLICY tarpaulin_submission_update ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
 USING(service_code='tarpaulin_printing' AND order_type='registered' AND
 ((public.current_user_role()='customer' AND customer_id=public.current_profile_id()) OR public.swiftpress_is_service_role_request()))
 WITH CHECK(service_code='tarpaulin_printing' AND order_type='registered' AND
 ((public.current_user_role()='customer' AND customer_id=public.current_profile_id()) OR public.swiftpress_is_service_role_request()));
CREATE POLICY tarpaulin_file_read ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
 USING(storage_scope='registered' AND EXISTS(SELECT 1 FROM public.order_submissions s
 WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'));
CREATE POLICY tarpaulin_file_update ON public.order_files FOR UPDATE TO swiftpress_registered_order_owner
 USING(storage_scope='registered' AND EXISTS(SELECT 1 FROM public.order_submissions s
 WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'))
 WITH CHECK(storage_scope='registered' AND EXISTS(SELECT 1 FROM public.order_submissions s
 WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'));
CREATE POLICY tarpaulin_revision_uploader_read ON public.profiles FOR SELECT TO swiftpress_registered_order_owner
 USING(public.swiftpress_is_service_role_request() AND role='branch_admin' AND is_active);
CREATE POLICY tarpaulin_estimate_write ON public.order_estimates FOR ALL TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.service_code='tarpaulin_printing'
  AND ((public.current_user_role()='customer' AND o.customer_id=public.current_profile_id())
   OR public.is_branch_admin_for(o.branch_id) OR public.swiftpress_is_service_role_request())))
 WITH CHECK(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.service_code='tarpaulin_printing'
  AND ((public.current_user_role()='customer' AND o.customer_id=public.current_profile_id())
   OR public.is_branch_admin_for(o.branch_id) OR public.swiftpress_is_service_role_request())));
CREATE POLICY tarpaulin_details_read ON public.submission_tarpaulin_details FOR SELECT TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'));
CREATE POLICY tarpaulin_details_write ON public.submission_tarpaulin_details FOR ALL TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL));
CREATE POLICY tarpaulin_addons_read ON public.submission_tarpaulin_addons FOR SELECT TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'));
CREATE POLICY tarpaulin_addons_write ON public.submission_tarpaulin_addons FOR ALL TO swiftpress_registered_order_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code='tarpaulin_printing'
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL));
CREATE POLICY tarpaulin_cost_read ON public.submission_cost_items FOR SELECT TO swiftpress_registered_order_owner
 USING(service_code='tarpaulin_printing' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id));
CREATE POLICY tarpaulin_cost_insert ON public.submission_cost_items FOR INSERT TO swiftpress_registered_order_owner
 WITH CHECK(service_code='tarpaulin_printing' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL));
CREATE POLICY tarpaulin_cost_delete ON public.submission_cost_items FOR DELETE TO swiftpress_registered_order_owner
 USING(service_code='tarpaulin_printing' AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id
 AND s.customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND s.status='draft' AND s.configuration_locked_at IS NULL));

CREATE FUNCTION public.swiftpress_tarpaulin_source(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE f public.order_files%ROWTYPE; b text; p text; m text;
BEGIN
 IF (SELECT count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL)<>1 THEN
  RAISE EXCEPTION 'Exactly one validated Tarpaulin design is required' USING ERRCODE='55000'; END IF;
 SELECT * INTO f FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL;
 IF f.validation_status IS DISTINCT FROM 'valid' OR f.page_count IS DISTINCT FROM 1
  OR f.sha256_hex IS NULL OR f.canonical_sha256_hex IS NULL OR f.size_bytes>104857600 THEN
  RAISE EXCEPTION 'Tarpaulin canonical source is unavailable' USING ERRCODE='55000'; END IF;
 IF f.extension='docx' AND f.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  AND f.preview_generated_at IS NOT NULL THEN b:=f.preview_bucket;p:=f.preview_object_path;m:='application/pdf';
 ELSIF ((f.extension='pdf' AND f.mime_type='application/pdf') OR (f.extension='png' AND f.mime_type='image/png')
  OR (f.extension IN ('jpg','jpeg') AND f.mime_type='image/jpeg')) AND f.canonical_sha256_hex=f.sha256_hex THEN
  b:=f.original_bucket;p:=f.original_object_path;m:=f.mime_type;
 ELSE RAISE EXCEPTION 'Tarpaulin canonical source is inconsistent' USING ERRCODE='55000'; END IF;
 IF b IS NULL OR p IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects o JOIN storage.buckets k ON k.id=o.bucket_id
  WHERE o.bucket_id=b AND o.name=p AND NOT k.public) THEN
  RAISE EXCEPTION 'Tarpaulin private canonical artifact is unavailable' USING ERRCODE='55000'; END IF;
 RETURN jsonb_build_object('file_id',f.id,'original_file_name',f.original_file_name,'extension',f.extension,
  'canonical_artifact_contract',1,'canonical_sha256_hex',f.canonical_sha256_hex,'canonical_page_count',1,
  'canonical_mime_type',m,'canonical_object_identity_sha256',encode(extensions.digest(convert_to(b,'UTF8')||decode('00','hex')||convert_to(p,'UTF8'),'sha256'),'hex'));
END;$fn$;

CREATE FUNCTION public.get_registered_customer_tarpaulin_configuration(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE s public.order_submissions%ROWTYPE;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id()
  AND service_code='tarpaulin_printing' AND order_type='registered' AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin configuration unavailable' USING ERRCODE='P0002'; END IF;
 RETURN jsonb_build_object('submission_id',s.id,'quantity',s.quantity,'draft',s.calculation_snapshot->'draft_tarpaulin_configuration',
  'settings',(SELECT to_jsonb(t) FROM public.tarpaulin_settings t WHERE id=1),
  'sizes',(SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.sort_order),'[]') FROM public.tarpaulin_sizes t WHERE is_active),
  'materials',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',t.id,'display_name',t.display_name,'is_default',t.is_default,'is_provisional',t.is_provisional)),'[]') FROM public.tarpaulin_materials t WHERE is_active),
  'rates',(SELECT coalesce(jsonb_agg(jsonb_build_object('size_id',t.tarpaulin_size_id,'material_id',t.tarpaulin_material_id,'amount',t.amount)),'[]') FROM public.tarpaulin_rates t WHERE is_active),
  'addons',(SELECT coalesce(jsonb_agg(jsonb_build_object('code',t.code,'display_name',t.display_name,'is_default',t.is_default,'amount',r.amount) ORDER BY t.sort_order),'[]') FROM public.tarpaulin_addon_options t JOIN public.tarpaulin_addon_rates r ON r.addon_code=t.code AND r.is_active WHERE t.is_active));
END;$fn$;

CREATE FUNCTION public.set_registered_customer_tarpaulin_configuration(p_submission_id uuid,p_size_id uuid,p_material_id uuid,
 p_landscape boolean,p_quantity integer,p_eyelets text,p_hemming boolean,p_layout boolean)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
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
   'landscape',p_landscape,'quantity',p_quantity,'eyelets',p_eyelets,'hemming',p_hemming,'layout_design',p_layout)) WHERE id=p_submission_id;
 RETURN public.get_registered_customer_tarpaulin_configuration(p_submission_id);
END;$fn$;

CREATE FUNCTION public.get_registered_customer_tarpaulin_cost_preview(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE result jsonb;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 SELECT jsonb_build_object('submission_id',s.id,'status',s.status,'is_locked',s.configuration_locked_at IS NOT NULL,
  'service',jsonb_build_object('code',s.service_code,'display_name',v.display_name),
  'branch',jsonb_build_object('id',b.id,'name',b.name,'address',b.address),
  'configuration',s.calculation_snapshot->'tarpaulin_configuration','files',s.calculation_snapshot->'files',
  'production_window',s.calculation_snapshot->'production_window',
  'cost_items',(SELECT coalesce(jsonb_agg(to_jsonb(i) ORDER BY i.id),'[]') FROM public.submission_cost_items i WHERE i.submission_id=s.id),
  'subtotal_amount',s.subtotal_amount,'addon_amount',s.addon_amount,'total_amount',s.total_amount,
  'uses_provisional_configuration',s.uses_provisional_configuration) INTO result
 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id JOIN public.services v ON v.code=s.service_code
 WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered'
  AND s.service_code='tarpaulin_printing' AND s.status IN ('draft','payment_pending') AND s.total_amount>0
  AND jsonb_typeof(s.calculation_snapshot->'tarpaulin_configuration')='object';
 IF result IS NULL THEN RAISE EXCEPTION 'Tarpaulin cost preview unavailable' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;$fn$;

CREATE FUNCTION public.calculate_registered_customer_tarpaulin_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE s public.order_submissions%ROWTYPE; d public.submission_tarpaulin_details%ROWTYPE;
 t public.tarpaulin_settings%ROWTYPE; r public.tarpaulin_rates%ROWTYPE; b public.etc_baselines%ROWTYPE;
 draft jsonb; artifact jsonb; a record; rule record; items jsonb:='[]'; units numeric; installed numeric;
 chargeable numeric; hem numeric; total numeric; extra_min integer:=0; extra_max integer:=0; provisional boolean;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id()
  AND order_type='registered' AND service_code='tarpaulin_printing' AND status='draft' AND configuration_locked_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin costing unavailable' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.services WHERE code=s.service_code AND is_active AND allows_registered_orders AND NOT requires_afa;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin service unavailable' USING ERRCODE='55000'; END IF;
 draft:=s.calculation_snapshot->'draft_tarpaulin_configuration';
 IF jsonb_typeof(draft) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Save Tarpaulin configuration first' USING ERRCODE='55000'; END IF;
 PERFORM public.set_registered_customer_tarpaulin_configuration(s.id,(draft->>'size_id')::uuid,(draft->>'material_id')::uuid,
  (draft->>'landscape')::boolean,(draft->>'quantity')::integer,draft->>'eyelets',(draft->>'hemming')::boolean,(draft->>'layout_design')::boolean);
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id;
 SELECT * INTO d FROM public.submission_tarpaulin_details WHERE submission_id=s.id;
 SELECT * INTO t FROM public.tarpaulin_settings WHERE id=1;
 SELECT * INTO r FROM public.tarpaulin_rates WHERE tarpaulin_size_id=d.tarpaulin_size_id AND tarpaulin_material_id=d.tarpaulin_material_id AND is_active;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin fixed rate unavailable' USING ERRCODE='55000'; END IF;
 SELECT * INTO b FROM public.etc_baselines WHERE service_code='tarpaulin_printing' AND is_active
  AND (branch_id=s.branch_id OR branch_id IS NULL) ORDER BY branch_id NULLS LAST LIMIT 1;
 IF NOT FOUND OR t.production_day_basis<>'calendar_days' THEN RAISE EXCEPTION 'Tarpaulin production window unavailable' USING ERRCODE='55000'; END IF;
 artifact:=public.swiftpress_tarpaulin_source(s.id);
 installed:=CASE WHEN draft->>'eyelets'='perimeter_eyelets' THEN greatest(4,ceil(d.perimeter_ft/2)) ELSE 4 END*s.quantity;
 chargeable:=greatest(installed-4*s.quantity,0);
 hem:=CASE WHEN (draft->>'hemming')::boolean THEN d.perimeter_ft*s.quantity ELSE 0 END;
 provisional:=t.is_provisional OR d.is_provisional_snapshot OR r.is_provisional OR b.is_provisional;
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,tarpaulin_rate_id,description,quantity,unit_amount,is_provisional_snapshot)
 VALUES(s.id,'tarpaulin_print','tarpaulin_printing',r.id,d.size_label_snapshot||' — '||d.material_name_snapshot,s.quantity,r.amount,r.is_provisional);
 FOR a IN SELECT o.code,o.display_name,o.is_provisional AS option_provisional,addon_rate.*
  FROM public.submission_tarpaulin_addons selected JOIN public.tarpaulin_addon_options o ON o.code=selected.addon_code
  JOIN public.tarpaulin_addon_rates addon_rate ON addon_rate.addon_code=o.code AND addon_rate.is_active WHERE selected.submission_id=s.id LOOP
  units:=CASE a.code WHEN 'perimeter_eyelets' THEN chargeable WHEN 'hemming_all_sides' THEN hem ELSE 1 END;
  extra_min:=extra_min+a.minimum_extra_seconds;extra_max:=extra_max+a.maximum_extra_seconds;
  provisional:=provisional OR a.is_provisional OR a.option_provisional;
  INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,tarpaulin_addon_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
  VALUES(s.id,(CASE a.code WHEN 'hemming_all_sides' THEN 'tarpaulin_hemming' WHEN 'layout_design' THEN 'tarpaulin_layout_design' ELSE 'tarpaulin_eyelets' END)::public.cost_item_type,
   'tarpaulin_printing',a.id,a.display_name,greatest(units,1),CASE WHEN units=0 THEN 0 ELSE a.amount END,a.is_provisional,
   jsonb_build_object('addon_code',a.code,'chargeable_units',units,'installed_eyelets',installed));
 END LOOP;
 FOR rule IN SELECT u.*,i.code AS item_code,i.base_unit FROM public.inventory_usage_rules u
  JOIN public.inventory_items i ON i.id=u.inventory_item_id AND i.is_active
  WHERE u.service_code='tarpaulin_printing' AND u.is_active
   AND (u.tarpaulin_material_id=d.tarpaulin_material_id OR u.tarpaulin_material_id IS NULL)
   AND (u.tarpaulin_addon_code IS NULL OR EXISTS(SELECT 1 FROM public.submission_tarpaulin_addons chosen_addon WHERE chosen_addon.submission_id=s.id AND chosen_addon.addon_code=u.tarpaulin_addon_code))
  ORDER BY u.inventory_item_id,u.id LOOP
  units:=CASE rule.consumption_basis WHEN 'per_square_foot' THEN d.area_sq_ft*s.quantity
   WHEN 'per_eyelet' THEN installed WHEN 'per_linear_foot' THEN hem ELSE NULL END;
  IF units IS NULL OR units<=0 THEN RAISE EXCEPTION 'Unsupported Tarpaulin inventory rule' USING ERRCODE='55000'; END IF;
  items:=items||jsonb_build_array(jsonb_build_object('usage_rule_id',rule.id,'inventory_item_id',rule.inventory_item_id,
   'inventory_item_code',rule.item_code,'base_unit',rule.base_unit,'consumption_basis',rule.consumption_basis,
   'quantity_per_unit',rule.quantity_per_unit,'required_units',round(units*rule.quantity_per_unit,4),
   'is_provisional',rule.is_provisional,'formula_parameters',rule.formula_parameters));
  provisional:=provisional OR rule.is_provisional;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(items) x WHERE (x->>'inventory_item_id')::uuid=
  (SELECT inventory_item_id FROM public.tarpaulin_materials WHERE id=d.tarpaulin_material_id)) THEN
  RAISE EXCEPTION 'Tarpaulin vinyl inventory rule unavailable' USING ERRCODE='55000'; END IF;
 SELECT sum(line_amount) INTO total FROM public.submission_cost_items WHERE submission_id=s.id;
 UPDATE public.order_submissions SET subtotal_amount=r.amount*s.quantity,addon_amount=total-r.amount*s.quantity,
  total_amount=total,uses_provisional_configuration=provisional,calculation_snapshot=jsonb_build_object(
   'version',1,'service_code','tarpaulin_printing','branch_id',s.branch_id,'draft_tarpaulin_configuration',draft,
   'files',jsonb_build_array(artifact),'inventory_usage',items,'total_amount',total,
   'tarpaulin_configuration',to_jsonb(d)||jsonb_build_object('quantity',s.quantity,'orientation',CASE WHEN (draft->>'landscape')::boolean THEN 'landscape' ELSE 'portrait' END,
    'normalized_short_side_ft',least(d.requested_width_ft,d.requested_height_ft),'normalized_long_side_ft',greatest(d.requested_width_ft,d.requested_height_ft),
    'eyelets',draft->>'eyelets','eyelet_installed_units',installed,'eyelet_chargeable_units',chargeable,'hemming_units',hem,
    'layout_design',(draft->>'layout_design')::boolean,'recommended_resolution_dpi',t.recommended_resolution_dpi,
    'selected_add_ons',(SELECT jsonb_agg(addon_code ORDER BY addon_code) FROM public.submission_tarpaulin_addons WHERE submission_id=s.id)),
   'production_window',jsonb_build_object('day_basis',t.production_day_basis,'minimum_seconds',b.minimum_duration_seconds+extra_min,
    'maximum_seconds',b.maximum_duration_seconds+extra_max,'approval_required',(draft->>'layout_design')::boolean,
    'status',CASE WHEN (draft->>'layout_design')::boolean THEN 'unavailable' ELSE 'available' END,
    'unavailable_reason',CASE WHEN (draft->>'layout_design')::boolean THEN 'Awaiting customer approval of revised artwork' END))
 WHERE id=s.id;
 RETURN public.get_registered_customer_tarpaulin_cost_preview(s.id);
END;$fn$;

CREATE FUNCTION public.proceed_registered_customer_tarpaulin_submission(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE s public.order_submissions%ROWTYPE;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Registered Customer required' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id()
 AND order_type='registered' AND service_code='tarpaulin_printing' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin submission unavailable' USING ERRCODE='P0002'; END IF;
 IF s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL THEN RETURN public.get_registered_customer_tarpaulin_cost_preview(s.id); END IF;
 PERFORM 1 FROM public.order_files WHERE submission_id=s.id AND deleted_at IS NULL FOR UPDATE;
 PERFORM public.calculate_registered_customer_tarpaulin_cost(s.id);
 UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=clock_timestamp(),
 calculation_snapshot=calculation_snapshot||jsonb_build_object('locked_at',clock_timestamp(),'locked_total_amount',total_amount)
 WHERE id=s.id AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin submission changed concurrently' USING ERRCODE='40001'; END IF;
 RETURN public.get_registered_customer_tarpaulin_cost_preview(s.id);
END;$fn$;

CREATE FUNCTION public.swiftpress_tarpaulin_production_ready(p_order_id uuid)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE; source jsonb;
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND service_code='tarpaulin_printing' AND order_type='registered';
 IF NOT FOUND THEN RETURN false; END IF;
 source:=public.swiftpress_tarpaulin_source(o.submission_id);
 IF o.pricing_snapshot->'files' IS DISTINCT FROM jsonb_build_array(source) THEN RETURN false; END IF;
 IF o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='false' THEN RETURN true; END IF;
 IF o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true' THEN RETURN false; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL;
 RETURN f.tarpaulin_layout_revision_version>0 AND f.tarpaulin_layout_revision_approved_at IS NOT NULL
  AND f.tarpaulin_layout_revision_approved_by=o.customer_id AND EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
   WHERE x.bucket_id=f.tarpaulin_layout_revision_bucket AND x.name=f.tarpaulin_layout_revision_object_path AND NOT b.public);
EXCEPTION WHEN SQLSTATE '55000' THEN RETURN false;
END;$fn$;

CREATE FUNCTION public.swiftpress_tarpaulin_refresh_estimate(p_order_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; anchor timestamptz; reason text; seconds_min integer; seconds_max integer; win jsonb;
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND service_code='tarpaulin_printing' AND status IN ('confirmed','processing');
 IF NOT FOUND THEN RETURN; END IF;
 win:=o.pricing_snapshot->'production_window';
 seconds_min:=(win->>'minimum_seconds')::integer;seconds_max:=(win->>'maximum_seconds')::integer;
 anchor:=o.confirmed_at;
 IF o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true' THEN
  SELECT tarpaulin_layout_revision_approved_at INTO anchor FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL;
  IF anchor IS NULL THEN reason:='Awaiting customer approval of revised artwork'; END IF;
 END IF;
 IF reason IS NULL AND EXISTS(SELECT 1 FROM public.branches WHERE id=o.branch_id AND queue_paused) THEN reason:='branch_queue_paused'; END IF;
 IF seconds_min IS NULL OR seconds_min<0 OR seconds_max IS NULL OR seconds_max<seconds_min THEN reason:='Tarpaulin production-window configuration unavailable'; END IF;
 INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,job_duration_seconds,earliest_ready_at,latest_ready_at,unavailable_reason,calculation_snapshot)
 VALUES(o.id,o.branch_id,'tarpaulin','production_window',CASE WHEN reason IS NULL THEN 'available'::public.estimate_status ELSE 'unavailable'::public.estimate_status END,
  coalesce(seconds_max,0),CASE WHEN reason IS NULL THEN anchor+make_interval(secs=>seconds_min) END,
  CASE WHEN reason IS NULL THEN anchor+make_interval(secs=>seconds_max) END,reason,win||jsonb_build_object('anchor',anchor))
 ON CONFLICT(order_id) DO UPDATE SET status=EXCLUDED.status,job_duration_seconds=EXCLUDED.job_duration_seconds,
  earliest_ready_at=EXCLUDED.earliest_ready_at,latest_ready_at=EXCLUDED.latest_ready_at,unavailable_reason=EXCLUDED.unavailable_reason,
  calculation_snapshot=EXCLUDED.calculation_snapshot,calculated_at=clock_timestamp();
END;$fn$;

CREATE FUNCTION public.swiftpress_tarpaulin_inventory(p_order_id uuid,p_release_id bigint DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; item record; before_quantity numeric; after_quantity numeric; result jsonb:='[]';
BEGIN
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND service_code='tarpaulin_printing';
 IF NOT FOUND OR jsonb_typeof(o.pricing_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
  OR jsonb_array_length(o.pricing_snapshot->'inventory_usage')=0 THEN RAISE EXCEPTION 'Locked Tarpaulin inventory unavailable' USING ERRCODE='55000'; END IF;
 FOR item IN SELECT (x->>'inventory_item_id')::uuid AS id,min(x->>'inventory_item_code') AS code,
  sum((x->>'required_units')::numeric) AS required FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x
  GROUP BY (x->>'inventory_item_id')::uuid ORDER BY (x->>'inventory_item_id')::uuid LOOP
  IF item.required IS NULL OR item.required<=0 THEN RAISE EXCEPTION 'Invalid locked inventory quantity' USING ERRCODE='55000'; END IF;
  SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id=o.branch_id AND inventory_item_id=item.id FOR UPDATE;
  IF NOT FOUND OR before_quantity<item.required THEN RAISE EXCEPTION 'Insufficient inventory for %',item.code USING ERRCODE='23514'; END IF;
  result:=result||jsonb_build_array(jsonb_build_object('code',item.code,'required_units',item.required,'available_units',before_quantity));
  IF p_release_id IS NOT NULL THEN
   after_quantity:=before_quantity-item.required;
   UPDATE public.branch_inventory SET quantity_on_hand=after_quantity WHERE branch_id=o.branch_id AND inventory_item_id=item.id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,
    performed_by,idempotency_key,reason,metadata)
   VALUES(o.branch_id,item.id,o.id,p_release_id,'automatic_deduction',-item.required,before_quantity,after_quantity,
    public.current_profile_id(),'release:'||o.id::text||':inventory:'||item.id::text,'Tarpaulin order release',jsonb_build_object('locked_inventory_usage',o.pricing_snapshot->'inventory_usage'));
  END IF;
 END LOOP;
 RETURN result;
END;$fn$;

CREATE FUNCTION public.record_tarpaulin_layout_revision(p_order_id uuid,p_uploaded_by uuid,p_expected_version integer,
 p_file_name text,p_object_path text,p_mime_type text,p_size_bytes bigint,p_sha256_hex text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted validation gateway required' USING ERRCODE='42501'; END IF;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_uploaded_by AND role='branch_admin' AND branch_id=o.branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Tarpaulin revision upload unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_approved_at IS NOT NULL OR p_expected_version IS DISTINCT FROM f.tarpaulin_layout_revision_version THEN
  RAISE EXCEPTION 'Tarpaulin revision changed or is already approved' USING ERRCODE='40001'; END IF;
 IF p_object_path IS NULL OR p_object_path NOT LIKE 'tarpaulin-revisions/'||o.id::text||'/%'
  OR p_object_path=f.tarpaulin_layout_revision_object_path
  OR NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
   WHERE x.bucket_id='order-files' AND x.name=p_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Validated revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET tarpaulin_layout_revision_version=tarpaulin_layout_revision_version+1,
  tarpaulin_layout_revision_file_name=p_file_name,tarpaulin_layout_revision_bucket='order-files',
  tarpaulin_layout_revision_object_path=p_object_path,tarpaulin_layout_revision_mime_type=p_mime_type,
  tarpaulin_layout_revision_size_bytes=p_size_bytes,tarpaulin_layout_revision_sha256_hex=p_sha256_hex,
  tarpaulin_layout_revision_uploaded_at=clock_timestamp(),tarpaulin_layout_revision_uploaded_by=p_uploaded_by WHERE id=f.id;
 RETURN jsonb_build_object('version',f.tarpaulin_layout_revision_version+1,'superseded_object_path',f.tarpaulin_layout_revision_object_path);
END;$fn$;

CREATE FUNCTION public.approve_tarpaulin_layout_revision(p_order_id uuid,p_expected_version integer,p_expected_sha256_hex text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Only the owning Registered Customer may approve artwork' USING ERRCODE='42501'; END IF;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND customer_id=public.current_profile_id() AND order_type='registered';
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Artwork approval unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_version=0 OR f.tarpaulin_layout_revision_approved_at IS NOT NULL
  OR f.tarpaulin_layout_revision_version IS DISTINCT FROM p_expected_version
  OR f.tarpaulin_layout_revision_sha256_hex IS DISTINCT FROM p_expected_sha256_hex THEN
  RAISE EXCEPTION 'Artwork revision changed; review the latest revision before approval' USING ERRCODE='40001'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
  WHERE x.bucket_id=f.tarpaulin_layout_revision_bucket AND x.name=f.tarpaulin_layout_revision_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET tarpaulin_layout_revision_approved_at=clock_timestamp(),tarpaulin_layout_revision_approved_by=public.current_profile_id() WHERE id=f.id;
 PERFORM public.swiftpress_tarpaulin_refresh_estimate(o.id);
 RETURN jsonb_build_object('order_id',o.id,'version',p_expected_version,'approved',true);
END;$fn$;

CREATE FUNCTION public.get_tarpaulin_order_artwork(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE result jsonb;
BEGIN
 SELECT jsonb_build_object('order_id',o.id,'configuration',o.pricing_snapshot->'tarpaulin_configuration',
  'file_id',f.id,'original_file_name',f.original_file_name,
  'source_mime_type',public.swiftpress_tarpaulin_source(o.submission_id)->>'canonical_mime_type',
  'version',f.tarpaulin_layout_revision_version,
  'revision_file_name',f.tarpaulin_layout_revision_file_name,'revision_mime_type',f.tarpaulin_layout_revision_mime_type,
  'revision_sha256_hex',f.tarpaulin_layout_revision_sha256_hex,'uploaded_at',f.tarpaulin_layout_revision_uploaded_at,
  'approved_at',f.tarpaulin_layout_revision_approved_at,'production_ready',public.swiftpress_tarpaulin_production_ready(o.id)) INTO result
 FROM public.orders o JOIN public.order_files f ON f.order_id=o.id AND f.deleted_at IS NULL
 WHERE o.id=p_order_id AND o.service_code='tarpaulin_printing' AND o.order_type='registered'
  AND ((public.current_user_role()='customer' AND o.customer_id=public.current_profile_id()) OR public.is_branch_admin_for(o.branch_id));
 IF result IS NULL THEN RAISE EXCEPTION 'Tarpaulin artwork unavailable' USING ERRCODE='42501'; END IF;
 RETURN result;
END;$fn$;

CREATE FUNCTION public.get_tarpaulin_revision_for_secure_viewer(p_order_id uuid,p_expected_version integer,p_expected_sha256_hex text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE result jsonb;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted viewer gateway required' USING ERRCODE='42501'; END IF;
 SELECT jsonb_build_object('bucket',f.tarpaulin_layout_revision_bucket,'object_path',f.tarpaulin_layout_revision_object_path,
  'mime_type',f.tarpaulin_layout_revision_mime_type,'sha256_hex',f.tarpaulin_layout_revision_sha256_hex,'file_name',f.tarpaulin_layout_revision_file_name)
 INTO result FROM public.order_files f JOIN public.orders o ON o.id=f.order_id
 WHERE o.id=p_order_id AND o.service_code='tarpaulin_printing' AND f.deleted_at IS NULL AND f.tarpaulin_layout_revision_version>0
  AND f.tarpaulin_layout_revision_version=p_expected_version AND f.tarpaulin_layout_revision_sha256_hex=p_expected_sha256_hex;
 IF result IS NULL THEN RAISE EXCEPTION 'Revision changed or unavailable' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;$fn$;

SET ROLE swiftpress_registered_order_owner;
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
    AND service_code IN ('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing')
    AND status IN ('draft','payment_pending') AND branch_locked_at IS NOT NULL;
  IF v_service_code IS NULL THEN RAISE EXCEPTION 'SwiftPress review is unavailable' USING ERRCODE = 'P0002'; END IF;
  RETURN v_service_code;
END;$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_or_create_registered_customer_paymongo_payment(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog SET statement_timeout = '60s' AS $function$
DECLARE v_customer_id uuid; v_submission public.order_submissions%ROWTYPE; v_payment public.payments%ROWTYPE; v_service_name text;
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer_id AND guest_session_id IS NULL AND order_type='registered' AND service_code IN('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing');
  IF NOT FOUND OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<=0 THEN RAISE EXCEPTION 'SwiftPress submission is not eligible for payment' USING ERRCODE='55000'; END IF;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code AND is_active;
  SELECT * INTO v_payment FROM public.payments WHERE submission_id=p_submission_id AND method='gcash_online' AND status='pending' ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN INSERT INTO public.payments(submission_id,branch_id,method,amount,provider,idempotency_key,metadata) VALUES(p_submission_id,v_submission.branch_id,'gcash_online',v_submission.total_amount,'paymongo','paymongo-checkout:'||p_submission_id::text||':'||pg_catalog.gen_random_uuid()::text,pg_catalog.jsonb_build_object('provider_api_version','v2')) RETURNING * INTO v_payment;
  ELSIF v_payment.amount<>v_submission.total_amount OR v_payment.branch_id<>v_submission.branch_id OR v_payment.provider<>'paymongo' THEN RAISE EXCEPTION 'SwiftPress pending payment is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'submission_id',v_payment.submission_id,'service_code',v_submission.service_code,'service_display_name',v_service_name,'amount',v_payment.amount,'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,'checkout_url',v_payment.metadata->>'checkout_url');
END;$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'submission_status',s.status,'total_amount',s.total_amount,'payment_id',p.id,'payment_status',p.status,'provider_reference',p.provider_reference,'order_id',o.id,'order_reference',o.order_reference,'order_status',o.status) INTO v_result FROM public.order_submissions AS s LEFT JOIN LATERAL(SELECT * FROM public.payments WHERE submission_id=s.id ORDER BY created_at DESC LIMIT 1) AS p ON true LEFT JOIN public.orders AS o ON o.id=p.order_id WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.service_code IN('book_binding','bw_print','colored_print','photo_print','tarpaulin_printing') AND s.status IN('payment_pending','converted');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress payment state is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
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
  v_lane public.queue_lane;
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
     OR v_submission.service_code NOT IN ('book_binding', 'bw_print', 'colored_print', 'photo_print', 'tarpaulin_printing')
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
  ELSIF v_submission.service_code = 'tarpaulin_printing' THEN
    IF v_submission.calculation_snapshot->'files' IS DISTINCT FROM
       pg_catalog.jsonb_build_array(public.swiftpress_tarpaulin_source(v_submission.id))
       OR v_submission.calculation_snapshot->>'service_code' IS DISTINCT FROM 'tarpaulin_printing'
       OR v_submission.calculation_snapshot->>'branch_id' IS DISTINCT FROM v_submission.branch_id::text
       OR v_submission.calculation_snapshot->'tarpaulin_configuration'->>'quantity' IS DISTINCT FROM v_submission.quantity::text
       OR pg_catalog.jsonb_typeof(v_submission.calculation_snapshot->'inventory_usage') IS DISTINCT FROM 'array'
       OR (SELECT pg_catalog.sum(line_amount) FROM public.submission_cost_items WHERE submission_id=v_submission.id) IS DISTINCT FROM v_submission.total_amount THEN
      RAISE EXCEPTION 'SwiftPress Tarpaulin locked production snapshot is invalid' USING ERRCODE='55000';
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

  v_lane:=CASE WHEN v_submission.service_code='tarpaulin_printing' THEN 'tarpaulin'::public.queue_lane ELSE 'standard'::public.queue_lane END;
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
    v_lane, v_submission.quantity, v_submission.paper_size,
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
    pg_catalog.hashtextextended(v_submission.branch_id::text || ':' || v_lane::text, 0)
  );
  SELECT COALESCE(pg_catalog.max(position), 0) + 1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id = v_submission.branch_id
    AND queue_lane = v_lane AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
  VALUES (v_order_id, v_submission.branch_id, v_lane, v_queue_position, p_paid_at);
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
      'Your %s order has been paid and added to the %s queue.', v_service_name, CASE WHEN v_lane='tarpaulin' THEN 'Tarpaulin' ELSE 'Standard' END
    ),
    pg_catalog.jsonb_build_object('order_reference', v_order_reference)
  );
  IF v_lane='tarpaulin' THEN
    PERFORM public.swiftpress_tarpaulin_refresh_estimate(v_order_id);
  ELSE
    PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'payment_id', v_payment.id, 'order_id', v_order_id,
    'order_reference', v_order_reference, 'status', 'successful',
    'already_finalized', false
  );
END;
$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.mark_tarpaulin_order_ready(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_now timestamptz:=pg_catalog.clock_timestamp(); v_token text; v_hash text; v_fingerprint text; v_key text;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id AND status='processing' AND service_code='tarpaulin_printing' FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress Ready transition is unavailable' USING ERRCODE='42501'; END IF;
  IF NOT public.swiftpress_tarpaulin_production_ready(p_order_id) THEN RAISE EXCEPTION 'Approved production artwork unavailable' USING ERRCODE='55000'; END IF;
  v_key:=pg_catalog.current_setting('app.settings.jwt_secret',true); IF v_key IS NULL OR pg_catalog.length(v_key)<32 THEN RAISE EXCEPTION 'SwiftPress claim-token encryption is not configured' USING ERRCODE='55000'; END IF;
  v_token:=pg_catalog.lpad((100000+((('x'||pg_catalog.encode(extensions.gen_random_bytes(4),'hex'))::bit(32)::bigint%900000)))::text,6,'0');
  v_hash:=extensions.crypt(v_token,extensions.gen_salt('bf',10)); v_fingerprint:=pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token,'sha256'),'hex'),1,12);
  UPDATE public.orders SET status='ready_for_claiming',ready_at=v_now WHERE id=p_order_id; DELETE FROM public.order_estimates WHERE order_id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'processing','ready_for_claiming','admin',public.current_profile_id(),'Production completed',v_now);
  INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by) VALUES(p_order_id,1,'active',v_hash,pg_catalog.encode(extensions.pgp_sym_encrypt(v_token,v_key,'cipher-algo=aes256,compress-algo=0'),'base64'),v_fingerprint,public.current_profile_id());
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'ready_for_claiming','Order ready for claiming','Your Tarpaulin order is ready. Open the order to view your secure claim PIN.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','ready_for_claiming');
END;$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.release_tarpaulin_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_inventory_usage jsonb; v_inventory_item_id uuid; v_inventory_item_code text;
  v_coefficient numeric(14,4); v_quantity integer;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'tarpaulin_printing' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Photo order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  IF NOT public.swiftpress_tarpaulin_production_ready(p_order_id) THEN RAISE EXCEPTION 'Approved production artwork unavailable' USING ERRCODE='55000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','tarpaulin_printing'),v_now) RETURNING id INTO v_release_id;
  PERFORM public.swiftpress_tarpaulin_inventory(p_order_id,v_release_id);
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Tarpaulin order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;$function$;
RESET ROLE;

SET ROLE swiftpress_file_validation_owner;
CREATE OR REPLACE FUNCTION public.record_registered_customer_canonical_artifact(
  p_file_id uuid,
  p_expected_original_object_path text,
  p_canonical_sha256_hex text
)
RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_file record;
  v_bucket text;
  v_path text;
BEGIN
  IF p_canonical_sha256_hex IS NULL
     OR p_canonical_sha256_hex !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact fingerprint is invalid' USING ERRCODE='22023';
  END IF;

  SELECT file_record.id,file_record.extension,file_record.mime_type,
    file_record.sha256_hex,file_record.page_count,file_record.original_bucket,
    file_record.original_object_path,file_record.preview_bucket,
    file_record.preview_object_path,file_record.preview_generated_at,
    file_record.canonical_sha256_hex
  INTO v_file
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id=file_record.submission_id
  WHERE file_record.id=p_file_id
    AND file_record.original_object_path=p_expected_original_object_path
    AND file_record.storage_scope='registered'
    AND file_record.order_id IS NULL
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status='valid'
    AND file_record.sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND submission_record.order_type='registered'
    AND submission_record.status='draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE OF file_record;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress file is not eligible for canonical artifact completion' USING ERRCODE='P0002';
  END IF;

  IF v_file.extension='pdf' AND v_file.mime_type='application/pdf' THEN
    IF p_canonical_sha256_hex<>v_file.sha256_hex THEN
      RAISE EXCEPTION 'SwiftPress uploaded PDF fingerprint is inconsistent' USING ERRCODE='55000';
    END IF;
    v_bucket:=v_file.original_bucket;
    v_path:=v_file.original_object_path;
  ELSIF ((v_file.extension='png' AND v_file.mime_type='image/png')
      OR (v_file.extension IN ('jpg','jpeg') AND v_file.mime_type='image/jpeg'))
    AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
      WHERE f.id=p_file_id AND s.service_code='tarpaulin_printing') THEN
    IF p_canonical_sha256_hex IS DISTINCT FROM v_file.sha256_hex OR v_file.page_count IS DISTINCT FROM 1 THEN
      RAISE EXCEPTION 'Tarpaulin image fingerprint is inconsistent' USING ERRCODE='55000';
    END IF;
    v_bucket:=v_file.original_bucket;
    v_path:=v_file.original_object_path;
  ELSIF v_file.extension='docx'
    AND v_file.mime_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    AND v_file.preview_bucket IS NOT NULL
    AND v_file.preview_object_path IS NOT NULL
    AND v_file.preview_generated_at IS NOT NULL THEN
    v_bucket:=v_file.preview_bucket;
    v_path:=v_file.preview_object_path;
  ELSE
    RAISE EXCEPTION 'SwiftPress canonical artifact format metadata is inconsistent' USING ERRCODE='55000';
  END IF;

  PERFORM 1 FROM storage.buckets AS bucket_record
  WHERE bucket_record.id=v_bucket AND bucket_record.public=false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact bucket is unavailable or public' USING ERRCODE='55000';
  END IF;
  PERFORM 1 FROM storage.objects AS object_record
  WHERE object_record.bucket_id=v_bucket AND object_record.name=v_path;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact object is unavailable' USING ERRCODE='55000';
  END IF;

  IF v_file.canonical_sha256_hex IS NOT NULL THEN
    IF v_file.canonical_sha256_hex<>p_canonical_sha256_hex THEN
      RAISE EXCEPTION 'SwiftPress canonical artifact cannot be substituted' USING ERRCODE='55000';
    END IF;
    RETURN v_file.id;
  END IF;

  UPDATE public.order_files
  SET canonical_sha256_hex=p_canonical_sha256_hex
  WHERE id=v_file.id AND canonical_sha256_hex IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact changed concurrently' USING ERRCODE='40001';
  END IF;
  RETURN v_file.id;
END;
$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.enforce_canonical_artifact_lock()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_row public.order_files%ROWTYPE; v_identity text;
BEGIN
  IF NEW.service_code='tarpaulin_printing' THEN
    IF OLD.configuration_locked_at IS NULL AND NEW.configuration_locked_at IS NOT NULL THEN
      IF NEW.calculation_snapshot->'files' IS DISTINCT FROM
         pg_catalog.jsonb_build_array(public.swiftpress_tarpaulin_source(NEW.id)) THEN
        RAISE EXCEPTION 'Tarpaulin Proceed canonical identity is inconsistent' USING ERRCODE='55000';
      END IF;
    END IF;
    RETURN NEW;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.services AS service_record
    WHERE service_record.code=NEW.service_code
      AND service_record.requires_afa=true
      AND service_record.allowed_extensions @> ARRAY['docx']::text[]
  ) THEN
    RETURN NEW;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.order_files AS candidate
    WHERE candidate.submission_id=NEW.id
      AND candidate.deleted_at IS NULL
      AND candidate.extension IN ('pdf','docx')
  ) THEN
    RETURN NEW;
  END IF;
  IF OLD.configuration_locked_at IS NOT NULL OR NEW.configuration_locked_at IS NULL THEN RETURN NEW; END IF;
  FOR v_row IN SELECT * FROM public.order_files WHERE submission_id=NEW.id AND deleted_at IS NULL LOOP
    IF v_row.canonical_sha256_hex IS NULL THEN
      RAISE EXCEPTION 'SwiftPress canonical production artifact fingerprint is unavailable' USING ERRCODE='55000';
    END IF;
    v_identity:=pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_bucket ELSE v_row.preview_bucket END),'UTF8')||
      pg_catalog.decode('00','hex')||
      pg_catalog.convert_to((CASE v_row.extension WHEN 'pdf' THEN v_row.original_object_path ELSE v_row.preview_object_path END),'UTF8'),
      'sha256'),'hex');
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(NEW.calculation_snapshot->'files') AS snapshot(value)
      WHERE snapshot.value->>'file_id'=v_row.id::text
        AND snapshot.value->>'canonical_artifact_contract'='1'
        AND snapshot.value->>'canonical_object_identity_sha256'=v_identity
        AND snapshot.value->>'canonical_mime_type'='application/pdf'
        AND snapshot.value->>'canonical_sha256_hex'=v_row.canonical_sha256_hex
        AND (snapshot.value->>'canonical_page_count')::integer=v_row.page_count) THEN
      RAISE EXCEPTION 'SwiftPress Proceed canonical artifact identity is inconsistent' USING ERRCODE='55000';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;
RESET ROLE;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_canonical_artifact_for_secure_viewer(p_file_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_artifact jsonb;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'id', file_record.id,
    'extension', file_record.extension,
    'mime_type', file_record.mime_type,
    'sha256_hex', file_record.sha256_hex,
    'canonical_sha256_hex', file_record.canonical_sha256_hex,
    'original_bucket', file_record.original_bucket,
    'original_object_path', file_record.original_object_path,
    'preview_bucket', file_record.preview_bucket,
    'preview_object_path', file_record.preview_object_path,
    'page_count', file_record.page_count
  )
  INTO v_artifact
  FROM public.order_files AS file_record
  WHERE file_record.id = p_file_id
    AND file_record.storage_scope = 'registered'
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status = 'valid'
    AND file_record.canonical_sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND CASE file_record.extension
      WHEN 'pdf' THEN
        file_record.mime_type = 'application/pdf'
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND file_record.original_bucket IS NOT NULL
        AND file_record.original_object_path IS NOT NULL
      WHEN 'docx' THEN
        file_record.mime_type = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        AND file_record.preview_bucket IS NOT NULL
        AND file_record.preview_object_path IS NOT NULL
        AND file_record.preview_generated_at IS NOT NULL
      WHEN 'png' THEN file_record.mime_type='image/png' AND file_record.page_count=1
        AND file_record.sha256_hex=file_record.canonical_sha256_hex
        AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=file_record.submission_id AND s.service_code='tarpaulin_printing')
      WHEN 'jpg' THEN file_record.mime_type='image/jpeg' AND file_record.page_count=1
        AND file_record.sha256_hex=file_record.canonical_sha256_hex
        AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=file_record.submission_id AND s.service_code='tarpaulin_printing')
      WHEN 'jpeg' THEN file_record.mime_type='image/jpeg' AND file_record.page_count=1
        AND file_record.sha256_hex=file_record.canonical_sha256_hex
        AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=file_record.submission_id AND s.service_code='tarpaulin_printing')
      ELSE false
    END;

  IF v_artifact IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical viewer artifact is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_artifact;
END;
$function$;
RESET ROLE;

CREATE FUNCTION public.get_branch_tarpaulin_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE branch uuid; result jsonb;
BEGIN
 branch:=public.current_branch_id();
 IF branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'Assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',o.id,'order_reference',o.order_reference,'customer_name',o.customer_display_name_snapshot,
  'status',o.status,'position',q.position,'artwork',public.get_tarpaulin_order_artwork(o.id),
  'estimate',jsonb_build_object('status',CASE WHEN b.queue_paused THEN 'unavailable' ELSE e.status::text END,
   'earliest_ready_at',CASE WHEN NOT b.queue_paused THEN e.earliest_ready_at END,'latest_ready_at',CASE WHEN NOT b.queue_paused THEN e.latest_ready_at END,
   'unavailable_reason',CASE WHEN b.queue_paused THEN 'branch_queue_paused' ELSE e.unavailable_reason END),
  'inventory',(SELECT coalesce(jsonb_agg(jsonb_build_object('code',x->>'inventory_item_code','required_units',x->'required_units',
   'available_units',coalesce(i.quantity_on_hand,0),'sufficient',coalesce(i.quantity_on_hand,0)>=(x->>'required_units')::numeric)),'[]')
   FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x LEFT JOIN public.branch_inventory i
    ON i.branch_id=o.branch_id AND i.inventory_item_id=(x->>'inventory_item_id')::uuid))
  ORDER BY CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,q.position NULLS LAST,o.confirmed_at),'[]') INTO result
 FROM public.orders o JOIN public.branches b ON b.id=o.branch_id
 LEFT JOIN public.queue_entries q ON q.order_id=o.id AND q.removed_at IS NULL
 LEFT JOIN public.order_estimates e ON e.order_id=o.id
 WHERE o.branch_id=branch AND o.service_code='tarpaulin_printing' AND o.queue_lane='tarpaulin' AND o.status IN ('confirmed','processing','ready_for_claiming');
 RETURN result;
END;$fn$;

SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_order_detail(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE result jsonb;
BEGIN
 IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
  RAISE EXCEPTION 'SwiftPress order details require an active Registered Customer profile' USING ERRCODE='42501'; END IF;
 SELECT jsonb_build_object(
  'id',o.id,'order_reference',o.order_reference,'status',o.status,'service_code',o.service_code,
  'service_display_name',o.service_display_name_snapshot,'branch_name',b.name,'quantity',o.quantity,
  'paper_size',o.paper_size,'paper_stock_display_name',CASE WHEN o.service_code='colored_print' THEN o.pricing_snapshot->>'paper_stock_display_name' END,
  'total_pages',o.total_pages,'printable_pages',CASE WHEN o.service_code IN ('bw_print','colored_print') THEN (o.pricing_snapshot->>'printable_pages_per_copy')::integer END,
  'blank_pages',CASE WHEN o.service_code IN ('bw_print','colored_print') THEN (o.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer END,
  'photo_configuration',CASE WHEN o.service_code='photo_print' THEN o.pricing_snapshot->'photo_configuration' END,
  'tarpaulin_configuration',CASE WHEN o.service_code='tarpaulin_printing' THEN o.pricing_snapshot->'tarpaulin_configuration' END,
  'total_amount',o.total_amount,'created_at',o.created_at,'confirmed_at',o.confirmed_at,
  'processing_started_at',o.processing_started_at,'ready_at',o.ready_at,'completed_at',o.completed_at,
  'estimate',CASE WHEN e.order_id IS NULL THEN NULL ELSE jsonb_build_object('status',e.status,'earliest_ready_at',e.earliest_ready_at,
   'latest_ready_at',e.latest_ready_at,'unavailable_reason',e.unavailable_reason) END,
  'files',coalesce((SELECT jsonb_agg(jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,
   'page_count',f.page_count,'created_at',f.created_at) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.order_id=o.id),'[]'),
  'history',coalesce((SELECT jsonb_agg(jsonb_build_object('from_status',h.from_status,'to_status',h.to_status,
   'changed_at',h.changed_at,'reason',h.reason) ORDER BY h.changed_at) FROM public.order_status_history h WHERE h.order_id=o.id),'[]'),
  'cost_items',coalesce(o.pricing_snapshot->'cost_items','[]'),'page_analyses',coalesce(o.pricing_snapshot->'page_analyses','[]'),
  'finishing_items',coalesce(o.pricing_snapshot->'finishing_items','[]')) INTO result
 FROM public.orders o JOIN public.branches b ON b.id=o.branch_id LEFT JOIN public.order_estimates e ON e.order_id=o.id
 WHERE o.id=p_order_id AND o.customer_id=public.current_profile_id() AND o.order_type='registered';
 IF result IS NULL THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;$fn$;
RESET ROLE;

CREATE FUNCTION public.start_next_tarpaulin_order(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE branch uuid; expected uuid; current_time_value timestamptz:=clock_timestamp();
BEGIN
 branch:=public.current_branch_id();
 IF branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'Assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(branch::text||':tarpaulin',0));
 IF EXISTS(SELECT 1 FROM public.branches WHERE id=branch AND queue_paused) THEN RAISE EXCEPTION 'Branch queue is paused' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM public.orders WHERE branch_id=branch AND queue_lane='tarpaulin' AND status='processing') THEN
  RAISE EXCEPTION 'Tarpaulin lane already has a Processing order' USING ERRCODE='55000'; END IF;
 SELECT o.id INTO expected FROM public.orders o JOIN public.queue_entries q ON q.order_id=o.id
 WHERE o.branch_id=branch AND o.service_code='tarpaulin_printing' AND o.queue_lane='tarpaulin'
  AND o.status='confirmed' AND q.removed_at IS NULL AND public.swiftpress_tarpaulin_production_ready(o.id)
 ORDER BY q.position,o.confirmed_at LIMIT 1 FOR UPDATE OF o,q;
 IF expected IS NULL OR expected<>p_order_id THEN RAISE EXCEPTION 'Only the next eligible Tarpaulin order may start Processing' USING ERRCODE='55000'; END IF;
 IF NOT public.swiftpress_tarpaulin_production_ready(expected) THEN RAISE EXCEPTION 'Approved production artwork unavailable' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_tarpaulin_inventory(expected);
 UPDATE public.orders SET status='processing',processing_started_at=current_time_value WHERE id=expected;
 UPDATE public.queue_entries SET removed_at=current_time_value,removal_reason='processing_started' WHERE order_id=expected AND removed_at IS NULL;
 INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
 VALUES(expected,'confirmed','processing','admin',public.current_profile_id(),'Tarpaulin production started',current_time_value);
 RETURN jsonb_build_object('order_id',expected,'status','processing');
END;$fn$;

CREATE FUNCTION public.guard_tarpaulin_artifact_mutation()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE s public.order_submissions%ROWTYPE; before_revision jsonb; after_revision jsonb;
BEGIN
 SELECT * INTO s FROM public.order_submissions WHERE id=OLD.submission_id;
 IF s.service_code IS DISTINCT FROM 'tarpaulin_printing' THEN RETURN NEW; END IF;
 SELECT jsonb_object_agg(key,value) INTO before_revision FROM jsonb_each(to_jsonb(OLD)) WHERE key LIKE 'tarpaulin_layout_revision_%';
 SELECT jsonb_object_agg(key,value) INTO after_revision FROM jsonb_each(to_jsonb(NEW)) WHERE key LIKE 'tarpaulin_layout_revision_%';
 IF before_revision IS DISTINCT FROM after_revision THEN
  IF OLD.tarpaulin_layout_revision_approved_at IS NOT NULL THEN RAISE EXCEPTION 'Approved artwork revision is immutable' USING ERRCODE='55000'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.id=OLD.order_id AND o.status='confirmed'
    AND o.service_code='tarpaulin_printing' AND o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true') THEN
   RAISE EXCEPTION 'Layout revision unavailable for this order' USING ERRCODE='55000'; END IF;
  IF NEW.tarpaulin_layout_revision_version=OLD.tarpaulin_layout_revision_version THEN
   IF NEW.tarpaulin_layout_revision_approved_at IS NULL OR NEW.tarpaulin_layout_revision_approved_by IS DISTINCT FROM s.customer_id
    OR (before_revision-ARRAY['tarpaulin_layout_revision_approved_at','tarpaulin_layout_revision_approved_by']) IS DISTINCT FROM
       (after_revision-ARRAY['tarpaulin_layout_revision_approved_at','tarpaulin_layout_revision_approved_by']) THEN
    RAISE EXCEPTION 'Invalid revision approval mutation' USING ERRCODE='55000'; END IF;
  ELSIF NEW.tarpaulin_layout_revision_version<>OLD.tarpaulin_layout_revision_version+1 OR NEW.tarpaulin_layout_revision_approved_at IS NOT NULL THEN
   RAISE EXCEPTION 'Invalid revision replacement' USING ERRCODE='55000'; END IF;
 END IF;
 IF s.configuration_locked_at IS NOT NULL AND ROW(NEW.original_file_name,NEW.extension,NEW.mime_type,NEW.size_bytes,NEW.submission_id,NEW.file_sequence,NEW.validation_status)
  IS DISTINCT FROM ROW(OLD.original_file_name,OLD.extension,OLD.mime_type,OLD.size_bytes,OLD.submission_id,OLD.file_sequence,OLD.validation_status) THEN
  RAISE EXCEPTION 'Locked source artwork provenance is immutable' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END;$fn$;
CREATE TRIGGER guard_tarpaulin_artifact_mutation BEFORE UPDATE ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.guard_tarpaulin_artifact_mutation();

CREATE FUNCTION public.refresh_tarpaulin_queue_pause()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE item record;
BEGIN
 IF NEW.queue_paused IS DISTINCT FROM OLD.queue_paused THEN
  FOR item IN SELECT id FROM public.orders WHERE branch_id=NEW.id AND service_code='tarpaulin_printing' AND status IN ('confirmed','processing') LOOP
   PERFORM public.swiftpress_tarpaulin_refresh_estimate(item.id);
  END LOOP;
 END IF;
 RETURN NEW;
END;$fn$;
CREATE TRIGGER refresh_tarpaulin_queue_pause AFTER UPDATE OF queue_paused ON public.branches
 FOR EACH ROW EXECUTE FUNCTION public.refresh_tarpaulin_queue_pause();

-- Function ownership and narrow EXECUTE grants follow below.
GRANT USAGE ON SCHEMA storage TO swiftpress_registered_order_owner;
GRANT SELECT(id,public) ON storage.buckets TO swiftpress_registered_order_owner;
GRANT SELECT(bucket_id,name) ON storage.objects TO swiftpress_registered_order_owner;
CREATE POLICY tarpaulin_private_bucket_owner_read ON storage.buckets FOR SELECT TO swiftpress_registered_order_owner
 USING(id='order-files' AND NOT public);
CREATE POLICY tarpaulin_private_artifact_owner_read ON storage.objects FOR SELECT TO swiftpress_registered_order_owner
 USING(bucket_id='order-files' AND (
  EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
   WHERE s.service_code='tarpaulin_printing' AND f.deleted_at IS NULL AND
    ((f.original_bucket=storage.objects.bucket_id AND f.original_object_path=storage.objects.name)
     OR (f.preview_bucket=storage.objects.bucket_id AND f.preview_object_path=storage.objects.name)
     OR (f.tarpaulin_layout_revision_bucket=storage.objects.bucket_id AND f.tarpaulin_layout_revision_object_path=storage.objects.name)))
  OR (public.swiftpress_is_service_role_request() AND name LIKE 'tarpaulin-revisions/%')));

DO $ownership$
DECLARE f record; target_owner text;
BEGIN
 FOR f IN SELECT p.oid,p.proname FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname IN ('swiftpress_tarpaulin_source','get_registered_customer_tarpaulin_configuration','set_registered_customer_tarpaulin_configuration','get_registered_customer_tarpaulin_cost_preview','calculate_registered_customer_tarpaulin_cost','proceed_registered_customer_tarpaulin_submission','swiftpress_tarpaulin_production_ready','swiftpress_tarpaulin_refresh_estimate','swiftpress_tarpaulin_inventory','record_tarpaulin_layout_revision','approve_tarpaulin_layout_revision','get_tarpaulin_order_artwork','get_tarpaulin_revision_for_secure_viewer','get_registered_customer_review_service','get_or_create_registered_customer_paymongo_payment','get_registered_customer_payment_state','confirm_registered_customer_paymongo_payment','mark_tarpaulin_order_ready','release_tarpaulin_order','record_registered_customer_canonical_artifact','enforce_canonical_artifact_lock','get_canonical_artifact_for_secure_viewer','get_branch_tarpaulin_queue','start_next_tarpaulin_order','guard_tarpaulin_artifact_mutation','refresh_tarpaulin_queue_pause','get_registered_customer_order_detail') LOOP
  target_owner:=CASE WHEN f.proname='record_registered_customer_canonical_artifact' THEN 'swiftpress_file_validation_owner' ELSE 'swiftpress_registered_order_owner' END;
  EXECUTE pg_catalog.format('ALTER FUNCTION %s OWNER TO %I',f.oid::regprocedure,target_owner);
  EXECUTE pg_catalog.format('SET LOCAL ROLE %I',target_owner);
  EXECUTE pg_catalog.format('REVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated,service_role',f.oid::regprocedure);
  IF f.proname IN ('get_registered_customer_tarpaulin_configuration','set_registered_customer_tarpaulin_configuration','get_registered_customer_tarpaulin_cost_preview','calculate_registered_customer_tarpaulin_cost','proceed_registered_customer_tarpaulin_submission','approve_tarpaulin_layout_revision','get_tarpaulin_order_artwork','get_branch_tarpaulin_queue','start_next_tarpaulin_order','mark_tarpaulin_order_ready','release_tarpaulin_order','get_registered_customer_review_service','get_or_create_registered_customer_paymongo_payment','get_registered_customer_payment_state','get_registered_customer_order_detail') THEN EXECUTE pg_catalog.format('GRANT EXECUTE ON FUNCTION %s TO authenticated',f.oid::regprocedure); END IF;
  IF f.proname IN ('record_tarpaulin_layout_revision','get_tarpaulin_revision_for_secure_viewer','record_registered_customer_canonical_artifact','get_canonical_artifact_for_secure_viewer','confirm_registered_customer_paymongo_payment') THEN EXECUTE pg_catalog.format('GRANT EXECUTE ON FUNCTION %s TO service_role',f.oid::regprocedure); END IF;
  RESET ROLE;
 END LOOP;
END;$ownership$;
REVOKE swiftpress_registered_order_owner,swiftpress_file_validation_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_file_validation_owner;
NOTIFY pgrst,'reload schema';

COMMIT;
