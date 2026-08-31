BEGIN;

GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;

GRANT swiftpress_file_analysis_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;

GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_file_analysis_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_colored_release_inventory_metrics(
  p_submission_id uuid
)
RETURNS TABLE(
  source_pages integer,
  printable_pages integer,
  blank_pages integer,
  monochrome_pages integer,
  color_pages integer,
  scanned_pages integer,
  black_coverage_sum numeric,
  colored_coverage_sum numeric
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  WITH files AS (
    SELECT
      pg_catalog.count(*)::integer AS file_count,
      pg_catalog.sum(file_record.page_count)::integer AS source_count
    FROM public.order_files AS file_record
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
  ),
  pages AS (
    SELECT
      pg_catalog.count(*)::integer AS page_count,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification' <> 'BLANK'
      )::integer AS printable_count,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification' = 'BLANK'
      )::integer AS blank_count,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification' = 'MONOCHROME'
      )::integer AS monochrome_count,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification'
          IN ('SCANNED', 'ACTUAL_COLOR')
      )::integer AS color_count,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification' = 'SCANNED'
      )::integer AS scanned_count,
      pg_catalog.sum(page_record.black_coverage_pct) FILTER (
        WHERE page_record.analysis_payload->>'page_classification'
          IN ('MONOCHROME', 'SCANNED')
      ) AS black_sum,
      pg_catalog.sum(page_record.colored_coverage_pct) FILTER (
        WHERE page_record.analysis_payload->>'page_classification'
          IN ('SCANNED', 'ACTUAL_COLOR')
      ) AS colored_sum,
      pg_catalog.count(*) FILTER (
        WHERE page_record.analysis_payload->>'page_classification'
            NOT IN ('BLANK', 'SCANNED', 'MONOCHROME', 'ACTUAL_COLOR')
          OR pg_catalog.jsonb_typeof(page_record.analysis_payload->'is_blank')
            IS DISTINCT FROM 'boolean'
          OR (page_record.analysis_payload->>'page_classification' = 'BLANK')
            IS DISTINCT FROM (page_record.analysis_payload->>'is_blank' = 'true')
          OR page_record.analysis_payload->>'pricing_family' IS DISTINCT FROM
            CASE page_record.analysis_payload->>'page_classification'
              WHEN 'BLANK' THEN 'blank'
              WHEN 'SCANNED' THEN 'scanned'
              WHEN 'MONOCHROME' THEN 'bw'
              ELSE 'colored'
            END
          OR page_record.black_coverage_pct IS NULL
          OR page_record.colored_coverage_pct IS NULL
      )::integer AS invalid_count
    FROM public.file_page_analyses AS page_record
    JOIN public.file_analyses AS analysis_record
      ON analysis_record.id = page_record.file_analysis_id
      AND analysis_record.service_code = 'colored_print'
      AND analysis_record.status = 'completed'
    JOIN public.order_files AS file_record
      ON file_record.id = analysis_record.file_id
    WHERE file_record.submission_id = p_submission_id
      AND file_record.deleted_at IS NULL
  )
  SELECT
    files.source_count,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN pages.printable_count END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN pages.blank_count END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN pages.monochrome_count END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN pages.color_count END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN pages.scanned_count END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN COALESCE(pages.black_sum, 0) END,
    CASE WHEN files.file_count > 0
      AND pages.page_count = files.source_count
      AND pages.invalid_count = 0
      THEN COALESCE(pages.colored_sum, 0) END
  FROM files, pages;
$function$;

REVOKE ALL
ON FUNCTION public.swiftpress_colored_release_inventory_metrics(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.swiftpress_colored_release_inventory_metrics(uuid)
TO swiftpress_registered_order_owner;

COMMENT ON FUNCTION public.swiftpress_colored_release_inventory_metrics(uuid) IS
  'Internal release-only resolver that validates Colored production rows and returns physical inventory metrics through the isolated file-analysis owner.';

RESET ROLE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.release_colored_print_order(
  p_order_id uuid,
  p_token text,
  p_verification_method public.verification_method
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token public.claim_tokens%ROWTYPE;
  v_release_id bigint;
  v_rule record;
  v_required numeric(14,4);
  v_before numeric(14,4);
  v_after numeric(14,4);
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_source integer;
  v_printable integer;
  v_blank integer;
  v_mono integer;
  v_color integer;
  v_scanned integer;
  v_black_coverage_sum numeric;
  v_colored_coverage_sum numeric;
  v_has_paper boolean := false;
  v_has_black boolean := false;
  v_has_color boolean := false;
  v_has_finishing boolean := false;
  v_paper_code text;
  v_stock_code text;
BEGIN
  IF p_token IS NULL
    OR p_token !~ '^[0-9]{6,8}$'
    OR p_verification_method IS NULL
  THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
  INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;

  IF NOT FOUND OR NOT public.is_branch_admin_for(v_order.branch_id) THEN
    RAISE EXCEPTION 'SwiftPress release is unavailable for this branch'
      USING ERRCODE = '42501';
  END IF;

  IF v_order.status = 'completed'
    AND v_order.service_code = 'colored_print'
    AND EXISTS (
      SELECT 1
      FROM public.release_records
      WHERE order_id = p_order_id
        AND action_type = 'order_released'
    )
  THEN
    RETURN pg_catalog.jsonb_build_object(
      'order_id', p_order_id,
      'status', 'completed',
      'already_released', true
    );
  END IF;

  IF v_order.status <> 'ready_for_claiming'
    OR v_order.service_code <> 'colored_print'
    OR NOT EXISTS (
      SELECT 1
      FROM public.payments
      WHERE order_id = p_order_id
        AND status = 'successful'
    )
  THEN
    RAISE EXCEPTION 'SwiftPress Colored order is not ready for release'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    metrics.source_pages,
    metrics.printable_pages,
    metrics.blank_pages,
    metrics.monochrome_pages,
    metrics.color_pages,
    metrics.scanned_pages,
    metrics.black_coverage_sum,
    metrics.colored_coverage_sum
  INTO
    v_source,
    v_printable,
    v_blank,
    v_mono,
    v_color,
    v_scanned,
    v_black_coverage_sum,
    v_colored_coverage_sum
  FROM public.swiftpress_colored_release_inventory_metrics(
    v_order.submission_id
  ) AS metrics;

  IF v_printable IS NULL
    OR v_printable <= 0
    OR v_source IS DISTINCT FROM v_order.total_pages
  THEN
    RAISE EXCEPTION 'SwiftPress Colored production analysis is unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_stock_code := v_order.pricing_snapshot->>'paper_stock';
  v_paper_code := CASE
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'short'
      THEN 'short_bond_paper'
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'a4'
      THEN 'a4_bond_paper'
    WHEN v_stock_code IS NULL AND v_order.paper_size = 'long'
      THEN 'long_bond_paper'
    WHEN v_stock_code = 'c2s_glossy_120' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_glossy_120_paper'
    WHEN v_stock_code = 'c2s_glossy_120' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_glossy_120_paper'
    WHEN v_stock_code = 'c2s_glossy_150' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_glossy_150_paper'
    WHEN v_stock_code = 'c2s_glossy_150' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_glossy_150_paper'
    WHEN v_stock_code = 'c2s_matte_150' AND v_order.paper_size = 'a4'
      THEN 'a4_c2s_matte_150_paper'
    WHEN v_stock_code = 'c2s_matte_150' AND v_order.paper_size = 'a5'
      THEN 'a5_c2s_matte_150_paper'
    ELSE NULL
  END;

  IF v_paper_code IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored paper stock snapshot is invalid'
      USING ERRCODE = '55000';
  END IF;

  SELECT *
  INTO v_token
  FROM public.claim_tokens
  WHERE order_id = p_order_id
    AND status = 'active'
  FOR UPDATE;

  IF NOT FOUND
    OR extensions.crypt(p_token, v_token.token_hash) <> v_token.token_hash
  THEN
    RAISE EXCEPTION 'SwiftPress claim credential is invalid'
      USING ERRCODE = '28000';
  END IF;

  INSERT INTO public.release_records(
    order_id,
    branch_id,
    action_type,
    verification_method,
    performed_by,
    order_reference_snapshot,
    customer_display_name_snapshot,
    order_type_snapshot,
    token_fingerprint,
    metadata,
    occurred_at
  )
  VALUES (
    p_order_id,
    v_order.branch_id,
    'order_released',
    p_verification_method,
    public.current_profile_id(),
    v_order.order_reference,
    v_order.customer_display_name_snapshot,
    v_order.order_type,
    v_token.token_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', 'colored_print',
      'source_pages', v_source,
      'printable_pages', v_printable,
      'blank_pages_skipped', v_blank,
      'monochrome_pages', v_mono,
      'scanned_pages', v_scanned,
      'actual_color_pages', v_color - v_scanned,
      'paper_stock', v_stock_code,
      'paper_inventory_code', v_paper_code
    ),
    v_now
  )
  RETURNING id INTO v_release_id;

  FOR v_rule IN
    SELECT rule.*, item.code, item.category
    FROM public.inventory_usage_rules AS rule
    JOIN public.inventory_items AS item
      ON item.id = rule.inventory_item_id
    WHERE rule.service_code = 'colored_print'
      AND rule.is_active
      AND item.is_active
      AND (item.category <> 'paper' OR item.code = v_paper_code)
      AND (rule.paper_size IS NULL OR rule.paper_size = v_order.paper_size)
      AND (
        rule.finishing_code IS NULL
        OR EXISTS (
          SELECT 1
          FROM public.submission_finishing_items
          WHERE submission_id = v_order.submission_id
            AND finishing_code = rule.finishing_code
        )
      )
    ORDER BY rule.inventory_item_id
  LOOP
    IF v_rule.code = 'black_toner_yield' THEN
      v_has_black := true;
      v_required := pg_catalog.round(
        COALESCE(v_black_coverage_sum, 0) / 5.0 * v_order.quantity,
        4
      );
    ELSIF v_rule.code = 'colored_toner_yield' THEN
      v_has_color := true;
      v_required := pg_catalog.round(
        COALESCE(v_colored_coverage_sum, 0) / 5.0 * v_order.quantity,
        4
      );
    ELSIF v_rule.finishing_code = 'staple' THEN
      v_has_finishing := true;
      v_required := v_order.quantity * v_rule.quantity_per_unit;
    ELSIF v_rule.finishing_code = 'lamination' THEN
      v_has_finishing := true;
      SELECT COALESCE(pg_catalog.sum(quantity), 0) * v_rule.quantity_per_unit
      INTO v_required
      FROM public.submission_finishing_items
      WHERE submission_id = v_order.submission_id
        AND finishing_code = 'lamination';
    ELSIF v_rule.consumption_basis = 'per_printed_page'
      AND v_rule.code = v_paper_code
    THEN
      v_has_paper := true;
      v_required := v_printable
        * v_order.quantity
        * v_rule.quantity_per_unit;
    ELSE
      RAISE EXCEPTION 'SwiftPress Colored inventory rule is unsupported'
        USING ERRCODE = '55000';
    END IF;

    IF v_required IS NULL OR v_required < 0 THEN
      RAISE EXCEPTION 'SwiftPress Colored inventory requirement is invalid'
        USING ERRCODE = '55000';
    END IF;

    IF v_required = 0 THEN
      CONTINUE;
    END IF;

    SELECT quantity_on_hand
    INTO v_before
    FROM public.branch_inventory
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id
    FOR UPDATE;

    IF NOT FOUND OR v_before < v_required THEN
      RAISE EXCEPTION 'Insufficient SwiftPress inventory for %', v_rule.code
        USING ERRCODE = '23514';
    END IF;

    v_after := v_before - v_required;

    UPDATE public.branch_inventory
    SET quantity_on_hand = v_after
    WHERE branch_id = v_order.branch_id
      AND inventory_item_id = v_rule.inventory_item_id;

    INSERT INTO public.inventory_transactions(
      branch_id,
      inventory_item_id,
      order_id,
      release_record_id,
      transaction_type,
      quantity_delta,
      quantity_before,
      quantity_after,
      performed_by,
      idempotency_key,
      reason,
      metadata
    )
    VALUES (
      v_order.branch_id,
      v_rule.inventory_item_id,
      p_order_id,
      v_release_id,
      'automatic_deduction',
      -v_required,
      v_before,
      v_after,
      public.current_profile_id(),
      'release:' || p_order_id::text || ':inventory:'
        || v_rule.inventory_item_id::text,
      'Colored Print order release',
      pg_catalog.jsonb_build_object(
        'usage_rule_id', v_rule.id,
        'is_provisional', v_rule.is_provisional,
        'source_pages', v_source,
        'printable_pages', v_printable,
        'blank_pages_skipped', v_blank,
        'paper_stock', v_stock_code
      )
    );
  END LOOP;

  IF NOT v_has_paper
    OR NOT v_has_black
    OR NOT v_has_color
    OR (
      EXISTS (
        SELECT 1
        FROM public.submission_finishing_items
        WHERE submission_id = v_order.submission_id
          AND finishing_code IN ('staple', 'lamination')
      )
      AND NOT v_has_finishing
    )
  THEN
    RAISE EXCEPTION 'SwiftPress Colored inventory configuration is unavailable'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.orders
  SET status = 'completed', completed_at = v_now
  WHERE id = p_order_id;

  UPDATE public.claim_tokens
  SET
    status = 'invalidated',
    encrypted_token = NULL,
    invalidated_at = v_now,
    invalidation_reason = 'order_completed',
    invalidated_by = public.current_profile_id()
  WHERE id = v_token.id
    AND status = 'active';

  INSERT INTO public.order_status_history(
    order_id,
    from_status,
    to_status,
    actor_type,
    changed_by,
    reason,
    changed_at
  )
  VALUES (
    p_order_id,
    'ready_for_claiming',
    'completed',
    'admin',
    public.current_profile_id(),
    'Order securely released',
    v_now
  );

  UPDATE public.order_files
  SET retention_delete_at = v_now + pg_catalog.make_interval(days => 30)
  WHERE order_id = p_order_id
    AND deleted_at IS NULL;

  INSERT INTO public.notifications(
    customer_id,
    order_id,
    type,
    title,
    body,
    data
  )
  VALUES (
    v_order.customer_id,
    p_order_id,
    'completed',
    'Order claimed',
    'Your Colored Print order was released successfully.',
    pg_catalog.jsonb_build_object(
      'order_reference', v_order.order_reference
    )
  );

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'completed',
    'release_record_id', v_release_id,
    'already_released', false
  );
END;
$function$;

REVOKE ALL
ON FUNCTION public.release_colored_print_order(
  uuid,
  text,
  public.verification_method
)
FROM PUBLIC, anon, service_role;

GRANT EXECUTE
ON FUNCTION public.release_colored_print_order(
  uuid,
  text,
  public.verification_method
)
TO authenticated;

RESET ROLE;

REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE swiftpress_file_analysis_owner FROM postgres;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;

COMMIT;
