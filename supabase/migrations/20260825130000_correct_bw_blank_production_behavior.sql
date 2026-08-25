BEGIN;

-- Preserve source-document page truth while deriving physical B&W output only
-- from completed, page-level trusted analysis. A NULL printable count is a
-- deliberate fail-closed signal for older/incomplete analysis payloads.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_bw_submission_production_counts(p_submission_id uuid)
RETURNS TABLE(source_pages integer, printable_pages integer, blank_pages integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_file_count integer;
  v_analyzed_file_count integer;
  v_source_pages integer;
  v_page_count integer;
  v_printable_pages integer;
  v_blank_pages integer;
  v_invalid_pages integer;
BEGIN
  SELECT pg_catalog.count(*)::integer,pg_catalog.sum(file_record.page_count)::integer
  INTO v_file_count,v_source_pages
  FROM public.order_files AS file_record
  WHERE file_record.submission_id=p_submission_id AND file_record.deleted_at IS NULL;

  SELECT pg_catalog.count(*)::integer
  INTO v_analyzed_file_count
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id=file_record.id
   AND analysis_record.service_code='bw_print'
   AND analysis_record.status='completed'
   AND analysis_record.total_pages=file_record.page_count
  WHERE file_record.submission_id=p_submission_id AND file_record.deleted_at IS NULL;

  SELECT
    pg_catalog.count(*)::integer,
    pg_catalog.count(*) FILTER (
      WHERE page_record.analysis_payload->>'is_blank'='false'
    )::integer,
    pg_catalog.count(*) FILTER (
      WHERE page_record.analysis_payload->>'is_blank'='true'
    )::integer,
    pg_catalog.count(*) FILTER (
      WHERE pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank') IS DISTINCT FROM 'boolean'
         OR page_record.black_coverage_pct IS NULL
         OR (page_record.analysis_payload->>'is_blank'='true' AND (
           page_record.tier_code_snapshot<>'bw_blank' OR page_record.black_coverage_pct<>0
         ))
         OR (page_record.analysis_payload->>'is_blank'='false' AND page_record.tier_code_snapshot='bw_blank')
    )::integer
  INTO v_page_count,v_printable_pages,v_blank_pages,v_invalid_pages
  FROM public.file_page_analyses AS page_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.id=page_record.file_analysis_id
   AND analysis_record.service_code='bw_print'
   AND analysis_record.status='completed'
  JOIN public.order_files AS file_record
    ON file_record.id=analysis_record.file_id
  WHERE file_record.submission_id=p_submission_id AND file_record.deleted_at IS NULL;

  IF v_file_count=0 OR v_source_pages IS NULL OR v_source_pages<=0
     OR v_analyzed_file_count<>v_file_count OR v_page_count<>v_source_pages
     OR v_invalid_pages<>0 OR v_printable_pages+v_blank_pages<>v_source_pages THEN
    RETURN QUERY SELECT v_source_pages,NULL::integer,NULL::integer;
    RETURN;
  END IF;

  RETURN QUERY SELECT v_source_pages,v_printable_pages,v_blank_pages;
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_bw_submission_production_counts(uuid)
FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.enforce_bw_printable_output()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_submission_id uuid;
  v_service_code text;
  v_request_claims text;
  v_source_pages integer;
  v_printable_pages integer;
  v_blank_pages integer;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN
    IF NEW.service_code<>'bw_print' OR NEW.status<>'payment_pending' THEN RETURN NEW; END IF;
    v_submission_id:=NEW.id;
    v_service_code:=NEW.service_code;
  ELSIF TG_TABLE_NAME='payments' THEN
    v_request_claims:=pg_catalog.current_setting('request.jwt.claims',true);
    IF v_request_claims IS NULL OR pg_catalog.btrim(v_request_claims)='' THEN RETURN NEW; END IF;
    v_submission_id:=NEW.submission_id;
    SELECT service_code INTO v_service_code FROM public.order_submissions WHERE id=v_submission_id;
  ELSIF TG_TABLE_NAME='orders' THEN
    v_request_claims:=pg_catalog.current_setting('request.jwt.claims',true);
    IF v_request_claims IS NULL OR pg_catalog.btrim(v_request_claims)='' THEN RETURN NEW; END IF;
    v_submission_id:=NEW.submission_id;
    v_service_code:=NEW.service_code;
  ELSE
    RAISE EXCEPTION 'SwiftPress B&W printable-output guard is misconfigured' USING ERRCODE='55000';
  END IF;

  IF v_service_code<>'bw_print' THEN RETURN NEW; END IF;

  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages
  INTO v_source_pages,v_printable_pages,v_blank_pages
  FROM public.swiftpress_bw_submission_production_counts(v_submission_id) AS counts;

  IF v_printable_pages IS NULL THEN
    RAISE EXCEPTION 'SwiftPress B&W production analysis is unavailable' USING ERRCODE='55000';
  END IF;
  IF v_printable_pages=0 THEN
    RAISE EXCEPTION 'SwiftPress B&W submission has no printable content' USING ERRCODE='55000';
  END IF;

  IF TG_TABLE_NAME='order_submissions' THEN
    NEW.calculation_snapshot:=NEW.calculation_snapshot||pg_catalog.jsonb_build_object(
      'source_pages_per_copy',v_source_pages,
      'printable_pages_per_copy',v_printable_pages,
      'blank_pages_skipped_per_copy',v_blank_pages
    );
  ELSIF TG_TABLE_NAME='orders' THEN
    IF NEW.total_pages IS DISTINCT FROM v_source_pages THEN
      RAISE EXCEPTION 'SwiftPress B&W source page snapshot is inconsistent' USING ERRCODE='55000';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_bw_lamination_printable_target()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_service_code text;
BEGIN
  -- Keep owner-run migration fixtures and historical data construction possible.
  -- Every application request supplies JWT claims and remains fail-closed below.
  IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF;
  SELECT service_code INTO v_service_code
  FROM public.order_submissions WHERE id=NEW.submission_id;
  IF v_service_code<>'bw_print' OR NEW.finishing_code<>'lamination' THEN RETURN NEW; END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.file_id=file_record.id
     AND analysis_record.service_code='bw_print'
     AND analysis_record.status='completed'
    JOIN public.file_page_analyses AS page_record
      ON page_record.file_analysis_id=analysis_record.id
     AND page_record.page_number=NEW.target_page_number
    WHERE file_record.id=NEW.target_file_id
      AND file_record.submission_id=NEW.submission_id
      AND file_record.deleted_at IS NULL
      AND pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')='boolean'
      AND page_record.analysis_payload->>'is_blank'='false'
  ) THEN
    RAISE EXCEPTION 'SwiftPress B&W Lamination targets must be printable pages' USING ERRCODE='22023';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_order_duration_seconds(p_order_id uuid)
RETURNS integer LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_setup integer;
  v_unit integer;
  v_finishing integer:=0;
  v_source_pages integer;
  v_production_pages integer;
BEGIN
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
  IF NOT FOUND OR v_order.queue_lane<>'standard' THEN RETURN NULL; END IF;
  IF v_order.service_code='bw_print' THEN
    SELECT counts.source_pages,counts.printable_pages
    INTO v_source_pages,v_production_pages
    FROM public.swiftpress_bw_submission_production_counts(v_order.submission_id) AS counts;
    IF v_production_pages IS NULL OR v_production_pages<=0
       OR v_source_pages IS DISTINCT FROM v_order.total_pages THEN RETURN NULL; END IF;
  ELSE
    v_production_pages:=v_order.total_pages;
  END IF;
  SELECT maximum_duration_seconds INTO v_setup FROM public.etc_baselines WHERE is_active AND baseline_type='service_setup'
    AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis='per_order'
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;
  SELECT maximum_duration_seconds INTO v_unit FROM public.etc_baselines WHERE is_active AND baseline_type='service_per_page'
    AND service_code=v_order.service_code AND queue_lane='standard' AND calculation_mode='queue_based' AND calculation_basis IN ('per_page','per_piece')
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1;
  IF v_setup IS NULL OR v_unit IS NULL OR v_production_pages IS NULL THEN RETURN NULL; END IF;
  SELECT COALESCE(pg_catalog.sum(CASE baseline_record.calculation_basis
    WHEN 'per_order' THEN baseline_record.maximum_duration_seconds
    WHEN 'per_selected_piece' THEN baseline_record.maximum_duration_seconds*CASE
      WHEN v_order.service_code='bw_print' AND finishing_record.finishing_code='lamination' THEN
        CASE WHEN EXISTS(
          SELECT 1 FROM public.order_files AS file_record
          JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
          JOIN public.file_page_analyses AS page_record ON page_record.file_analysis_id=analysis_record.id
            AND page_record.page_number=finishing_record.target_page_number
          WHERE file_record.id=finishing_record.target_file_id AND file_record.submission_id=v_order.submission_id
            AND page_record.analysis_payload->>'is_blank'='false'
        ) THEN finishing_record.quantity ELSE 0 END
      ELSE finishing_record.quantity END
    ELSE 0 END),0)::integer
  INTO v_finishing FROM public.submission_finishing_items AS finishing_record
  JOIN LATERAL(SELECT * FROM public.etc_baselines WHERE is_active AND baseline_type='finishing'
    AND finishing_code=finishing_record.finishing_code AND queue_lane='standard' AND calculation_mode='queue_based'
    AND (branch_id=v_order.branch_id OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1) AS baseline_record ON true
  WHERE finishing_record.submission_id=v_order.submission_id;
  RETURN v_setup+(v_unit*v_production_pages*v_order.quantity)+v_finishing;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_branch_bw_print_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_branch_id uuid; v_result jsonb;
BEGIN
  v_branch_id:=public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'SwiftPress operations require an assigned Branch Admin' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',order_record.id,'order_reference',order_record.order_reference,
    'customer_name',order_record.customer_display_name_snapshot,'status',order_record.status,'quantity',order_record.quantity,
    'total_pages',order_record.total_pages,'printable_pages',CASE WHEN counts.source_pages=order_record.total_pages THEN counts.printable_pages ELSE NULL END,
    'blank_pages',CASE WHEN counts.source_pages=order_record.total_pages THEN counts.blank_pages ELSE NULL END,
    'paper_size',order_record.paper_size,'position',queue_record.position,
    'earliest_ready_at',estimate_record.earliest_ready_at) ORDER BY CASE order_record.status WHEN 'processing' THEN 0 ELSE 1 END,queue_record.position NULLS FIRST),'[]'::jsonb)
  INTO v_result FROM public.orders AS order_record
  LEFT JOIN public.queue_entries AS queue_record ON queue_record.order_id=order_record.id AND queue_record.removed_at IS NULL
  LEFT JOIN public.order_estimates AS estimate_record ON estimate_record.order_id=order_record.id
  LEFT JOIN LATERAL public.swiftpress_bw_submission_production_counts(order_record.submission_id) AS counts ON true
  WHERE order_record.branch_id=v_branch_id AND order_record.service_code='bw_print' AND order_record.queue_lane='standard'
    AND order_record.status IN ('confirmed','processing','ready_for_claiming');
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.release_bw_print_order(p_order_id uuid,p_token text,p_verification_method public.verification_method)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE; v_token public.claim_tokens%ROWTYPE; v_release_id bigint; v_rule record;
  v_required numeric(14,4); v_before numeric(14,4); v_after numeric(14,4); v_now timestamptz:=pg_catalog.clock_timestamp();
  v_has_paper boolean:=false; v_has_toner boolean:=false; v_has_finishing boolean:=false;
  v_source_pages integer; v_printable_pages integer; v_blank_pages integer;
BEGIN
  IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' OR p_verification_method IS NULL THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN RAISE EXCEPTION 'SwiftPress release is unavailable for this branch' USING ERRCODE='42501'; END IF;
  IF v_order.status<>'ready_for_claiming' OR v_order.service_code<>'bw_print' OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=p_order_id AND status='successful') THEN RAISE EXCEPTION 'SwiftPress B&W order is not ready for release' USING ERRCODE='55000'; END IF;
  SELECT counts.source_pages,counts.printable_pages,counts.blank_pages
  INTO v_source_pages,v_printable_pages,v_blank_pages
  FROM public.swiftpress_bw_submission_production_counts(v_order.submission_id) AS counts;
  IF v_printable_pages IS NULL OR v_printable_pages<=0 OR v_source_pages IS DISTINCT FROM v_order.total_pages THEN
    RAISE EXCEPTION 'SwiftPress B&W production analysis is unavailable' USING ERRCODE='55000';
  END IF;
  SELECT * INTO v_token FROM public.claim_tokens WHERE order_id=p_order_id AND status='active' FOR UPDATE;
  IF NOT FOUND OR extensions.crypt(p_token,v_token.token_hash)<>v_token.token_hash THEN RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='28000'; END IF;
  INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint,metadata,occurred_at)
  VALUES(p_order_id,v_order.branch_id,'order_released',p_verification_method,public.current_profile_id(),v_order.order_reference,v_order.customer_display_name_snapshot,v_order.order_type,v_token.token_fingerprint,
    pg_catalog.jsonb_build_object('service_code','bw_print','source_pages',v_source_pages,'printable_pages',v_printable_pages,'blank_pages_skipped',v_blank_pages),v_now) RETURNING id INTO v_release_id;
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
      JOIN public.order_files AS file_record ON file_record.id=analysis_record.file_id
      WHERE file_record.order_id=p_order_id AND page_record.analysis_payload->>'is_blank'='false';
    ELSIF v_rule.finishing_code='staple' THEN v_has_finishing:=true; v_required:=v_order.quantity*v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code='lamination' THEN
      v_has_finishing:=true;
      SELECT pg_catalog.sum(finishing_record.quantity)*v_rule.quantity_per_unit INTO v_required
      FROM public.submission_finishing_items AS finishing_record
      JOIN public.order_files AS file_record ON file_record.id=finishing_record.target_file_id AND file_record.submission_id=v_order.submission_id
      JOIN public.file_analyses AS analysis_record ON analysis_record.file_id=file_record.id AND analysis_record.service_code='bw_print'
      JOIN public.file_page_analyses AS page_record ON page_record.file_analysis_id=analysis_record.id AND page_record.page_number=finishing_record.target_page_number
      WHERE finishing_record.submission_id=v_order.submission_id AND finishing_record.finishing_code='lamination'
        AND page_record.analysis_payload->>'is_blank'='false';
      v_required:=COALESCE(v_required,0);
    ELSIF v_rule.consumption_basis='per_printed_page' THEN v_has_paper:=true; v_required:=v_printable_pages*v_order.quantity*v_rule.quantity_per_unit;
    ELSE RAISE EXCEPTION 'SwiftPress B&W inventory rule is unsupported' USING ERRCODE='55000'; END IF;
    IF v_required IS NULL OR v_required<0 THEN RAISE EXCEPTION 'SwiftPress B&W inventory requirement is invalid' USING ERRCODE='55000'; END IF;
    IF v_required=0 THEN CONTINUE; END IF;
    SELECT quantity_on_hand INTO v_before FROM public.branch_inventory WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id FOR UPDATE;
    IF NOT FOUND OR v_before<v_required THEN RAISE EXCEPTION 'Insufficient SwiftPress inventory for %',v_rule.code USING ERRCODE='23514'; END IF;
    v_after:=v_before-v_required; UPDATE public.branch_inventory SET quantity_on_hand=v_after WHERE branch_id=v_order.branch_id AND inventory_item_id=v_rule.inventory_item_id;
    INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
    VALUES(v_order.branch_id,v_rule.inventory_item_id,p_order_id,v_release_id,'automatic_deduction',-v_required,v_before,v_after,public.current_profile_id(),'release:'||p_order_id::text||':inventory:'||v_rule.inventory_item_id::text,'B&W Print order release',
      pg_catalog.jsonb_build_object('usage_rule_id',v_rule.id,'is_provisional',v_rule.is_provisional,'source_pages',v_source_pages,'printable_pages',v_printable_pages,'blank_pages_skipped',v_blank_pages));
  END LOOP;
  IF NOT v_has_paper OR NOT v_has_toner OR (
    EXISTS(SELECT 1 FROM public.submission_finishing_items WHERE submission_id=v_order.submission_id AND finishing_code IN('staple','lamination'))
    AND NOT v_has_finishing
  ) THEN RAISE EXCEPTION 'SwiftPress B&W inventory configuration is unavailable' USING ERRCODE='55000'; END IF;
  UPDATE public.orders SET status='completed',completed_at=v_now WHERE id=p_order_id;
  UPDATE public.claim_tokens SET status='invalidated',encrypted_token=NULL,invalidated_at=v_now,invalidation_reason='order_completed',invalidated_by=public.current_profile_id() WHERE id=v_token.id AND status='active';
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES(p_order_id,'ready_for_claiming','completed','admin',public.current_profile_id(),'Order securely released',v_now);
  UPDATE public.order_files SET retention_delete_at=v_now+pg_catalog.make_interval(days=>30) WHERE order_id=p_order_id AND deleted_at IS NULL;
  INSERT INTO public.notifications(customer_id,order_id,type,title,body,data) VALUES(v_order.customer_id,p_order_id,'completed','Order claimed','Your B&W Print order was released successfully.',pg_catalog.jsonb_build_object('order_reference',v_order.order_reference));
  RETURN pg_catalog.jsonb_build_object('order_id',p_order_id,'status','completed','release_record_id',v_release_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_bw_printable_output(),public.enforce_bw_lamination_printable_target()
FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.enforce_bw_printable_output(),public.enforce_bw_lamination_printable_target()
TO postgres;

RESET ROLE;

DROP POLICY IF EXISTS order_submissions_bw_registered_order_owner_operations_select
ON public.order_submissions;
CREATE POLICY order_submissions_bw_registered_order_owner_operations_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (
  service_code='bw_print'
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.submission_id=order_submissions.id
      AND order_record.service_code='bw_print'
      AND public.can_access_branch(order_record.branch_id)
  )
);

DROP TRIGGER IF EXISTS enforce_bw_printable_output_on_submission ON public.order_submissions;
CREATE TRIGGER enforce_bw_printable_output_on_submission
BEFORE UPDATE OF status ON public.order_submissions
FOR EACH ROW WHEN (NEW.service_code='bw_print' AND NEW.status='payment_pending')
EXECUTE FUNCTION public.enforce_bw_printable_output();

DROP TRIGGER IF EXISTS enforce_bw_printable_output_on_payment ON public.payments;
CREATE TRIGGER enforce_bw_printable_output_on_payment
BEFORE INSERT ON public.payments
FOR EACH ROW EXECUTE FUNCTION public.enforce_bw_printable_output();

DROP TRIGGER IF EXISTS enforce_bw_printable_output_on_order ON public.orders;
CREATE TRIGGER enforce_bw_printable_output_on_order
BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.enforce_bw_printable_output();

DROP TRIGGER IF EXISTS enforce_bw_lamination_printable_target ON public.submission_finishing_items;
CREATE TRIGGER enforce_bw_lamination_printable_target
BEFORE INSERT OR UPDATE OF target_file_id,target_page_number,finishing_code
ON public.submission_finishing_items
FOR EACH ROW EXECUTE FUNCTION public.enforce_bw_lamination_printable_target();

SET ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.enforce_bw_printable_output(),public.enforce_bw_lamination_printable_target()
FROM postgres;
RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
