BEGIN;

UPDATE public.coverage_tiers
SET minimum_coverage_pct = 40.98,
    maximum_coverage_pct = 100.00
WHERE service_code = 'colored_print'
  AND is_active
  AND tier_code = 'colored_whole';

UPDATE public.coverage_tiers
SET minimum_coverage_pct = 26.74,
    maximum_coverage_pct = 40.97
WHERE service_code = 'colored_print'
  AND is_active
  AND tier_code = 'colored_medium';

UPDATE public.coverage_tiers
SET minimum_coverage_pct = 17.30,
    maximum_coverage_pct = 26.73
WHERE service_code = 'colored_print'
  AND is_active
  AND tier_code = 'colored_quarter';

UPDATE public.coverage_tiers
SET minimum_coverage_pct = 0.01,
    maximum_coverage_pct = 17.29
WHERE service_code = 'colored_print'
  AND is_active
  AND tier_code = 'colored_minimum';

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_colored_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_submission public.order_submissions%ROWTYPE; v_page record; v_rate record; v_base_tier text; v_visual_tier text; v_tier_label text; v_file_count integer; v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer; v_page_total numeric(12,2); v_finishing_total numeric(12,2); v_files jsonb; v_pages jsonb; v_finishing jsonb; v_provisional boolean:=false; v_stock_name text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored costing requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.quantity<=0 OR (v_submission.colored_paper_stock IS NULL AND v_submission.paper_size NOT IN('short','a4','long')) OR (v_submission.colored_paper_stock IS NOT NULL AND v_submission.paper_size NOT IN('a4','a5')) THEN RAISE EXCEPTION 'SwiftPress Colored submission stock and size are not eligible for costing' USING ERRCODE='P0002'; END IF;
  v_stock_name:=CASE v_submission.colored_paper_stock WHEN 'c2s_glossy_120' THEN 'C2S Glossy — 120 gsm' WHEN 'c2s_glossy_150' THEN 'C2S Glossy — 150 gsm' WHEN 'c2s_matte_150' THEN 'C2S Matte — 150 gsm' ELSE 'Standard Bond' END;
  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages,counts.monochrome_pages,counts.actual_color_pages INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;
  IF v_source IS NULL OR v_printable IS NULL OR v_printable=0 THEN RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete or has no printable content' USING ERRCODE='55000'; END IF;
  SELECT pg_catalog.count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'sha256_hex',f.sha256_hex,'canonical_sha256_hex',f.canonical_sha256_hex,'page_count',f.page_count,'analysis_id',a.id,'analysis_engine_version',a.engine_version,'analysis_completed_at',a.completed_at) ORDER BY f.file_sequence) INTO v_file_count,v_files FROM public.order_files AS f JOIN public.file_analyses AS a ON a.file_id=f.id AND a.service_code='colored_print' AND a.status='completed' AND a.total_pages=f.page_count WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL AND f.validation_status='valid' AND f.canonical_sha256_hex IS NOT NULL;
  IF v_file_count=0 OR v_file_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL) THEN RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete' USING ERRCODE='55000'; END IF;
  IF EXISTS(SELECT 1 FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND (p.analysis_payload->>'algorithm_version' IS DISTINCT FROM 'colored-printable-color-v3' OR p.analysis_payload->>'page_classification' IS NULL OR p.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR') OR p.colored_coverage_pct IS NULL OR p.colored_coverage_pct NOT BETWEEN 0 AND 100 OR p.colored_pricing_coverage_pct IS NULL OR p.colored_pricing_coverage_pct NOT BETWEEN 0 AND 100 OR pg_catalog.jsonb_typeof(p.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR CASE WHEN pg_catalog.jsonb_typeof(p.analysis_payload->'colored_pricing_coverage_pct') IS DISTINCT FROM 'number' THEN true ELSE (p.analysis_payload->>'colored_pricing_coverage_pct')::numeric IS DISTINCT FROM p.colored_pricing_coverage_pct END OR p.analysis_payload->>'color_detection_state' IS NULL OR p.analysis_payload->>'color_detection_state' NOT IN('NOT_DETECTED','DETECTED','UNCERTAIN') OR (p.analysis_payload->>'page_classification'='BLANK' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'true' OR p.colored_pricing_coverage_pct<>0)) OR (p.analysis_payload->>'page_classification'='MONOCHROME' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR p.analysis_payload->>'color_detection_state' IS DISTINCT FROM 'NOT_DETECTED' OR p.colored_pricing_coverage_pct<>0)) OR (p.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (p.analysis_payload->>'is_blank' IS DISTINCT FROM 'false' OR p.analysis_payload->>'color_detection_state' IS NULL OR p.analysis_payload->>'color_detection_state'='NOT_DETECTED' OR p.analysis_payload->>'visual_surcharge_tier' IS NOT NULL OR p.analysis_payload->>'logo_state' IS DISTINCT FROM 'NOT_DETECTED' OR p.analysis_payload->>'visual_only' IS DISTINCT FROM 'false')))) THEN RAISE EXCEPTION 'SwiftPress Colored analysis evidence is stale or inconsistent' USING ERRCODE='55000'; END IF;
  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  FOR v_page IN SELECT p.*,f.original_file_name,f.file_sequence FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id AND a.service_code='colored_print' JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id ORDER BY f.file_sequence,p.page_number LOOP
    IF v_page.analysis_payload->>'page_classification'='BLANK' THEN v_base_tier:='colored_blank'; v_tier_label:='Blank';
    ELSIF v_page.analysis_payload->>'page_classification'='MONOCHROME' THEN
      v_base_tier:=CASE WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=25 THEN 'bw_minimum' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=50 THEN 'bw_quarter' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=75 THEN 'bw_half' ELSE 'bw_whole' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable' USING ERRCODE='55000'; END IF;
      IF v_page.analysis_payload->>'visual_only'<>'true' THEN INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - Monochrome — B&W Pricing',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification','MONOCHROME','pricing_family','bw','bw_tier_code',v_base_tier)); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      IF v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN v_visual_tier:=CASE WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric>=50 THEN 'bw_visual_high' ELSE 'bw_visual_low' END; SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_visual_tier AND r.is_active AND t.is_active; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable' USING ERRCODE='55000'; END IF; INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W visual surcharge',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','visual_content','classification','MONOCHROME','bw_tier_code',v_visual_tier)); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      IF v_page.analysis_payload->>'logo_state'='DETECTED' THEN SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code='bw_logo' AND r.is_active AND t.is_active; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable' USING ERRCODE='55000'; END IF; INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W logo',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','logo','classification','MONOCHROME')); v_provisional:=v_provisional OR v_rate.is_provisional; END IF;
      CONTINUE;
    ELSE
      v_base_tier:=CASE WHEN v_page.colored_pricing_coverage_pct<=17.29 THEN 'colored_minimum' WHEN v_page.colored_pricing_coverage_pct<=26.73 THEN 'colored_quarter' WHEN v_page.colored_pricing_coverage_pct<=40.97 THEN 'colored_medium' ELSE 'colored_whole' END;
      v_tier_label:=CASE v_base_tier WHEN 'colored_minimum' THEN 'Minimum Color' WHEN 'colored_quarter' THEN 'Quarter Color' WHEN 'colored_medium' THEN 'Medium Color' ELSE 'Whole Color' END;
    END IF;
    SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='colored_print' AND r.paper_size=v_submission.paper_size AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
    IF NOT FOUND OR (v_base_tier='colored_blank' AND v_rate.amount<>0) THEN RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable' USING ERRCODE='55000'; END IF;
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,v_tier_label),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification',v_page.analysis_payload->>'page_classification','pricing_family',CASE WHEN v_base_tier='colored_blank' THEN 'blank' ELSE 'colored' END,'colored_tier_code',v_base_tier,'colored_pricing_coverage_pct',v_page.colored_pricing_coverage_pct,'bw_surcharges_applied',false,'production_skipped',v_base_tier='colored_blank')); v_provisional:=v_provisional OR v_rate.is_provisional;
  END LOOP;
  FOR v_rate IN SELECT item.*,r.id AS rate_id,r.amount,r.is_provisional FROM public.submission_finishing_items AS item JOIN public.finishing_rates AS r ON r.finishing_code=item.finishing_code AND r.is_active WHERE item.submission_id=p_submission_id ORDER BY item.id LOOP INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,finishing_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,v_rate.finishing_code::public.cost_item_type,'colored_print',v_rate.rate_id,CASE v_rate.finishing_code WHEN 'staple' THEN 'Staple' WHEN 'folder' THEN 'Folder' ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number) END,v_rate.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number)); v_provisional:=v_provisional OR v_rate.is_provisional; END LOOP;
  SELECT COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type='document_page'),0),COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type IN('staple','folder','lamination')),0) INTO v_page_total,v_finishing_total FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,'page_number',p.page_number,'tier_code',p.tier_code_snapshot,'tier_name',p.tier_name_snapshot,'black_coverage_pct',p.black_coverage_pct,'colored_coverage_pct',p.colored_coverage_pct,'colored_pricing_coverage_pct',p.colored_pricing_coverage_pct,'analysis_payload',p.analysis_payload) ORDER BY f.file_sequence,p.page_number) INTO v_pages FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id),'[]'::jsonb) INTO v_finishing FROM public.submission_finishing_items AS item WHERE item.submission_id=p_submission_id;
  UPDATE public.order_submissions SET total_pages=v_source,subtotal_amount=v_page_total,finishing_amount=v_finishing_total,addon_amount=0,total_amount=v_page_total+v_finishing_total,uses_provisional_configuration=v_provisional,calculation_snapshot=pg_catalog.jsonb_build_object('version',3,'calculated_at',pg_catalog.clock_timestamp(),'service_code','colored_print','algorithm_version','colored-printable-color-v3','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,'paper_stock',v_submission.colored_paper_stock,'paper_stock_display_name',v_stock_name,'copies',v_submission.quantity,'source_pages_per_copy',v_source,'printable_pages_per_copy',v_printable,'blank_pages_skipped_per_copy',v_blank,'monochrome_pages_per_copy',v_mono,'actual_color_pages_per_copy',v_color,'files',v_files,'page_analyses',v_pages,'finishing_items',v_finishing,'subtotal_amount',v_page_total,'finishing_amount',v_finishing_total,'total_amount',v_page_total+v_finishing_total) WHERE id=p_submission_id;
  RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
END;$function$;

RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
