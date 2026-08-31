BEGIN;

-- Registered-Customer Colored Print vertical. Customer price tiers use overall
-- printable occupancy. colored_coverage_pct is an aggregate physical color-load
-- signal for configurable inventory use; it is not printer-exact CMYK data.

INSERT INTO public.coverage_tiers(service_code,tier_code,display_name,trigger_type,minimum_coverage_pct,maximum_coverage_pct,sort_order,is_provisional)
VALUES
  ('colored_print','colored_blank','Blank','blank_content',NULL,NULL,5,false),
  ('colored_print','colored_minimum','Minimum Color','percentage_range',0.01,50.00,10,false),
  ('colored_print','colored_whole','Whole Color','percentage_range',50.01,100.00,20,false)
ON CONFLICT(service_code,tier_code) DO NOTHING;

INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_provisional)
SELECT 'colored_print',configured.paper_size,tier_record.id,configured.amount,false
FROM (VALUES
  ('short'::public.paper_size,'colored_blank',0.00::numeric),
  ('short'::public.paper_size,'colored_minimum',4.00::numeric),
  ('short'::public.paper_size,'colored_whole',15.00::numeric),
  ('a4'::public.paper_size,'colored_blank',0.00::numeric),
  ('a4'::public.paper_size,'colored_minimum',5.00::numeric),
  ('a4'::public.paper_size,'colored_whole',20.00::numeric),
  ('long'::public.paper_size,'colored_blank',0.00::numeric),
  ('long'::public.paper_size,'colored_minimum',5.00::numeric),
  ('long'::public.paper_size,'colored_whole',20.00::numeric)
) AS configured(paper_size,tier_code,amount)
JOIN public.coverage_tiers AS tier_record ON tier_record.service_code='colored_print' AND tier_record.tier_code=configured.tier_code
WHERE NOT EXISTS(SELECT 1 FROM public.document_print_rates AS existing_rate WHERE existing_rate.service_code='colored_print' AND existing_rate.paper_size=configured.paper_size AND existing_rate.coverage_tier_id=tier_record.id AND existing_rate.is_active);

INSERT INTO public.etc_baselines(baseline_code,baseline_type,service_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_provisional)
SELECT configured.code,configured.kind,'colored_print','standard','queue_based',configured.basis,configured.seconds,configured.seconds,false
FROM (VALUES
  ('colored_print_setup','service_setup'::public.etc_baseline_type,'per_order',60),
  ('colored_print_per_page','service_per_page'::public.etc_baseline_type,'per_page',6)
) AS configured(code,kind,basis,seconds)
WHERE NOT EXISTS(SELECT 1 FROM public.etc_baselines AS existing_baseline WHERE existing_baseline.baseline_code=configured.code AND existing_baseline.is_active);

INSERT INTO public.inventory_items(code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_provisional)
VALUES('colored_toner_yield','Colored Ink / Toner Yield','ink_toner','page_yield_unit',NULL,1,1,true)
ON CONFLICT(code) DO NOTHING;

INSERT INTO public.inventory_usage_rules(service_code,inventory_item_id,paper_size,finishing_code,consumption_basis,quantity_per_unit,formula_parameters,is_provisional)
SELECT 'colored_print',inventory_record.id,configured.paper_size,configured.finishing_code,configured.basis,1.0000,configured.parameters,configured.provisional
FROM (VALUES
  ('short_bond_paper','short'::public.paper_size,NULL::text,'per_printed_page'::public.inventory_consumption_basis,'{}'::jsonb,false),
  ('a4_bond_paper','a4'::public.paper_size,NULL::text,'per_printed_page'::public.inventory_consumption_basis,'{}'::jsonb,false),
  ('long_bond_paper','long'::public.paper_size,NULL::text,'per_printed_page'::public.inventory_consumption_basis,'{}'::jsonb,false),
  ('black_toner_yield',NULL::public.paper_size,NULL::text,'per_printed_page'::public.inventory_consumption_basis,'{"coverage_divisor_pct":5,"measurement":"black_coverage_pct","classification":"MONOCHROME"}'::jsonb,true),
  ('colored_toner_yield',NULL::public.paper_size,NULL::text,'per_printed_page'::public.inventory_consumption_basis,'{"coverage_divisor_pct":5,"measurement":"colored_coverage_pct","classification":"ACTUAL_COLOR","calibration":"provisional_aggregate"}'::jsonb,true),
  ('staple_piece',NULL::public.paper_size,'staple','per_copy'::public.inventory_consumption_basis,'{}'::jsonb,true),
  ('lamination_unit',NULL::public.paper_size,'lamination','per_selected_item'::public.inventory_consumption_basis,'{}'::jsonb,true)
) AS configured(item_code,paper_size,finishing_code,basis,parameters,provisional)
JOIN public.inventory_items AS inventory_record ON inventory_record.code=configured.item_code
ON CONFLICT DO NOTHING;

-- Service-specific RLS remains additive and uses the existing isolated owners.
CREATE POLICY order_submissions_colored_configuration_owner_select ON public.order_submissions FOR SELECT TO swiftpress_customer_configuration_owner
USING(public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL);
CREATE POLICY order_submissions_colored_configuration_owner_update ON public.order_submissions FOR UPDATE TO swiftpress_customer_configuration_owner
USING(public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL)
WITH CHECK(public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL);
CREATE POLICY order_files_colored_configuration_owner_select ON public.order_files FOR SELECT TO swiftpress_customer_configuration_owner
USING(storage_scope='registered' AND deleted_at IS NULL AND EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=order_files.submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.service_code='colored_print' AND public.current_user_role()='customer'));
GRANT SELECT(canonical_sha256_hex) ON public.order_files TO swiftpress_customer_configuration_owner;
CREATE POLICY submission_finishing_items_colored_configuration_owner_all ON public.submission_finishing_items FOR ALL TO swiftpress_customer_configuration_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=submission_finishing_items.submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.order_type='registered' AND submission_record.service_code='colored_print' AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL AND public.current_user_role()='customer'))
WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=submission_finishing_items.submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.order_type='registered' AND submission_record.service_code='colored_print' AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL AND public.current_user_role()='customer'));
CREATE POLICY order_submissions_colored_registered_owner_select ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING(service_code='colored_print' AND ((public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered') OR public.can_access_branch(branch_id) OR public.swiftpress_is_service_role_request()));
CREATE POLICY order_files_colored_registered_owner_select ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING(storage_scope='registered' AND EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=order_files.submission_id AND submission_record.service_code='colored_print' AND ((submission_record.customer_id=public.current_profile_id() AND public.current_user_role()='customer') OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())));
CREATE POLICY file_analyses_colored_registered_owner_select ON public.file_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(service_code='colored_print' AND EXISTS(SELECT 1 FROM public.order_files AS file_record JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id WHERE file_record.id=file_analyses.file_id AND ((submission_record.customer_id=public.current_profile_id() AND public.current_user_role()='customer') OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())));
CREATE POLICY file_page_analyses_colored_registered_owner_select ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.file_analyses AS analysis_record JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id JOIN public.order_submissions AS submission_record ON submission_record.id=file_record.submission_id WHERE analysis_record.id=file_page_analyses.file_analysis_id AND analysis_record.service_code='colored_print' AND ((submission_record.customer_id=public.current_profile_id() AND public.current_user_role()='customer') OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())));
CREATE POLICY submission_finishing_items_colored_registered_owner_select ON public.submission_finishing_items FOR SELECT TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=submission_finishing_items.submission_id AND submission_record.service_code='colored_print' AND (public.swiftpress_is_service_role_request() OR (submission_record.customer_id=public.current_profile_id() AND public.current_user_role()='customer') OR public.can_access_branch(submission_record.branch_id))));
CREATE POLICY submission_cost_items_colored_registered_owner_insert ON public.submission_cost_items FOR INSERT TO swiftpress_registered_order_owner
WITH CHECK(service_code='colored_print' AND EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=submission_cost_items.submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.service_code='colored_print' AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL AND public.current_user_role()='customer'));
CREATE POLICY submission_cost_items_colored_registered_owner_delete ON public.submission_cost_items FOR DELETE TO swiftpress_registered_order_owner
USING(EXISTS(SELECT 1 FROM public.order_submissions AS submission_record WHERE submission_record.id=submission_cost_items.submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.service_code='colored_print' AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL AND public.current_user_role()='customer'));
CREATE POLICY order_submissions_colored_registered_owner_update ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
USING(public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL)
WITH CHECK(public.current_user_role()='customer' AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND branch_locked_at IS NOT NULL AND ((status='draft' AND configuration_locked_at IS NULL) OR (status='payment_pending' AND configuration_locked_at IS NOT NULL)));

CREATE FUNCTION public.get_registered_customer_colored_print_configuration(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  v_result jsonb;
  v_afa_results jsonb;
  v_file_result jsonb;
  v_analysis_result jsonb;
  v_file_count integer := 0;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',submission_record.id,'service_code',submission_record.service_code,'paper_size',submission_record.paper_size,'quantity',submission_record.quantity,
    'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('finishing_code',item.finishing_code,'quantity',item.quantity,'target_file_id',item.target_file_id,'target_page_number',item.target_page_number) ORDER BY item.id) FROM public.submission_finishing_items AS item WHERE item.submission_id=submission_record.id),'[]'::jsonb))
  INTO v_result FROM public.order_submissions AS submission_record WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.order_type='registered' AND submission_record.guest_session_id IS NULL AND submission_record.service_code='colored_print' AND submission_record.status='draft' AND submission_record.branch_locked_at IS NOT NULL AND submission_record.configuration_locked_at IS NULL;

  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;

  v_afa_results := public.get_registered_customer_file_analysis_results(p_submission_id);

  IF v_afa_results IS NULL
     OR pg_catalog.jsonb_typeof(v_afa_results) <> 'object'
     OR (SELECT pg_catalog.count(*) FROM pg_catalog.jsonb_object_keys(v_afa_results)) <> 3
     OR NOT (v_afa_results ? 'submission_id' AND v_afa_results ? 'service_code' AND v_afa_results ? 'files')
     OR v_afa_results ->> 'submission_id' <> p_submission_id::text
     OR v_afa_results ->> 'service_code' <> 'colored_print'
     OR pg_catalog.jsonb_typeof(v_afa_results -> 'files') <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis results are inconsistent' USING ERRCODE='55000';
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
      RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000';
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
           AND file_record.validation_status = 'valid'
           AND file_record.page_count = (v_analysis_result ->> 'total_pages')::integer
           AND file_record.canonical_sha256_hex IS NOT NULL
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000';
    END IF;
  END LOOP;

  IF v_file_count = 0 THEN
    RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000';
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
END;$function$;

CREATE FUNCTION public.enforce_colored_printable_output()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_submission_id uuid; v_service text; v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN IF NEW.service_code<>'colored_print' OR NEW.status<>'payment_pending' THEN RETURN NEW; END IF; v_submission_id:=NEW.id; v_service:=NEW.service_code;
  ELSIF TG_TABLE_NAME='payments' THEN IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF; v_submission_id:=NEW.submission_id; SELECT service_code INTO v_service FROM public.order_submissions WHERE id=v_submission_id;
  ELSIF TG_TABLE_NAME='orders' THEN IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF; v_submission_id:=NEW.submission_id; v_service:=NEW.service_code;
  ELSE RAISE EXCEPTION 'SwiftPress Colored printable-output guard is misconfigured' USING ERRCODE='55000'; END IF;
  IF v_service<>'colored_print' THEN RETURN NEW; END IF;
  SELECT * INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(v_submission_id);
  IF v_printable IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable' USING ERRCODE='55000'; END IF;
  IF v_printable=0 THEN RAISE EXCEPTION 'SwiftPress Colored submission has no printable content' USING ERRCODE='55000'; END IF;
  IF TG_TABLE_NAME='order_submissions' THEN NEW.calculation_snapshot:=NEW.calculation_snapshot||pg_catalog.jsonb_build_object('source_pages_per_copy',v_source,'printable_pages_per_copy',v_printable,'blank_pages_skipped_per_copy',v_blank,'monochrome_pages_per_copy',v_mono,'actual_color_pages_per_copy',v_color);
  ELSIF TG_TABLE_NAME='orders' AND NEW.total_pages IS DISTINCT FROM v_source THEN RAISE EXCEPTION 'SwiftPress Colored source page snapshot is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN NEW;
END;$function$;

CREATE FUNCTION public.get_branch_colored_print_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_branch uuid; v_result jsonb;
BEGIN
  v_branch:=public.current_branch_id(); IF v_branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',o.id,'order_reference',o.order_reference,'customer_name',o.customer_display_name_snapshot,'status',o.status,'quantity',o.quantity,'total_pages',o.total_pages,'printable_pages',CASE WHEN counts.source_pages=o.total_pages THEN counts.printable_pages ELSE NULL END,'blank_pages',CASE WHEN counts.source_pages=o.total_pages THEN counts.blank_pages ELSE NULL END,'paper_size',o.paper_size,'position',q.position,'earliest_ready_at',e.earliest_ready_at) ORDER BY CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,q.position NULLS FIRST),'[]'::jsonb) INTO v_result FROM public.orders AS o LEFT JOIN public.queue_entries AS q ON q.order_id=o.id AND q.removed_at IS NULL LEFT JOIN public.order_estimates AS e ON e.order_id=o.id LEFT JOIN LATERAL public.swiftpress_colored_submission_production_counts(o.submission_id) AS counts ON true WHERE o.branch_id=v_branch AND o.service_code='colored_print' AND o.queue_lane='standard' AND o.status IN('confirmed','processing','ready_for_claiming');
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.start_next_colored_print_order(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_branch uuid; v_expected uuid; v_now timestamptz:=pg_catalog.clock_timestamp(); v_duration integer;
BEGIN
  v_branch:=public.current_branch_id(); IF v_branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_branch::text||':standard',0));
  IF EXISTS(SELECT 1 FROM public.orders WHERE branch_id=v_branch AND queue_lane='standard' AND status='processing') THEN RAISE EXCEPTION 'SwiftPress Standard lane already has a Processing order' USING ERRCODE='55000'; END IF;
  SELECT q.order_id INTO v_expected FROM public.queue_entries AS q JOIN public.orders AS o ON o.id=q.order_id WHERE q.branch_id=v_branch AND q.queue_lane='standard' AND q.removed_at IS NULL AND o.status='confirmed' ORDER BY CASE WHEN o.order_type='walk_in' THEN 0 ELSE 1 END,q.position LIMIT 1 FOR UPDATE OF q;
  IF v_expected IS NULL OR v_expected<>p_order_id THEN RAISE EXCEPTION 'Only the next eligible Standard order may start Processing' USING ERRCODE='55000'; END IF;
  PERFORM 1 FROM public.orders WHERE id=p_order_id AND branch_id=v_branch AND service_code='colored_print' AND status='confirmed' FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored order is unavailable' USING ERRCODE='P0002'; END IF;
  UPDATE public.orders SET status='processing',processing_started_at=v_now WHERE id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'confirmed','processing','admin',public.current_profile_id(),'Production started',v_now);
  UPDATE public.queue_entries SET removed_at=v_now,removal_reason='processing_started' WHERE order_id=p_order_id AND removed_at IS NULL;
  UPDATE public.queue_entries SET position=position+1000000 WHERE branch_id=v_branch AND queue_lane='standard' AND removed_at IS NULL;
  WITH normalized AS(SELECT id,pg_catalog.row_number() OVER(ORDER BY position)::integer AS next_position FROM public.queue_entries WHERE branch_id=v_branch AND queue_lane='standard' AND removed_at IS NULL) UPDATE public.queue_entries AS q SET position=normalized.next_position FROM normalized WHERE normalized.id=q.id;
  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch); v_duration:=public.swiftpress_order_duration_seconds(p_order_id);
  IF v_duration IS NOT NULL THEN INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,earliest_ready_at,latest_ready_at,calculation_snapshot,calculated_at) VALUES(p_order_id,v_branch,'standard','queue_based','available',0,v_duration,v_now+pg_catalog.make_interval(secs=>v_duration),v_now+pg_catalog.make_interval(secs=>v_duration),pg_catalog.jsonb_build_object('job_duration_seconds',v_duration,'printable_pages',true),v_now) ON CONFLICT(order_id) DO UPDATE SET status='available',queue_wait_seconds=0,job_duration_seconds=v_duration,earliest_ready_at=EXCLUDED.earliest_ready_at,latest_ready_at=EXCLUDED.latest_ready_at,unavailable_reason=NULL,calculation_snapshot=EXCLUDED.calculation_snapshot,calculated_at=v_now;
  ELSE INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,queue_wait_seconds,job_duration_seconds,unavailable_reason,calculation_snapshot,calculated_at) VALUES(p_order_id,v_branch,'standard','queue_based','unavailable',0,0,'missing_etc_baseline','{}'::jsonb,v_now) ON CONFLICT(order_id) DO UPDATE SET status='unavailable',queue_wait_seconds=0,job_duration_seconds=0,earliest_ready_at=NULL,latest_ready_at=NULL,unavailable_reason='missing_etc_baseline',calculation_snapshot='{}'::jsonb,calculated_at=v_now; END IF;
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','processing');
END;$function$;

CREATE FUNCTION public.mark_colored_print_order_ready(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_now timestamptz:=pg_catalog.clock_timestamp(); v_token text; v_hash text; v_fingerprint text; v_key text;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id AND status='processing' AND service_code='colored_print' FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress Ready transition is unavailable' USING ERRCODE='42501'; END IF;
  v_key:=pg_catalog.current_setting('app.settings.jwt_secret',true); IF v_key IS NULL OR pg_catalog.length(v_key)<32 THEN RAISE EXCEPTION 'SwiftPress claim-token encryption is not configured' USING ERRCODE='55000'; END IF;
  v_token:=pg_catalog.lpad((100000+((('x'||pg_catalog.encode(extensions.gen_random_bytes(4),'hex'))::bit(32)::bigint%900000)))::text,6,'0'); v_hash:=extensions.crypt(v_token,extensions.gen_salt('bf',10)); v_fingerprint:=pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token,'sha256'),'hex'),1,12);
  UPDATE public.orders SET status='ready_for_claiming',ready_at=v_now WHERE id=p_order_id; DELETE FROM public.order_estimates WHERE order_id=p_order_id;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'processing','ready_for_claiming','admin',public.current_profile_id(),'Production completed',v_now);
  INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by) VALUES(p_order_id,1,'active',v_hash,pg_catalog.encode(extensions.pgp_sym_encrypt(v_token,v_key,'cipher-algo=aes256,compress-algo=0'),'base64'),v_fingerprint,public.current_profile_id());
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'ready_for_claiming','Order ready for claiming','Your Colored Print order is ready. Open the order to view your secure claim PIN.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','ready_for_claiming');
END;$function$;

CREATE FUNCTION public.release_colored_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint; v_rule record; v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp(); v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer; v_has_paper boolean:=false; v_has_black boolean:=false; v_has_color boolean:=false; v_has_finishing boolean:=false;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status='completed' AND v_order.service_code='colored_print' AND EXISTS(SELECT 1 FROM public.release_records WHERE order_id=p_order_id AND action_type='order_released') THEN RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','already_released',true); END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'colored_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress Colored order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(v_order.submission_id); IF v_printable IS NULL OR v_printable<=0 OR v_source IS DISTINCT FROM v_order.total_pages THEN RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE; IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at) VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,pg_catalog.jsonb_build_object('service_code','colored_print','source_pages',v_source,'printable_pages',v_printable,'blank_pages_skipped',v_blank,'monochrome_pages',v_mono,'actual_color_pages',v_color),v_now) RETURNING id INTO v_release_id;
  FOR v_rule IN SELECT rule.*,item.code FROM public.inventory_usage_rules AS rule JOIN public.inventory_items AS item ON item.id=rule.inventory_item_id WHERE rule.service_code='colored_print' AND rule.is_active AND item.is_active AND (rule.paper_size IS NULL OR rule.paper_size=v_order.paper_size) AND (rule.finishing_code IS NULL OR EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code=rule.finishing_code)) ORDER BY rule.inventory_item_id LOOP
    IF v_rule.code='black_toner_yield' THEN v_has_black:=true; SELECT pg_catalog.round(COALESCE(pg_catalog.sum(p.black_coverage_pct),0)/5.0*v_order.quantity,4) INTO v_required FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.order_id=p_order_id AND p.analysis_payload->>'page_classification'='MONOCHROME';
    ELSIF v_rule.code='colored_toner_yield' THEN v_has_color:=true; SELECT pg_catalog.round(COALESCE(pg_catalog.sum(p.colored_coverage_pct),0)/5.0*v_order.quantity,4) INTO v_required FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.order_id=p_order_id AND p.analysis_payload->>'page_classification'='ACTUAL_COLOR';
    ELSIF v_rule.finishing_code='staple' THEN v_has_finishing:=true; v_required:=v_order.quantity*v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code='lamination' THEN v_has_finishing:=true; SELECT COALESCE(pg_catalog.sum(quantity),0)*v_rule.quantity_per_unit INTO v_required FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code='lamination';
    ELSIF v_rule.consumption_basis='per_printed_page' THEN v_has_paper:=true; v_required:=v_printable*v_order.quantity*v_rule.quantity_per_unit;
    ELSE RAISE EXCEPTION 'SwiftPress Colored inventory rule is unsupported' USING ERRCODE='55000'; END IF;
    IF v_required IS NULL OR v_required<0 THEN RAISE EXCEPTION 'SwiftPress Colored inventory requirement is invalid' USING ERRCODE='55000'; END IF; IF v_required=0 THEN CONTINUE; END IF;
    SELECT quantity_on_hand INTO v_before FROM public.branch_inventory WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id FOR UPDATE; IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_rule.code USING ERRCODE='23514'; END IF;
    v_after:=v_before-v_required; UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id;
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata) VALUES(v_order.branch_id,v_rule.inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_rule.inventory_item_id::text,'Colored Print order release',pg_catalog.jsonb_build_object('usage_rule_id',v_rule.id,'is_provisional',v_rule.is_provisional,'source_pages',v_source,'printable_pages',v_printable,'blank_pages_skipped',v_blank));
  END LOOP;
  IF NOT v_has_paper OR NOT v_has_black OR NOT v_has_color OR (EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code IN('staple','lamination')) AND NOT v_has_finishing) THEN RAISE EXCEPTION 'SwiftPress Colored inventory configuration is unavailable' USING ERRCODE='55000'; END IF;
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id; UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your Colored Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id,'already_released',false);
END;$function$;

-- Replace shared protected functions as their isolated owner. Browser return
-- remains non-authoritative; only the service-role webhook can confirm payment.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_or_create_registered_customer_paymongo_payment(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_customer_id uuid; v_submission public.order_submissions%ROWTYPE; v_payment public.payments%ROWTYPE; v_service_name text;
BEGIN
  v_customer_id:=public.current_profile_id();
  IF v_customer_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer_id AND guest_session_id IS NULL AND order_type='registered' AND service_code IN('book_binding','bw_print','colored_print');
  IF NOT FOUND OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<=0 THEN RAISE EXCEPTION 'SwiftPress submission is not eligible for payment' USING ERRCODE='55000'; END IF;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code AND is_active;
  SELECT * INTO v_payment FROM public.payments WHERE submission_id=p_submission_id AND method='gcash_online' AND status='pending' ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF NOT FOUND THEN INSERT INTO public.payments(submission_id,branch_id,method,amount,provider,idempotency_key,metadata) VALUES(p_submission_id,v_submission.branch_id,'gcash_online',v_submission.total_amount,'paymongo','paymongo-checkout:'||p_submission_id::text||':'||pg_catalog.gen_random_uuid()::text,pg_catalog.jsonb_build_object('provider_api_version','v2')) RETURNING * INTO v_payment;
  ELSIF v_payment.amount<>v_submission.total_amount OR v_payment.branch_id<>v_submission.branch_id OR v_payment.provider<>'paymongo' THEN RAISE EXCEPTION 'SwiftPress pending payment is inconsistent' USING ERRCODE='55000'; END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'submission_id',v_payment.submission_id,'service_code',v_submission.service_code,'service_display_name',v_service_name,'amount',v_payment.amount,'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,'checkout_url',v_payment.metadata->>'checkout_url');
END;$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_payment_state(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress payment state requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'submission_status',s.status,'total_amount',s.total_amount,'payment_id',p.id,'payment_status',p.status,'provider_reference',p.provider_reference,'order_id',o.id,'order_reference',o.order_reference,'order_status',o.status) INTO v_result FROM public.order_submissions AS s LEFT JOIN LATERAL(SELECT * FROM public.payments WHERE submission_id=s.id ORDER BY created_at DESC LIMIT 1) AS p ON true LEFT JOIN public.orders AS o ON o.id=p.order_id WHERE s.id=p_submission_id AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.service_code IN('book_binding','bw_print','colored_print') AND s.status IN('payment_pending','converted');
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress payment state is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE OR REPLACE FUNCTION public.confirm_registered_customer_paymongo_payment(p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,p_amount_centavos bigint,p_paid_at timestamptz,p_event_id text,p_livemode boolean)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_payment public.payments%ROWTYPE; v_submission public.order_submissions%ROWTYPE; v_order_id uuid; v_order_reference text; v_queue_position integer; v_customer_name text; v_service_name text; v_printable integer;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501'; END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$' OR p_provider_payment_id!~'^pay_[A-Za-z0-9]+$' OR p_amount_centavos<=0 OR p_paid_at IS NULL OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id)='' THEN RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_payment.status='successful' THEN SELECT id,order_reference INTO v_order_id,v_order_reference FROM public.orders WHERE id=v_payment.order_id; RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',true); END IF;
  IF v_payment.status<>'pending' OR v_payment.method<>'gcash_online' OR v_payment.provider<>'paymongo' OR v_payment.provider_reference<>p_checkout_session_id THEN RAISE EXCEPTION 'SwiftPress PayMongo payment attempt is inconsistent' USING ERRCODE='55000'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=v_payment.submission_id FOR UPDATE;
  IF NOT FOUND OR v_submission.order_type<>'registered' OR v_submission.guest_session_id IS NOT NULL OR v_submission.service_code NOT IN('book_binding','bw_print','colored_print') OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL OR v_submission.total_amount<>v_payment.amount OR (v_submission.total_amount*100)::bigint<>p_amount_centavos OR v_submission.branch_id<>v_payment.branch_id OR v_submission.calculation_snapshot->>'locked_total_amount' IS DISTINCT FROM v_submission.total_amount::text THEN RAISE EXCEPTION 'SwiftPress locked transaction does not match the provider payment' USING ERRCODE='55000'; END IF;
  IF v_submission.service_code='colored_print' THEN SELECT counts.printable_pages INTO v_printable FROM public.swiftpress_colored_submission_production_counts(v_submission.id) AS counts; IF v_printable IS NULL OR v_printable<=0 OR v_submission.calculation_snapshot->>'service_code'<>'colored_print' OR v_submission.calculation_snapshot->>'algorithm_version'<>'colored-printable-color-v1' THEN RAISE EXCEPTION 'SwiftPress Colored production snapshot is invalid' USING ERRCODE='55000'; END IF; END IF;
  SELECT full_name INTO v_customer_name FROM public.profiles WHERE id=v_submission.customer_id AND role='customer' AND is_active;
  SELECT display_name INTO v_service_name FROM public.services WHERE code=v_submission.service_code;
  IF v_customer_name IS NULL OR v_service_name IS NULL THEN RAISE EXCEPTION 'SwiftPress order snapshot dependencies are unavailable' USING ERRCODE='55000'; END IF;
  v_order_id:=pg_catalog.gen_random_uuid(); v_order_reference:='ORD-'||pg_catalog.to_char(pg_catalog.clock_timestamp(),'YYYY')||'-'||pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(v_order_id::text,'-',''),1,8));
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,uses_provisional_configuration,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at) VALUES(v_order_id,v_order_reference,v_submission.id,v_submission.branch_id,v_submission.customer_id,v_submission.service_code,'registered','confirmed','standard',v_submission.quantity,v_submission.paper_size,v_submission.total_pages,v_submission.total_amount,v_submission.uses_provisional_configuration,v_customer_name,v_service_name,v_submission.calculation_snapshot||pg_catalog.jsonb_build_object('cost_items',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id) FROM public.submission_cost_items AS item WHERE item.submission_id=v_submission.id)),p_paid_at,p_paid_at);
  UPDATE public.order_files SET order_id=v_order_id WHERE submission_id=v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at) VALUES(v_order_id,NULL,'confirmed','payment_gateway','Authoritative PayMongo payment confirmation',p_paid_at);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_submission.branch_id::text||':standard',0));
  SELECT COALESCE(pg_catalog.max(position),0)+1 INTO v_queue_position FROM public.queue_entries WHERE branch_id=v_submission.branch_id AND queue_lane='standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES(v_order_id,v_submission.branch_id,'standard',v_queue_position,p_paid_at);
  UPDATE public.payments SET status='successful',order_id=v_order_id,paid_at=p_paid_at,metadata=metadata||pg_catalog.jsonb_build_object('provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,'livemode',p_livemode,'verified_at',pg_catalog.clock_timestamp()) WHERE id=v_payment.id;
  UPDATE public.order_submissions SET status='converted' WHERE id=v_submission.id;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_submission.customer_id,v_order_id,'confirmed','Order confirmed',pg_catalog.format('Your %s order has been paid and added to the Standard queue.',v_service_name),pg_catalog.jsonb_build_object('order_reference',v_order_reference));
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order_id,'order_reference',v_order_reference,'status','successful','already_finalized',false);
END;$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_order public.orders%ROWTYPE; v_setup integer; v_unit integer; v_finishing integer:=0; v_source integer; v_production integer;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND OR v_order.queue_lane<>'standard' THEN RETURN NULL; END IF;
  IF v_order.service_code='bw_print' THEN SELECT counts.source_pages,counts.printable_pages INTO v_source,v_production FROM public.swiftpress_bw_submission_production_counts(v_order.submission_id) AS counts;
  ELSIF v_order.service_code='colored_print' THEN SELECT counts.source_pages,counts.printable_pages INTO v_source,v_production FROM public.swiftpress_colored_submission_production_counts(v_order.submission_id) AS counts;
  ELSE v_source:=v_order.total_pages; v_production:=v_order.total_pages; END IF;
  IF v_production IS NULL OR v_production<=0 OR v_source IS DISTINCT FROM v_order.total_pages THEN RETURN NULL; END IF;
  SELECT maximum_duration_seconds INTO v_setup FROM public.etc_baselines WHERE is_active AND baseline_type='service_setup' AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis='per_order' AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY(branch_id IS NOT NULL) DESC LIMIT 1;
  SELECT maximum_duration_seconds INTO v_unit FROM public.etc_baselines WHERE is_active AND baseline_type='service_per_page' AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis IN('per_page','per_piece') AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY(branch_id IS NOT NULL) DESC LIMIT 1;
  IF v_setup IS NULL OR v_unit IS NULL THEN RETURN NULL; END IF;
  SELECT COALESCE(pg_catalog.sum(CASE baseline.calculation_basis WHEN 'per_order' THEN baseline.maximum_duration_seconds WHEN 'per_selected_piece' THEN baseline.maximum_duration_seconds*item.quantity ELSE 0 END),0)::integer INTO v_finishing FROM public.submission_finishing_items AS item JOIN LATERAL(SELECT * FROM public.etc_baselines WHERE is_active AND baseline_type='finishing' AND finishing_code=item.finishing_code AND queue_lane='standard' AND calculation_mode='queue_based' AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY(branch_id IS NOT NULL) DESC LIMIT 1) AS baseline ON true WHERE item.submission_id=v_order.submission_id;
  RETURN v_setup+(v_unit*v_production*v_order.quantity)+v_finishing;
END;$function$;

CREATE OR REPLACE FUNCTION public.get_registered_customer_order_detail(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress order details require an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('id',o.id,'order_reference',o.order_reference,'status',o.status,'service_code',o.service_code,'service_display_name',o.service_display_name_snapshot,'branch_name',b.name,'quantity',o.quantity,'paper_size',o.paper_size,'total_pages',o.total_pages,'printable_pages',CASE WHEN o.service_code IN('bw_print','colored_print') THEN (o.pricing_snapshot->>'printable_pages_per_copy')::integer ELSE NULL END,'blank_pages',CASE WHEN o.service_code IN('bw_print','colored_print') THEN (o.pricing_snapshot->>'blank_pages_skipped_per_copy')::integer ELSE NULL END,'total_amount',o.total_amount,'created_at',o.created_at,'confirmed_at',o.confirmed_at,'processing_started_at',o.processing_started_at,'ready_at',o.ready_at,'completed_at',o.completed_at,'estimate',CASE WHEN e.order_id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object('status',e.status,'earliest_ready_at',e.earliest_ready_at,'latest_ready_at',e.latest_ready_at,'unavailable_reason',e.unavailable_reason) END,'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'page_count',f.page_count,'created_at',f.created_at) ORDER BY f.file_sequence) FROM public.order_files AS f WHERE f.order_id=o.id),'[]'::jsonb),'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('from_status',h.from_status,'to_status',h.to_status,'changed_at',h.changed_at,'reason',h.reason) ORDER BY h.changed_at) FROM public.order_status_history AS h WHERE h.order_id=o.id),'[]'::jsonb),'cost_items',COALESCE(o.pricing_snapshot->'cost_items','[]'::jsonb),'page_analyses',COALESCE(o.pricing_snapshot->'page_analyses','[]'::jsonb),'finishing_items',COALESCE(o.pricing_snapshot->'finishing_items','[]'::jsonb)) INTO v_result FROM public.orders AS o JOIN public.branches AS b ON b.id=o.branch_id LEFT JOIN public.order_estimates AS e ON e.order_id=o.id WHERE o.id=p_order_id AND o.customer_id=public.current_profile_id() AND o.order_type='registered';
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress order is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

CREATE FUNCTION public.get_registered_customer_review_service(p_submission_id uuid)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_service_code text;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress review requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT service_code INTO v_service_code FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code IN('book_binding','bw_print','colored_print') AND status IN('draft','payment_pending') AND branch_locked_at IS NOT NULL;
  IF v_service_code IS NULL THEN RAISE EXCEPTION 'SwiftPress review is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_service_code;
END;$function$;

CREATE FUNCTION public.get_registered_customer_colored_print_cost_preview(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_result jsonb; v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored preview requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(p_submission_id);
  SELECT pg_catalog.jsonb_build_object('submission_id',submission_record.id,'status',submission_record.status,'is_locked',submission_record.configuration_locked_at IS NOT NULL,'branch',pg_catalog.jsonb_build_object('id',branch_record.id,'name',branch_record.name,'address',branch_record.address),'service',pg_catalog.jsonb_build_object('code',service_record.code,'display_name',service_record.display_name),'paper_size',submission_record.paper_size,'quantity',submission_record.quantity,'total_pages',submission_record.total_pages,'printable_pages',v_printable,'blank_pages',v_blank,'uses_provisional_configuration',submission_record.uses_provisional_configuration,'calculation_snapshot',submission_record.calculation_snapshot,
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,'mime_type',file_record.mime_type,'page_count',file_record.page_count,'has_preview',file_record.preview_object_path IS NOT NULL) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb),
    'finishing_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id) FROM public.submission_finishing_items AS item WHERE item.submission_id=submission_record.id),'[]'::jsonb),
    'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',item.id,'item_type',item.item_type,'description',item.description,'quantity',item.quantity,'unit_amount',item.unit_amount,'line_amount',item.line_amount,'is_provisional_snapshot',item.is_provisional_snapshot,'metadata',item.metadata) ORDER BY item.id) FROM public.submission_cost_items AS item WHERE item.submission_id=submission_record.id),'[]'::jsonb),'subtotal_amount',submission_record.subtotal_amount,'finishing_amount',submission_record.finishing_amount,'total_amount',submission_record.total_amount)
  INTO v_result FROM public.order_submissions AS submission_record JOIN public.branches AS branch_record ON branch_record.id=submission_record.branch_id JOIN public.services AS service_record ON service_record.code=submission_record.service_code WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.service_code='colored_print' AND submission_record.order_type='registered' AND submission_record.status IN('draft','payment_pending') AND submission_record.total_pages IS NOT NULL AND submission_record.total_amount>0 AND submission_record.calculation_snapshot<>'{}'::jsonb AND v_printable>0;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored preview is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.calculate_registered_customer_colored_print_cost(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE; v_page record; v_rate record; v_base_tier text; v_visual_tier text;
  v_file_count integer; v_source integer; v_printable integer; v_blank integer; v_mono integer; v_color integer;
  v_page_total numeric(12,2); v_finishing_total numeric(12,2); v_files jsonb; v_pages jsonb; v_finishing jsonb; v_provisional boolean:=false;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored costing requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND order_type='registered' AND guest_session_id IS NULL AND service_code='colored_print' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_submission.paper_size IS NULL OR v_submission.paper_size NOT IN('short','a4','long') OR v_submission.quantity<=0 THEN RAISE EXCEPTION 'SwiftPress Colored submission is not eligible for costing' USING ERRCODE='P0002'; END IF;
  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages,counts.monochrome_pages,counts.actual_color_pages INTO v_source,v_printable,v_blank,v_mono,v_color FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;
  IF v_source IS NULL OR v_printable IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored analysis is incomplete' USING ERRCODE='55000'; END IF;
  IF v_printable=0 THEN RAISE EXCEPTION 'SwiftPress Colored submission has no printable content' USING ERRCODE='55000'; END IF;
  SELECT pg_catalog.count(*)::integer,pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,'sha256_hex',file_record.sha256_hex,'canonical_sha256_hex',file_record.canonical_sha256_hex,'page_count',file_record.page_count,'analysis_id',analysis_record.id,'analysis_engine_version',analysis_record.engine_version,'analysis_completed_at',analysis_record.completed_at) ORDER BY file_record.file_sequence)
  INTO v_file_count,v_files FROM public.order_files AS file_record JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='colored_print' AND analysis_record.status='completed' AND analysis_record.total_pages=file_record.page_count WHERE file_record.submission_id=p_submission_id AND file_record.order_id IS NULL AND file_record.deleted_at IS NULL AND file_record.validation_status='valid' AND file_record.canonical_sha256_hex IS NOT NULL;
  IF v_file_count=0 OR v_file_count<>(SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL) THEN RAISE EXCEPTION 'SwiftPress Colored canonical analysis is incomplete' USING ERRCODE='55000'; END IF;
  IF EXISTS(SELECT 1 FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND (p.analysis_payload->>'algorithm_version'<>'colored-printable-color-v1' OR p.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR') OR pg_catalog.jsonb_typeof(p.analysis_payload->'commercial_coverage_pct') IS DISTINCT FROM 'number' OR pg_catalog.jsonb_typeof(p.analysis_payload->'visual_only') IS DISTINCT FROM 'boolean' OR (p.analysis_payload->>'commercial_coverage_pct')::numeric NOT BETWEEN 0 AND 100 OR p.analysis_payload->>'color_detection_state' NOT IN('NOT_DETECTED','DETECTED','UNCERTAIN') OR (p.analysis_payload->>'color_detection_state'='UNCERTAIN' AND p.analysis_payload->>'page_classification'<>'ACTUAL_COLOR') OR (p.analysis_payload->>'page_classification'='MONOCHROME' AND p.analysis_payload->>'color_detection_state'<>'NOT_DETECTED') OR (p.analysis_payload->>'page_classification'='ACTUAL_COLOR' AND (p.analysis_payload->>'visual_surcharge_tier' IS NOT NULL OR p.analysis_payload->>'logo_state'<>'NOT_DETECTED' OR p.analysis_payload->>'visual_only'<>'false')))) THEN RAISE EXCEPTION 'SwiftPress Colored analysis evidence is inconsistent' USING ERRCODE='55000'; END IF;
  DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  FOR v_page IN SELECT p.*,f.original_file_name,f.file_sequence FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id AND a.service_code='colored_print' JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id ORDER BY f.file_sequence,p.page_number LOOP
    IF v_page.analysis_payload->>'page_classification'='BLANK' THEN
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='colored_print' AND r.paper_size=v_submission.paper_size AND t.tier_code='colored_blank' AND r.is_active AND t.is_active;
      IF NOT FOUND OR v_rate.amount<>0 THEN RAISE EXCEPTION 'SwiftPress Colored Blank rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - Blank',v_page.original_file_name,v_page.page_number),v_submission.quantity,0,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification','BLANK','production_skipped',true));
    ELSIF v_page.analysis_payload->>'page_classification'='MONOCHROME' THEN
      v_base_tier:=CASE WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=25 THEN 'bw_minimum' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=50 THEN 'bw_quarter' WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=75 THEN 'bw_half' ELSE 'bw_whole' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W rate for a Monochrome page is unavailable' USING ERRCODE='55000'; END IF;
      IF v_page.analysis_payload->>'visual_only'<>'true' THEN
        INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - Monochrome - B&W Pricing',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification','MONOCHROME','pricing_family','bw','bw_tier_code',v_base_tier));
        v_provisional:=v_provisional OR v_rate.is_provisional;
      END IF;
      IF v_page.analysis_payload->>'visual_content_state'='DETECTED' THEN
        v_visual_tier:=CASE WHEN (v_page.analysis_payload->>'visual_content_union_pct')::numeric>=50 THEN 'bw_visual_high' ELSE 'bw_visual_low' END;
        SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code=v_visual_tier AND r.is_active AND t.is_active;
        IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W visual rate is unavailable' USING ERRCODE='55000'; END IF;
        INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W visual surcharge',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','visual_content','classification','MONOCHROME','bw_tier_code',v_visual_tier));
        v_provisional:=v_provisional OR v_rate.is_provisional;
      END IF;
      IF v_page.analysis_payload->>'logo_state'='DETECTED' THEN
        SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='bw_print' AND r.paper_size IS NULL AND t.tier_code='bw_logo' AND r.is_active AND t.is_active;
        IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W logo rate is unavailable' USING ERRCODE='55000'; END IF;
        INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - B&W logo',v_page.original_file_name,v_page.page_number),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','logo','classification','MONOCHROME'));
        v_provisional:=v_provisional OR v_rate.is_provisional;
      END IF;
    ELSE
      v_base_tier:=CASE WHEN (v_page.analysis_payload->>'commercial_coverage_pct')::numeric<=50 THEN 'colored_minimum' ELSE 'colored_whole' END;
      SELECT r.id,r.amount,r.is_provisional INTO v_rate FROM public.document_print_rates AS r JOIN public.coverage_tiers AS t ON t.id=r.coverage_tier_id WHERE r.service_code='colored_print' AND r.paper_size=v_submission.paper_size AND t.tier_code=v_base_tier AND r.is_active AND t.is_active;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored page rate is unavailable' USING ERRCODE='55000'; END IF;
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,file_page_analysis_id,document_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'document_page','colored_print',v_page.id,v_rate.id,pg_catalog.format('%s - Page %s - %s',v_page.original_file_name,v_page.page_number,CASE v_base_tier WHEN 'colored_minimum' THEN 'Minimum Color' ELSE 'Whole Color' END),v_submission.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('component','base','classification','ACTUAL_COLOR','pricing_family','colored','colored_tier_code',v_base_tier,'bw_surcharges_applied',false));
      v_provisional:=v_provisional OR v_rate.is_provisional;
    END IF;
  END LOOP;
  FOR v_rate IN SELECT item.*,rate_record.id AS rate_id,rate_record.amount,rate_record.is_provisional FROM public.submission_finishing_items AS item JOIN public.finishing_rates AS rate_record ON rate_record.finishing_code=item.finishing_code AND rate_record.is_active WHERE item.submission_id=p_submission_id ORDER BY item.id LOOP
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,finishing_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,v_rate.finishing_code::public.cost_item_type,'colored_print',v_rate.rate_id,CASE v_rate.finishing_code WHEN 'staple' THEN 'Staple' WHEN 'folder' THEN 'Folder' ELSE pg_catalog.format('Lamination - page %s',v_rate.target_page_number) END,v_rate.quantity,v_rate.amount,v_rate.is_provisional,pg_catalog.jsonb_build_object('target_file_id',v_rate.target_file_id,'target_page_number',v_rate.target_page_number));
    v_provisional:=v_provisional OR v_rate.is_provisional;
  END LOOP;
  SELECT COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type='document_page'),0),COALESCE(pg_catalog.sum(line_amount) FILTER(WHERE item_type IN('staple','folder','lamination')),0) INTO v_page_total,v_finishing_total FROM public.submission_cost_items WHERE submission_id=p_submission_id;
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,'page_number',p.page_number,'tier_code',p.tier_code_snapshot,'tier_name',p.tier_name_snapshot,'black_coverage_pct',p.black_coverage_pct,'colored_coverage_pct',p.colored_coverage_pct,'analysis_payload',p.analysis_payload) ORDER BY f.file_sequence,p.page_number) INTO v_pages FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id),'[]'::jsonb) INTO v_finishing FROM public.submission_finishing_items AS item WHERE item.submission_id=p_submission_id;
  UPDATE public.order_submissions SET total_pages=v_source,subtotal_amount=v_page_total,finishing_amount=v_finishing_total,addon_amount=0,total_amount=v_page_total+v_finishing_total,uses_provisional_configuration=v_provisional,calculation_snapshot=pg_catalog.jsonb_build_object('version',1,'calculated_at',pg_catalog.clock_timestamp(),'service_code','colored_print','algorithm_version','colored-printable-color-v1','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,'copies',v_submission.quantity,'source_pages_per_copy',v_source,'printable_pages_per_copy',v_printable,'blank_pages_skipped_per_copy',v_blank,'monochrome_pages_per_copy',v_mono,'actual_color_pages_per_copy',v_color,'files',v_files,'page_analyses',v_pages,'finishing_items',v_finishing,'subtotal_amount',v_page_total,'finishing_amount',v_finishing_total,'total_amount',v_page_total+v_finishing_total) WHERE id=p_submission_id;
  RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
END;$function$;

CREATE FUNCTION public.proceed_registered_customer_colored_print_submission(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_submission public.order_submissions%ROWTYPE; v_items numeric(12,2); v_printable integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored submission is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_submission.status='payment_pending' AND v_submission.configuration_locked_at IS NOT NULL THEN RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id); END IF;
  PERFORM public.calculate_registered_customer_colored_print_cost(p_submission_id);
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
  SELECT counts.printable_pages INTO v_printable FROM public.swiftpress_colored_submission_production_counts(p_submission_id) AS counts;
  SELECT pg_catalog.sum(line_amount) INTO v_items FROM public.submission_cost_items WHERE submission_id=p_submission_id AND service_code='colored_print';
  IF v_submission.status<>'draft' OR v_submission.configuration_locked_at IS NOT NULL OR v_printable IS NULL OR v_printable<=0 OR v_submission.total_amount<=0 OR v_items IS DISTINCT FROM v_submission.total_amount THEN RAISE EXCEPTION 'SwiftPress Colored submission is not eligible to Proceed' USING ERRCODE='55000'; END IF;
  UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=pg_catalog.clock_timestamp(),calculation_snapshot=calculation_snapshot||pg_catalog.jsonb_build_object('locked_at',pg_catalog.clock_timestamp(),'locked_total_amount',total_amount) WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored submission changed concurrently' USING ERRCODE='40001'; END IF;
  RETURN public.get_registered_customer_colored_print_cost_preview(p_submission_id);
END;$function$;

CREATE FUNCTION public.set_registered_customer_colored_print_configuration(p_submission_id uuid,p_paper_size public.paper_size,p_quantity integer,p_finishing_code text,p_folder_quantity integer,p_lamination_targets jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_submission_id uuid; v_target_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored configuration requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  IF p_paper_size IS NULL OR p_paper_size NOT IN('short','a4','long') OR p_quantity IS NULL OR p_quantity<=0 OR p_finishing_code NOT IN('none','staple','folder','lamination') OR p_lamination_targets IS NULL OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN RAISE EXCEPTION 'SwiftPress Colored configuration is invalid' USING ERRCODE='22023'; END IF;
  IF (p_finishing_code='folder' AND (p_folder_quantity IS NULL OR p_folder_quantity<=0)) OR (p_finishing_code<>'folder' AND p_folder_quantity IS NOT NULL) OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0) OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_submission_id FROM public.order_submissions WHERE id=p_submission_id AND customer_id=public.current_profile_id() AND service_code='colored_print' AND order_type='registered' AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_registered_customer_colored_print_configuration(v_submission_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT(target.file_id,target.page_number)) INTO v_target_count,v_distinct_count FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer);
    IF v_target_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct_count<>v_target_count OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer) LEFT JOIN public.order_files AS file_record ON file_record.id=target.file_id AND file_record.submission_id=v_submission_id AND file_record.deleted_at IS NULL LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='colored_print' AND analysis_record.status='completed' LEFT JOIN public.file_page_analyses AS page_record ON page_record.file_analysis_id=analysis_record.id AND page_record.page_number=target.page_number WHERE file_record.id IS NULL OR page_record.id IS NULL OR page_record.analysis_payload->>'is_blank'<>'false' OR target.quantity IS NULL OR target.quantity<1 OR target.quantity>p_quantity) THEN RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages' USING ERRCODE='22023'; END IF;
  END IF;
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_submission_id;
  IF p_finishing_code='staple' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'staple',p_quantity);
  ELSIF p_finishing_code='folder' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_submission_id,'folder',p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number) SELECT v_submission_id,'lamination',target.quantity,target.file_id,target.page_number FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS target(file_id uuid,page_number integer,quantity integer); END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity WHERE id=v_submission_id;
  RETURN public.get_registered_customer_colored_print_configuration(v_submission_id);
END;$function$;

CREATE FUNCTION public.get_registered_customer_colored_print_analysis_results(p_submission_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'SwiftPress Colored analysis requires an active Registered Customer profile' USING ERRCODE='42501'; END IF;
  SELECT pg_catalog.jsonb_build_object('submission_id',submission_record.id,'service_code',submission_record.service_code,'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('file_id',file_record.id,'file_sequence',file_record.file_sequence,'original_file_name',file_record.original_file_name,'validation_status',file_record.validation_status,'analysis',CASE WHEN analysis_record.id IS NULL THEN NULL ELSE pg_catalog.jsonb_build_object('status',analysis_record.status,'total_pages',analysis_record.total_pages,'pages',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('page_number',page_record.page_number,'tier_code_snapshot',page_record.tier_code_snapshot,'tier_name_snapshot',page_record.tier_name_snapshot,'has_graphic',page_record.has_graphic,'black_coverage_pct',page_record.black_coverage_pct,'colored_coverage_pct',page_record.colored_coverage_pct,'is_blank',page_record.analysis_payload->'is_blank','page_classification',page_record.analysis_payload->>'page_classification','commercial_coverage_pct',page_record.analysis_payload->'commercial_coverage_pct','pricing_family',page_record.analysis_payload->>'pricing_family') ORDER BY page_record.page_number) FROM public.file_page_analyses AS page_record WHERE page_record.file_analysis_id=analysis_record.id),'[]'::jsonb)) END) ORDER BY file_record.file_sequence) FROM public.order_files AS file_record LEFT JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='colored_print' WHERE file_record.submission_id=submission_record.id AND file_record.deleted_at IS NULL),'[]'::jsonb)) INTO v_result FROM public.order_submissions AS submission_record WHERE submission_record.id=p_submission_id AND submission_record.customer_id=public.current_profile_id() AND submission_record.service_code='colored_print' AND submission_record.order_type='registered' AND submission_record.status='draft' AND submission_record.configuration_locked_at IS NULL;
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Colored analysis is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END;$function$;

CREATE FUNCTION public.swiftpress_colored_submission_production_counts(p_submission_id uuid)
RETURNS TABLE(source_pages integer,printable_pages integer,blank_pages integer,monochrome_pages integer,actual_color_pages integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
BEGIN
  RETURN QUERY WITH files AS(SELECT pg_catalog.count(*)::integer AS file_count,pg_catalog.sum(f.page_count)::integer AS source_count FROM public.order_files AS f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL), pages AS(SELECT pg_catalog.count(*)::integer AS page_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'<>'BLANK')::integer AS printable_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'='BLANK')::integer AS blank_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'='MONOCHROME')::integer AS mono_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification'='ACTUAL_COLOR')::integer AS color_count,pg_catalog.count(*) FILTER(WHERE p.analysis_payload->>'page_classification' NOT IN('BLANK','MONOCHROME','ACTUAL_COLOR') OR pg_catalog.jsonb_typeof(p.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean' OR (p.analysis_payload->>'page_classification'='BLANK') IS DISTINCT FROM (p.analysis_payload->>'is_blank'='true') OR p.analysis_payload->>'pricing_family' IS DISTINCT FROM CASE p.analysis_payload->>'page_classification' WHEN 'BLANK' THEN 'blank' WHEN 'MONOCHROME' THEN 'bw' ELSE 'colored' END OR p.black_coverage_pct IS NULL OR p.colored_coverage_pct IS NULL)::integer AS invalid_count FROM public.file_page_analyses AS p JOIN public.file_analyses AS a ON a.id=p.file_analysis_id AND a.service_code='colored_print' AND a.status='completed' JOIN public.order_files AS f ON f.id=a.file_id WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL)
  SELECT files.source_count,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.printable_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.blank_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.mono_count ELSE NULL END,CASE WHEN files.file_count>0 AND pages.page_count=files.source_count AND pages.invalid_count=0 THEN pages.color_count ELSE NULL END FROM files,pages;
END;$function$;

-- Harden callable boundaries and preserve the existing owner model.
REVOKE ALL ON FUNCTION public.get_registered_customer_colored_print_configuration(uuid),public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb),public.get_registered_customer_review_service(uuid),public.get_registered_customer_colored_print_analysis_results(uuid),public.get_registered_customer_colored_print_cost_preview(uuid),public.calculate_registered_customer_colored_print_cost(uuid),public.proceed_registered_customer_colored_print_submission(uuid),public.get_branch_colored_print_queue(),public.start_next_colored_print_order(uuid),public.mark_colored_print_order_ready(uuid),public.release_colored_print_order(uuid,text,public.verification_method) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_colored_print_configuration(uuid),public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb),public.get_registered_customer_review_service(uuid),public.get_registered_customer_colored_print_analysis_results(uuid),public.get_registered_customer_colored_print_cost_preview(uuid),public.calculate_registered_customer_colored_print_cost(uuid),public.proceed_registered_customer_colored_print_submission(uuid),public.get_branch_colored_print_queue(),public.start_next_colored_print_order(uuid),public.mark_colored_print_order_ready(uuid),public.release_colored_print_order(uuid,text,public.verification_method) TO authenticated;
REVOKE ALL ON FUNCTION public.swiftpress_colored_submission_production_counts(uuid),public.enforce_colored_printable_output() FROM PUBLIC,anon,authenticated,service_role;

GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
GRANT swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_registered_customer_colored_print_configuration(uuid) OWNER TO swiftpress_customer_configuration_owner;
ALTER FUNCTION public.set_registered_customer_colored_print_configuration(uuid,public.paper_size,integer,text,integer,jsonb) OWNER TO swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres; REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_registered_customer_colored_print_analysis_results(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_review_service(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_registered_customer_colored_print_cost_preview(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.calculate_registered_customer_colored_print_cost(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.proceed_registered_customer_colored_print_submission(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.swiftpress_colored_submission_production_counts(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.enforce_colored_printable_output() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.get_branch_colored_print_queue() OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.start_next_colored_print_order(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.mark_colored_print_order_ready(uuid) OWNER TO swiftpress_registered_order_owner;
ALTER FUNCTION public.release_colored_print_order(uuid,text,public.verification_method) OWNER TO swiftpress_registered_order_owner;

-- ALTER OWNER removes the migration role's former implicit owner privilege.
-- Use the temporary SET ROLE membership to let the isolated function owner
-- grant postgres only the EXECUTE privilege required while the triggers are
-- created, then remove that direct privilege again before commit.
SET ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.enforce_colored_printable_output() TO postgres;
RESET ROLE;

CREATE TRIGGER enforce_colored_printable_output_on_submission
BEFORE UPDATE OF status ON public.order_submissions
FOR EACH ROW
WHEN (NEW.service_code='colored_print' AND NEW.status='payment_pending')
EXECUTE FUNCTION public.enforce_colored_printable_output();

CREATE TRIGGER enforce_colored_printable_output_on_payment
BEFORE INSERT OR UPDATE OF status ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.enforce_colored_printable_output();

CREATE TRIGGER enforce_colored_printable_output_on_order
BEFORE INSERT ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.enforce_colored_printable_output();

SET ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.enforce_colored_printable_output() FROM postgres;
RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
