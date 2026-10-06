BEGIN;
GRANT swiftpress_notification_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
-- Confirmed/Ready/Completed remain with their current explicit producers.
CREATE FUNCTION public.swiftpress_notify_customer_processing() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.order_type='registered' AND NEW.customer_id IS NOT NULL AND OLD.status IS DISTINCT FROM NEW.status AND NEW.status='processing' THEN
 INSERT INTO public.notifications(customer_id,order_id,type,title,body,data)
 VALUES(NEW.customer_id,NEW.id,'processing','Order processing','Your '||NEW.service_display_name_snapshot||' order is now being processed.',jsonb_build_object('order_reference',NEW.order_reference));
 END IF;
 RETURN NEW;
END;$f$;
CREATE FUNCTION public.swiftpress_notify_tarpaulin_revision() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o public.orders%ROWTYPE;v_type text;v_data jsonb;
BEGIN
 IF NEW.deleted_at IS NOT NULL OR NEW.order_id IS NULL OR NEW.tarpaulin_layout_revision_version<=0 OR NEW.tarpaulin_layout_revision_version IS DISTINCT FROM OLD.tarpaulin_layout_revision_version THEN RETURN NEW; END IF;
 IF OLD.tarpaulin_layout_revision_approved_at IS NULL AND NEW.tarpaulin_layout_revision_approved_at IS NOT NULL THEN v_type:='tarpaulin_approved';
 ELSIF OLD.tarpaulin_layout_revision_changes_requested_at IS NULL AND NEW.tarpaulin_layout_revision_changes_requested_at IS NOT NULL THEN v_type:='tarpaulin_changes_requested';
 ELSE RETURN NEW; END IF;
 SELECT * INTO o FROM public.orders WHERE id=NEW.order_id AND order_type='registered' AND service_code='tarpaulin_printing';
 IF NOT FOUND THEN RETURN NEW; END IF;
 v_data:=jsonb_build_object('order_id',o.id,'order_reference',o.order_reference,'revision_version',NEW.tarpaulin_layout_revision_version,'event_type',v_type);
 IF v_type='tarpaulin_changes_requested' THEN v_data:=v_data||jsonb_build_object('change_request',NEW.tarpaulin_layout_revision_change_request); END IF;
 PERFORM public.swiftpress_emit_staff_notification(gen_random_uuid(),o.branch_id,v_type,o.id,NULL,
 CASE WHEN v_type='tarpaulin_approved' THEN 'Tarpaulin artwork approved' ELSE 'Tarpaulin changes requested' END,
 o.order_reference||': revision '||NEW.tarpaulin_layout_revision_version||CASE WHEN v_type='tarpaulin_approved' THEN ' approved by the customer.' ELSE ' needs changes requested by the customer.' END,v_data);
 RETURN NEW;
END;$f$;
CREATE FUNCTION public.swiftpress_notify_inventory_state() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_old text;v_new text;i public.inventory_items%ROWTYPE;b public.branches%ROWTYPE;
BEGIN
 v_old:=CASE WHEN OLD.quantity_on_hand=0 THEN 'out_of_stock' WHEN OLD.quantity_on_hand<=OLD.minimum_threshold THEN 'low_stock' ELSE 'in_stock' END;
 v_new:=CASE WHEN NEW.quantity_on_hand=0 THEN 'out_of_stock' WHEN NEW.quantity_on_hand<=NEW.minimum_threshold THEN 'low_stock' ELSE 'in_stock' END;
 IF v_new=v_old OR v_new='in_stock' THEN RETURN NEW; END IF;
 SELECT * INTO b FROM public.branches WHERE id=NEW.branch_id AND is_active;
 IF NOT FOUND THEN RETURN NEW; END IF;
 SELECT * INTO i FROM public.inventory_items WHERE id=NEW.inventory_item_id;
 PERFORM public.swiftpress_emit_staff_notification(gen_random_uuid(),b.id,'inventory_'||v_new,NULL,i.id,
 b.name||': '||CASE WHEN v_new='out_of_stock' THEN 'Out of Stock' ELSE 'Low Stock' END,
 i.display_name||' at '||b.name||': '||NEW.quantity_on_hand||' '||i.base_unit||'; threshold '||NEW.minimum_threshold||'.',
 jsonb_build_object('branch_id',b.id,'branch_name',b.name,'inventory_item_id',i.id,'item_code',i.code,'item_display_name',i.display_name,'quantity_on_hand',NEW.quantity_on_hand,'minimum_threshold',NEW.minimum_threshold,'base_unit',i.base_unit,'stock_status',v_new));
 RETURN NEW;
END;$f$;
REVOKE ALL ON FUNCTION public.swiftpress_notify_customer_processing(),public.swiftpress_notify_tarpaulin_revision(),public.swiftpress_notify_inventory_state() FROM PUBLIC,anon,authenticated,service_role;
-- The non-superuser migration role needs EXECUTE only while attaching triggers.
GRANT EXECUTE ON FUNCTION public.swiftpress_notify_customer_processing(),public.swiftpress_notify_tarpaulin_revision(),public.swiftpress_notify_inventory_state() TO postgres;
RESET ROLE;
CREATE TRIGGER orders_notification_processing AFTER UPDATE OF status ON public.orders FOR EACH ROW EXECUTE FUNCTION public.swiftpress_notify_customer_processing();
CREATE TRIGGER order_files_notification_revision AFTER UPDATE OF tarpaulin_layout_revision_approved_at,tarpaulin_layout_revision_changes_requested_at ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.swiftpress_notify_tarpaulin_revision();
CREATE TRIGGER branch_inventory_notification_state AFTER UPDATE OF quantity_on_hand,minimum_threshold ON public.branch_inventory FOR EACH ROW EXECUTE FUNCTION public.swiftpress_notify_inventory_state();
SET LOCAL ROLE swiftpress_notification_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_notify_customer_processing(),public.swiftpress_notify_tarpaulin_revision(),public.swiftpress_notify_inventory_state() FROM postgres;
CREATE FUNCTION public.swiftpress_notify_configuration_changes(p_area text,p_before jsonb,p_after jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_changes jsonb;v_service text;v_label text;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('field',k,'field_label',coalesce(p_after->k->>'label',p_before->k->>'label'),
 'old_value',p_before->k->'value','new_value',p_after->k->'value','unit',coalesce(p_after->k->'unit',p_before->k->'unit')) ORDER BY k),
 CASE WHEN count(DISTINCT coalesce(p_after->k->>'service',p_before->k->>'service'))=1 THEN min(coalesce(p_after->k->>'service',p_before->k->>'service')) END
 INTO v_changes,v_service FROM (SELECT jsonb_object_keys(p_before||p_after) k) keys
 WHERE p_before->k->'value' IS DISTINCT FROM p_after->k->'value';
 IF v_changes IS NULL THEN RETURN; END IF;
 SELECT display_name INTO v_label FROM public.services WHERE code=v_service;
 PERFORM public.swiftpress_emit_staff_notification(gen_random_uuid(),NULL,'global_configuration_changed',NULL,NULL,
 initcap(replace(p_area,'_',' '))||' changed',jsonb_array_length(v_changes)||' operational values changed.',
 jsonb_build_object('configuration_area',p_area,'configuration_label',initcap(replace(p_area,'_',' ')),'service_code',v_service,'service_label',v_label,'actor_role','super_admin','changes',v_changes));
END;$f$;
REVOKE ALL ON FUNCTION public.swiftpress_notify_configuration_changes(text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_notify_configuration_changes(text,jsonb,jsonb) TO swiftpress_super_admin_configuration_owner;
RESET ROLE;
GRANT SELECT ON public.services TO swiftpress_notification_owner;
CREATE POLICY services_notification_read ON public.services FOR SELECT TO swiftpress_notification_owner USING(true);
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;
REVOKE swiftpress_notification_owner FROM postgres GRANTED BY postgres;

-- Snapshot runs with the existing configuration owner's existing read authority.
-- Retain post-retry-safety identities, metadata and ADMIN-only owner memberships.
DO $notification_preflight$
DECLARE v_baseline jsonb; v_owner text := 'swiftpress_super_admin_configuration_owner';
BEGIN
  IF pg_catalog.has_schema_privilege(v_owner,'public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid=v_owner::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'Notification configuration owner authority changed' USING ERRCODE='55000'; END IF;
  SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'metadata',
    pg_catalog.jsonb_build_object('oid', p.oid, 'owner', p.proowner, 'language', p.prolang,
      'security', p.prosecdef, 'volatility', p.provolatile, 'parallel', p.proparallel,
      'config', p.proconfig, 'acl', p.proacl, 'returns', p.prorettype,
      'retset', p.proretset, 'kind', p.prokind, 'strict', p.proisstrict,
      'leakproof', p.proleakproof, 'cost', p.procost, 'rows', p.prorows,
      'support', p.prosupport::oid, 'arguments', pg_catalog.pg_get_function_arguments(p.oid)))) INTO v_baseline
  FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname IN ('set_super_admin_service_active','replace_super_admin_document_print_rate','replace_super_admin_book_binding_rate','replace_super_admin_photo_print_rate','set_super_admin_finishing_active','replace_super_admin_finishing_rate','update_super_admin_tarpaulin_settings','set_super_admin_tarpaulin_size_active','set_super_admin_tarpaulin_material_active','set_super_admin_tarpaulin_default_material','replace_super_admin_tarpaulin_rate','set_super_admin_tarpaulin_addon_active','replace_super_admin_tarpaulin_addon_rate','set_super_admin_photo_etc','replace_super_admin_global_etc_baseline','create_super_admin_tarpaulin_size')
    AND pg_catalog.pg_get_userbyid(p.proowner)=v_owner;
  IF jsonb_array_length(v_baseline) IS DISTINCT FROM 16 THEN
    RAISE EXCEPTION 'Notification configuration function identity/owner changed' USING ERRCODE='55000'; END IF;
  PERFORM pg_catalog.set_config('swiftpress.notification_configuration_metadata',v_baseline::text,true);
END;
$notification_preflight$;

GRANT swiftpress_super_admin_configuration_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
SET LOCAL ROLE swiftpress_super_admin_configuration_owner;
CREATE FUNCTION public.swiftpress_notification_configuration_snapshot(p_area text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
SELECT coalesce(jsonb_object_agg(key,value),'{}'::jsonb) FROM (
SELECT t.code||'.is_active' AS key,jsonb_build_object('value',to_jsonb(t.is_active),'label',t.display_name||' / is active','unit',NULL,'service',t.code) AS value FROM public.services t  WHERE p_area='service_availability' AND true
UNION ALL
SELECT t.service_code||':'||coalesce(t.paper_size::text,'all')||':'||c.tier_code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',s.display_name||' / '||coalesce(t.paper_size::text,'all sizes')||' / '||c.tier_code||' / amount','unit','PHP','service',t.service_code) AS value FROM public.document_print_rates t JOIN public.coverage_tiers c ON c.id=t.coverage_tier_id JOIN public.services s ON s.code=t.service_code WHERE p_area='document_pricing' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.base_page_limit' AS key,jsonb_build_object('value',to_jsonb(t.base_page_limit),'label','Book Binding / '||t.paper_size||' / base page limit','unit','pages','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.base_amount' AS key,jsonb_build_object('value',to_jsonb(t.base_amount),'label','Book Binding / '||t.paper_size||' / base amount','unit','PHP','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.additional_block_pages' AS key,jsonb_build_object('value',to_jsonb(t.additional_block_pages),'label','Book Binding / '||t.paper_size||' / additional block pages','unit','pages','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.additional_block_amount' AS key,jsonb_build_object('value',to_jsonb(t.additional_block_amount),'label','Book Binding / '||t.paper_size||' / additional block amount','unit','PHP','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.partial_block_policy' AS key,jsonb_build_object('value',to_jsonb(t.partial_block_policy),'label','Book Binding / '||t.paper_size||' / partial block policy','unit',NULL,'service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.title_line_threshold' AS key,jsonb_build_object('value',to_jsonb(t.title_line_threshold),'label','Book Binding / '||t.paper_size||' / title line threshold','unit','lines','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.name_count_threshold' AS key,jsonb_build_object('value',to_jsonb(t.name_count_threshold),'label','Book Binding / '||t.paper_size||' / name count threshold','unit','names','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT t.paper_size::text||'.cover_surcharge_amount' AS key,jsonb_build_object('value',to_jsonb(t.cover_surcharge_amount),'label','Book Binding / '||t.paper_size||' / cover surcharge amount','unit','PHP','service','book_binding') AS value FROM public.book_binding_rates t  WHERE p_area='book_binding' AND t.is_active
UNION ALL
SELECT o.code||':'||coalesce(t.material::text,'package')||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',o.display_name||' / '||coalesce(t.material::text,'package')||' / amount','unit','PHP','service','photo_print') AS value FROM public.photo_print_rates t JOIN public.photo_print_options o ON o.id=t.photo_option_id WHERE p_area='photo_pricing' AND t.is_active
UNION ALL
SELECT t.code||'.is_active' AS key,jsonb_build_object('value',to_jsonb(t.is_active),'label',t.display_name||' / is active','unit',NULL,'service',NULL) AS value FROM public.finishing_options t  WHERE p_area='finishing_availability' AND true
UNION ALL
SELECT t.finishing_code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',o.display_name||' / amount','unit','PHP','service',NULL) AS value FROM public.finishing_rates t JOIN public.finishing_options o ON o.code=t.finishing_code WHERE p_area='finishing_rates' AND t.is_active
UNION ALL
SELECT t.id::text||'.minimum_short_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.minimum_short_side_ft),'label','Tarpaulin settings'||' / minimum short side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.minimum_long_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.minimum_long_side_ft),'label','Tarpaulin settings'||' / minimum long side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.maximum_short_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.maximum_short_side_ft),'label','Tarpaulin settings'||' / maximum short side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.maximum_long_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.maximum_long_side_ft),'label','Tarpaulin settings'||' / maximum long side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.minimum_billable_area_sq_ft' AS key,jsonb_build_object('value',to_jsonb(t.minimum_billable_area_sq_ft),'label','Tarpaulin settings'||' / minimum billable area sq ft','unit','sq ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.dimension_increment_ft' AS key,jsonb_build_object('value',to_jsonb(t.dimension_increment_ft),'label','Tarpaulin settings'||' / dimension increment ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.maximum_quantity' AS key,jsonb_build_object('value',to_jsonb(t.maximum_quantity),'label','Tarpaulin settings'||' / maximum quantity','unit','pieces','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.id::text||'.recommended_resolution_dpi' AS key,jsonb_build_object('value',to_jsonb(t.recommended_resolution_dpi),'label','Tarpaulin settings'||' / recommended resolution dpi','unit','dpi','service','tarpaulin_printing') AS value FROM public.tarpaulin_settings t  WHERE p_area='tarpaulin_settings' AND true
UNION ALL
SELECT t.code||'.short_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.short_side_ft),'label',t.display_label||' / short side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_sizes t  WHERE p_area='tarpaulin_sizes' AND true
UNION ALL
SELECT t.code||'.long_side_ft' AS key,jsonb_build_object('value',to_jsonb(t.long_side_ft),'label',t.display_label||' / long side ft','unit','ft','service','tarpaulin_printing') AS value FROM public.tarpaulin_sizes t  WHERE p_area='tarpaulin_sizes' AND true
UNION ALL
SELECT t.code||'.is_active' AS key,jsonb_build_object('value',to_jsonb(t.is_active),'label',t.display_label||' / is active','unit',NULL,'service','tarpaulin_printing') AS value FROM public.tarpaulin_sizes t  WHERE p_area='tarpaulin_sizes' AND true
UNION ALL
SELECT t.code||'.is_active' AS key,jsonb_build_object('value',to_jsonb(t.is_active),'label',t.display_name||' / is active','unit',NULL,'service','tarpaulin_printing') AS value FROM public.tarpaulin_materials t  WHERE p_area='tarpaulin_materials' AND true
UNION ALL
SELECT t.code||'.is_default' AS key,jsonb_build_object('value',to_jsonb(t.is_default),'label',t.display_name||' / is default','unit',NULL,'service','tarpaulin_printing') AS value FROM public.tarpaulin_materials t  WHERE p_area='tarpaulin_materials' AND true
UNION ALL
SELECT s.code||':'||m.code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',s.display_label||' / '||m.display_name||' / amount','unit','PHP','service','tarpaulin_printing') AS value FROM public.tarpaulin_rates t JOIN public.tarpaulin_sizes s ON s.id=t.tarpaulin_size_id JOIN public.tarpaulin_materials m ON m.id=t.tarpaulin_material_id WHERE p_area='tarpaulin_sizes' AND t.is_active
UNION ALL
SELECT s.code||':'||m.code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',s.display_label||' / '||m.display_name||' / amount','unit','PHP','service','tarpaulin_printing') AS value FROM public.tarpaulin_rates t JOIN public.tarpaulin_sizes s ON s.id=t.tarpaulin_size_id JOIN public.tarpaulin_materials m ON m.id=t.tarpaulin_material_id WHERE p_area='tarpaulin_materials' AND t.is_active
UNION ALL
SELECT s.code||':'||m.code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',s.display_label||' / '||m.display_name||' / amount','unit','PHP','service','tarpaulin_printing') AS value FROM public.tarpaulin_rates t JOIN public.tarpaulin_sizes s ON s.id=t.tarpaulin_size_id JOIN public.tarpaulin_materials m ON m.id=t.tarpaulin_material_id WHERE p_area='tarpaulin_rates' AND t.is_active
UNION ALL
SELECT t.code||'.is_active' AS key,jsonb_build_object('value',to_jsonb(t.is_active),'label',t.display_name||' / is active','unit',NULL,'service','tarpaulin_printing') AS value FROM public.tarpaulin_addon_options t  WHERE p_area='tarpaulin_addon_availability' AND true
UNION ALL
SELECT t.addon_code||'.amount' AS key,jsonb_build_object('value',to_jsonb(t.amount),'label',o.display_name||' / amount','unit','PHP','service','tarpaulin_printing') AS value FROM public.tarpaulin_addon_rates t JOIN public.tarpaulin_addon_options o ON o.code=t.addon_code WHERE p_area='tarpaulin_addon_rates' AND t.is_active
UNION ALL
SELECT t.addon_code||'.minimum_extra_seconds' AS key,jsonb_build_object('value',to_jsonb(t.minimum_extra_seconds),'label',o.display_name||' / minimum extra seconds','unit','seconds','service','tarpaulin_printing') AS value FROM public.tarpaulin_addon_rates t JOIN public.tarpaulin_addon_options o ON o.code=t.addon_code WHERE p_area='tarpaulin_addon_rates' AND t.is_active
UNION ALL
SELECT t.addon_code||'.maximum_extra_seconds' AS key,jsonb_build_object('value',to_jsonb(t.maximum_extra_seconds),'label',o.display_name||' / maximum extra seconds','unit','seconds','service','tarpaulin_printing') AS value FROM public.tarpaulin_addon_rates t JOIN public.tarpaulin_addon_options o ON o.code=t.addon_code WHERE p_area='tarpaulin_addon_rates' AND t.is_active
UNION ALL
SELECT t.baseline_code||'.minimum_duration_seconds' AS key,jsonb_build_object('value',to_jsonb(t.minimum_duration_seconds),'label',initcap(replace(t.baseline_code,'_',' '))||' / minimum duration seconds','unit','seconds','service',t.service_code) AS value FROM public.etc_baselines t  WHERE p_area='global_etc' AND t.branch_id IS NULL AND t.is_active
UNION ALL
SELECT t.baseline_code||'.maximum_duration_seconds' AS key,jsonb_build_object('value',to_jsonb(t.maximum_duration_seconds),'label',initcap(replace(t.baseline_code,'_',' '))||' / maximum duration seconds','unit','seconds','service',t.service_code) AS value FROM public.etc_baselines t  WHERE p_area='global_etc' AND t.branch_id IS NULL AND t.is_active
UNION ALL
SELECT t.code||'.per_piece_seconds' AS key,jsonb_build_object('value',t.configuration->'per_piece_seconds','label',t.display_name||' / per piece seconds','unit','seconds','service','photo_print') AS value FROM public.photo_print_options t WHERE p_area='photo_etc' AND t.is_active AND t.is_orderable AND t.configuration ? 'per_piece_seconds'
UNION ALL
SELECT t.code||'.per_set_seconds' AS key,jsonb_build_object('value',t.configuration->'per_set_seconds','label',t.display_name||' / per set seconds','unit','seconds','service','photo_print') AS value FROM public.photo_print_options t WHERE p_area='photo_etc' AND t.is_active AND t.is_orderable AND t.configuration ? 'per_set_seconds'
UNION ALL
SELECT t.code||'.preparation_seconds' AS key,jsonb_build_object('value',t.configuration->'preparation_seconds','label',t.display_name||' / preparation seconds','unit','seconds','service','photo_print') AS value FROM public.photo_print_options t WHERE p_area='photo_etc' AND t.is_active AND t.is_orderable AND t.configuration ? 'preparation_seconds'
) operational_values;
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_notification_configuration_snapshot(text) FROM PUBLIC,anon,authenticated,service_role;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_service_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('service_availability');
  IF p_code IS NULL OR p_code NOT IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid service activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.services WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Service missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Service changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.services SET is_active=p_target WHERE code=p_code; END IF;
  PERFORM public.swiftpress_notify_configuration_changes('service_availability',v_notification_before,public.swiftpress_notification_configuration_snapshot('service_availability'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_document_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_tier text;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('document_pricing');
  IF p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid rate' USING ERRCODE='22023'; END IF;
  SELECT service_code,paper_size,coverage_tier_id INTO v_row FROM public.document_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  SELECT tier_code INTO v_tier FROM public.coverage_tiers WHERE id=v_row.coverage_tier_id;
  IF v_tier IN ('bw_blank','bw_logo','colored_blank') THEN RAISE EXCEPTION 'Fixed document rate cannot be replaced' USING ERRCODE='55000'; END IF;
  UPDATE public.document_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) VALUES(v_row.service_code,v_row.paper_size,v_row.coverage_tier_id,p_amount,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('document_pricing',v_notification_before,public.swiftpress_notification_configuration_snapshot('document_pricing'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_book_binding_rate(p_id uuid,p_base_page_limit integer,p_base_amount numeric,p_additional_block_pages integer,p_additional_block_amount numeric,p_policy public.book_binding_block_policy,p_title_line_threshold smallint,p_name_count_threshold smallint,p_cover_surcharge_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('book_binding');
  IF p_id IS NULL OR p_base_page_limit IS NULL OR p_base_amount IS NULL OR p_additional_block_pages IS NULL OR p_additional_block_amount IS NULL OR p_policy IS NULL OR p_title_line_threshold IS NULL OR p_name_count_threshold IS NULL OR p_cover_surcharge_amount IS NULL OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Book Binding rule' USING ERRCODE='22023'; END IF;
  SELECT paper_size INTO v_row FROM public.book_binding_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Book Binding rule changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.book_binding_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.book_binding_rates(paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional) VALUES(v_row.paper_size,p_base_page_limit,p_base_amount,p_additional_block_pages,p_additional_block_amount,p_policy,p_title_line_threshold,p_name_count_threshold,p_cover_surcharge_amount,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('book_binding',v_notification_before,public.swiftpress_notification_configuration_snapshot('book_binding'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_photo_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('photo_pricing');
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Photo rate' USING ERRCODE='22023'; END IF;
  SELECT photo_option_id,material INTO v_row FROM public.photo_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Photo rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.photo_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.photo_print_rates(photo_option_id,material,amount,is_active,is_provisional) VALUES(v_row.photo_option_id,v_row.material,p_amount,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('photo_pricing',v_notification_before,public.swiftpress_notification_configuration_snapshot('photo_pricing'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_finishing_active(p_code text, p_expected boolean, p_target boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_notification_before jsonb; v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('finishing_availability');
  IF p_code IS NULL OR p_code NOT IN ('staple','folder','lamination','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid finishing activation' USING ERRCODE='22023'; END IF;
  IF p_code='folder' AND p_target THEN RAISE EXCEPTION 'Historical generic Folder cannot be activated for new selections' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.finishing_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing option missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Finishing option changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.finishing_rates WHERE finishing_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active finishing rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.finishing_options SET is_active=p_target WHERE code=p_code; END IF;
  PERFORM public.swiftpress_notify_configuration_changes('finishing_availability',v_notification_before,public.swiftpress_notification_configuration_snapshot('finishing_availability'));
END;$function$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_finishing_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('finishing_rates');
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid finishing rate' USING ERRCODE='22023'; END IF;
  SELECT finishing_code INTO v_row FROM public.finishing_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.finishing_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES(v_row.finishing_code,p_amount,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('finishing_rates',v_notification_before,public.swiftpress_notification_configuration_snapshot('finishing_rates'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.update_super_admin_tarpaulin_settings(p_min_short numeric,p_min_long numeric,p_max_short numeric,p_max_long numeric,p_min_area numeric,p_increment numeric,p_max_quantity integer,p_dpi integer,p_expected_updated_at timestamptz) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_updated_at timestamptz;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_settings');
  IF p_min_short IS NULL OR p_min_long IS NULL OR p_max_short IS NULL OR p_max_long IS NULL OR p_min_area IS NULL OR p_increment IS NULL OR p_max_quantity IS NULL OR p_dpi IS NULL OR p_expected_updated_at IS NULL OR p_min_short<=0 OR p_min_long<p_min_short OR p_max_short<p_min_short OR p_max_long<p_min_long OR p_max_short>p_max_long OR p_min_area<=0 OR p_increment<=0 OR p_max_quantity<=0 OR p_dpi<=0 THEN RAISE EXCEPTION 'Invalid Tarpaulin settings' USING ERRCODE='22023'; END IF;
  SELECT updated_at INTO v_updated_at FROM public.tarpaulin_settings WHERE id=1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin settings missing' USING ERRCODE='55000'; END IF;
  IF v_updated_at IS DISTINCT FROM p_expected_updated_at THEN RAISE EXCEPTION 'Tarpaulin settings changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF EXISTS(SELECT 1 FROM public.tarpaulin_sizes s WHERE s.is_active AND (s.short_side_ft<p_min_short OR s.short_side_ft>p_max_short OR s.long_side_ft<p_min_long OR s.long_side_ft>p_max_long OR pg_catalog.mod(s.short_side_ft-p_min_short,p_increment)<>0 OR pg_catalog.mod(s.long_side_ft-p_min_long,p_increment)<>0)) THEN RAISE EXCEPTION 'Active Tarpaulin size conflicts with proposed settings' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_settings SET minimum_short_side_ft=p_min_short,minimum_long_side_ft=p_min_long,maximum_short_side_ft=p_max_short,maximum_long_side_ft=p_max_long,minimum_billable_area_sq_ft=p_min_area,dimension_increment_ft=p_increment,maximum_quantity=p_max_quantity,recommended_resolution_dpi=p_dpi WHERE id=1;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_settings',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_settings'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.create_super_admin_tarpaulin_size(p_code text, p_short numeric, p_long numeric, p_label text, p_sort integer, p_provisional boolean, p_rates jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_notification_before jsonb; v_settings record;v_id uuid;v_entry jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_sizes');
  IF p_code IS NULL OR p_code !~ '^[a-z0-9_]+$' OR length(p_code)>60 OR p_label IS NULL OR length(pg_catalog.btrim(p_label)) NOT BETWEEN 1 AND 120 OR p_sort IS NULL OR p_sort<0 OR p_sort>32767 OR p_provisional IS NULL OR p_short IS NULL OR p_long IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin size' USING ERRCODE='22023'; END IF;
  SELECT minimum_short_side_ft,minimum_long_side_ft,maximum_short_side_ft,maximum_long_side_ft,dimension_increment_ft INTO v_settings FROM public.tarpaulin_settings WHERE id=1;
  IF p_short<v_settings.minimum_short_side_ft OR p_short>v_settings.maximum_short_side_ft OR p_long<v_settings.minimum_long_side_ft OR p_long>v_settings.maximum_long_side_ft OR p_short>p_long OR pg_catalog.mod(p_short-v_settings.minimum_short_side_ft,v_settings.dimension_increment_ft)<>0 OR pg_catalog.mod(p_long-v_settings.minimum_long_side_ft,v_settings.dimension_increment_ft)<>0 THEN RAISE EXCEPTION 'Tarpaulin size outside current settings' USING ERRCODE='22023'; END IF;
  PERFORM public.swiftpress_validate_tarpaulin_rate_matrix(p_rates,'material_id');
  INSERT INTO public.tarpaulin_sizes(code,short_side_ft,long_side_ft,display_label,sort_order,is_active,is_provisional) VALUES(p_code,p_short,p_long,pg_catalog.btrim(p_label),p_sort,true,p_provisional) RETURNING id INTO v_id;
  FOR v_entry IN SELECT value FROM pg_catalog.jsonb_array_elements(p_rates) LOOP
    INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(v_id,(v_entry->>'material_id')::uuid,(v_entry->>'amount')::numeric,true,(v_entry->>'is_provisional')::boolean,nullif(pg_catalog.btrim(v_entry->>'provisional_note'),''));
  END LOOP;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_sizes',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_sizes'));
  RETURN v_id;
END;$function$
;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_size_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_entry jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_sizes');
  IF p_id IS NULL OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid size activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_row FROM public.tarpaulin_sizes WHERE id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Size missing' USING ERRCODE='22023'; END IF;
  IF v_row.is_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Size changed; refresh and retry' USING ERRCODE='PT409'; END IF;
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
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_sizes',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_sizes'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_material_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_rule record;v_entry jsonb;v_inventory_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_materials');
  IF p_id IS NULL OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid material activation' USING ERRCODE='22023'; END IF;
  SELECT inventory_item_id,is_default,is_active INTO v_row FROM public.tarpaulin_materials WHERE id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Material missing' USING ERRCODE='22023'; END IF;
  IF v_row.is_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Material changed; refresh and retry' USING ERRCODE='PT409'; END IF;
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
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_materials',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_materials'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_default_material(p_expected uuid,p_target uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_current uuid;v_target_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_materials');
  IF p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Material identifiers required' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_current FROM public.tarpaulin_materials WHERE is_active AND is_default FOR UPDATE;
  IF NOT FOUND OR v_current IS DISTINCT FROM p_expected OR (SELECT count(*) FROM public.tarpaulin_materials WHERE is_active AND is_default)<>1 THEN RAISE EXCEPTION 'Default material changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  SELECT is_active INTO v_target_active FROM public.tarpaulin_materials WHERE id=p_target FOR UPDATE;
  IF NOT FOUND OR NOT v_target_active THEN RAISE EXCEPTION 'Target material must be active' USING ERRCODE='22023'; END IF;
  IF v_current=p_target THEN RETURN; END IF;
  UPDATE public.tarpaulin_materials SET is_default=false WHERE id=v_current;
  UPDATE public.tarpaulin_materials SET is_default=true WHERE id=p_target;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_materials',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_materials'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_tarpaulin_rate(p_id uuid,p_amount numeric,p_provisional boolean,p_note text) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_rates');
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_provisional IS NULL OR length(coalesce(p_note,''))>500 THEN RAISE EXCEPTION 'Invalid Tarpaulin rate' USING ERRCODE='22023'; END IF;
  SELECT tarpaulin_size_id,tarpaulin_material_id INTO v_row FROM public.tarpaulin_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.tarpaulin_sizes WHERE id=v_row.tarpaulin_size_id AND is_active) OR NOT EXISTS(SELECT 1 FROM public.tarpaulin_materials WHERE id=v_row.tarpaulin_material_id AND is_active) THEN RAISE EXCEPTION 'Tarpaulin selector inactive' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(v_row.tarpaulin_size_id,v_row.tarpaulin_material_id,p_amount,true,p_provisional,nullif(pg_catalog.btrim(p_note),'')) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_rates',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_rates'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_addon_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_addon_availability');
  IF p_code IS NULL OR p_code NOT IN ('four_corner_eyelets','perimeter_eyelets','hemming_all_sides','layout_design') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on activation' USING ERRCODE='22023'; END IF;
  IF p_code='four_corner_eyelets' AND NOT p_target THEN RAISE EXCEPTION 'Included add-on cannot be deactivated' USING ERRCODE='55000'; END IF;
  SELECT is_active INTO v_active FROM public.tarpaulin_addon_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Tarpaulin add-on changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.tarpaulin_addon_rates WHERE addon_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active Tarpaulin add-on rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.tarpaulin_addon_options SET is_active=p_target WHERE code=p_code; END IF;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_addon_availability',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_addon_availability'));
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_tarpaulin_addon_rate(p_id uuid,p_amount numeric,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('tarpaulin_addon_rates');
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<0 OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on rate' USING ERRCODE='22023'; END IF;
  SELECT addon_code INTO v_row FROM public.tarpaulin_addon_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF v_row.addon_code='four_corner_eyelets' THEN RAISE EXCEPTION 'Included add-on rate is fixed' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_addon_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_addon_rates(addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional) VALUES(v_row.addon_code,p_amount,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('tarpaulin_addon_rates',v_notification_before,public.swiftpress_notification_configuration_snapshot('tarpaulin_addon_rates'));
  RETURN v_id;
END;$f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.set_super_admin_photo_etc(p_id uuid,p_print_seconds integer,p_preparation_seconds integer,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; o record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('photo_etc');
 SELECT category,configuration INTO o FROM public.photo_print_options WHERE id=p_id AND is_orderable AND is_active FOR UPDATE;
 IF NOT FOUND OR o.configuration IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Photo ETC changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 IF p_print_seconds IS NULL OR p_print_seconds<=0 OR
 (o.category='package' AND (p_preparation_seconds IS NULL OR p_preparation_seconds<=0)) OR
 (o.category='loose_print' AND p_preparation_seconds IS NOT NULL) THEN RAISE EXCEPTION 'Invalid Photo ETC' USING ERRCODE='22023'; END IF;
 UPDATE public.photo_print_options SET configuration=configuration||CASE WHEN o.category='package' THEN jsonb_build_object('per_set_seconds',p_print_seconds,'preparation_seconds',p_preparation_seconds) ELSE jsonb_build_object('per_piece_seconds',p_print_seconds) END WHERE id=p_id;
  PERFORM public.swiftpress_notify_configuration_changes('photo_etc',v_notification_before,public.swiftpress_notification_configuration_snapshot('photo_etc'));
END $f$;

-- Canonical post-190000 definition with transactional notification additions only.
CREATE OR REPLACE FUNCTION public.replace_super_admin_global_etc_baseline(p_id uuid,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  v_notification_before:=public.swiftpress_notification_configuration_snapshot('global_etc');
  IF p_id IS NULL OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid global ETC baseline' USING ERRCODE='22023'; END IF;
  SELECT baseline_code,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis INTO v_row FROM public.etc_baselines WHERE id=p_id AND branch_id IS NULL AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Global ETC baseline changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.etc_baselines SET is_active=false WHERE id=p_id;
  INSERT INTO public.etc_baselines(baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) VALUES(v_row.baseline_code,NULL,v_row.baseline_type,v_row.service_code,v_row.finishing_code,v_row.queue_lane,v_row.calculation_mode,v_row.calculation_basis,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  PERFORM public.swiftpress_notify_configuration_changes('global_etc',v_notification_before,public.swiftpress_notification_configuration_snapshot('global_etc'));
  RETURN v_id;
END;$f$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres GRANTED BY postgres;

-- CREATE OR REPLACE must retain signatures, owners, SECURITY DEFINER, search_path and ACLs.
DO $notification_postflight$
DECLARE v_target jsonb; v_metadata jsonb; v_owner text := 'swiftpress_super_admin_configuration_owner';
BEGIN
  FOR v_target IN SELECT value FROM pg_catalog.jsonb_array_elements(
    pg_catalog.current_setting('swiftpress.notification_configuration_metadata')::jsonb
  ) LOOP
    SELECT pg_catalog.jsonb_build_object('oid', p.oid, 'owner', p.proowner, 'language', p.prolang,
      'security', p.prosecdef, 'volatility', p.provolatile, 'parallel', p.proparallel,
      'config', p.proconfig, 'acl', p.proacl, 'returns', p.prorettype,
      'retset', p.proretset, 'kind', p.prokind, 'strict', p.proisstrict,
      'leakproof', p.proleakproof, 'cost', p.procost, 'rows', p.prorows,
      'support', p.prosupport::oid, 'arguments', pg_catalog.pg_get_function_arguments(p.oid)) INTO v_metadata
      FROM pg_catalog.pg_proc p WHERE p.oid=pg_catalog.to_regprocedure(v_target->>'signature');
    IF v_metadata IS DISTINCT FROM v_target->'metadata' THEN
      RAISE EXCEPTION 'Notification configuration metadata drift: %',v_target->>'signature' USING ERRCODE='55000'; END IF;
  END LOOP;
  IF pg_catalog.has_schema_privilege(v_owner,'public','CREATE') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid=v_owner::regrole
      AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)
  ) THEN RAISE EXCEPTION 'Notification temporary configuration authority remains' USING ERRCODE='55000'; END IF;
END;
$notification_postflight$;
COMMIT;
