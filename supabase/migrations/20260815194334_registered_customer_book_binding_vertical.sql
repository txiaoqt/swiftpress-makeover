BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-Customer Book Binding commercial boundary.
--
-- Establishes the canonical provisional Book Binding rates and
-- protected, database-authoritative cost/preview/Proceed flow.
-- ============================================================

-- Canonical provisional rates from System Specification 14.3.
INSERT INTO public.book_binding_rates (
  paper_size,
  base_page_limit,
  base_amount,
  additional_block_pages,
  additional_block_amount,
  partial_block_policy,
  title_line_threshold,
  name_count_threshold,
  cover_surcharge_amount,
  is_provisional
)
VALUES
  ('short', 200, 350.00, 50, 50.00, 'started_block', 2, 5, 20.00, true),
  ('long',  200, 400.00, 50, 50.00, 'started_block', 2, 5, 20.00, true),
  ('a4',    200, 400.00, 50, 50.00, 'started_block', 2, 5, 20.00, true)
ON CONFLICT DO NOTHING;

GRANT USAGE ON SCHEMA public TO swiftpress_function_owner;

GRANT USAGE ON TYPE
  public.user_role,
  public.order_type,
  public.submission_status,
  public.file_validation_status,
  public.analysis_status,
  public.paper_size,
  public.cost_item_type,
  public.book_binding_block_policy
TO swiftpress_function_owner;

GRANT SELECT (id, name, address, is_active)
ON public.branches TO swiftpress_function_owner;

GRANT SELECT (
  code, display_name, is_active, allows_registered_orders,
  requires_afa, maximum_files, queue_lane, estimate_mode
)
ON public.services TO swiftpress_function_owner;

GRANT SELECT (
  id, paper_size, base_page_limit, base_amount,
  additional_block_pages, additional_block_amount,
  partial_block_policy, title_line_threshold,
  name_count_threshold, cover_surcharge_amount,
  is_active, is_provisional, created_at, updated_at
)
ON public.book_binding_rates TO swiftpress_function_owner;

GRANT SELECT (
  id, branch_id, customer_id, guest_session_id, service_code,
  order_type, status, paper_size, book_title_line_count,
  book_name_count, quantity, total_pages, subtotal_amount,
  finishing_amount, addon_amount, total_amount,
  calculation_snapshot, uses_provisional_configuration,
  branch_locked_at, configuration_locked_at, expires_at, created_at, updated_at
), UPDATE (
  status, total_pages, subtotal_amount, finishing_amount,
  addon_amount, total_amount, calculation_snapshot,
  uses_provisional_configuration, configuration_locked_at
)
ON public.order_submissions TO swiftpress_function_owner;

GRANT SELECT (
  id, submission_id, order_id, file_sequence, storage_scope,
  original_file_name, mime_type, extension, size_bytes,
  sha256_hex, preview_bucket, preview_object_path, page_count,
  validation_status, validation_message, deleted_at, created_at
)
ON public.order_files TO swiftpress_function_owner;

GRANT SELECT (
  id, file_id, service_code, status, engine_version,
  total_pages, summary, completed_at
)
ON public.file_analyses TO swiftpress_function_owner;

GRANT SELECT, INSERT, DELETE
ON public.submission_cost_items TO swiftpress_function_owner;

GRANT USAGE, SELECT
ON SEQUENCE public.submission_cost_items_id_seq
TO swiftpress_function_owner;

ALTER TABLE public.submission_cost_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY submission_cost_items_commercial_owner_select
ON public.submission_cost_items
FOR SELECT TO swiftpress_function_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_cost_items.submission_id
      AND submission_record.order_type = 'registered'
      AND submission_record.customer_id = public.current_profile_id()
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY submission_cost_items_commercial_owner_insert
ON public.submission_cost_items
FOR INSERT TO swiftpress_function_owner
WITH CHECK (
  service_code = 'book_binding'
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_cost_items.submission_id
      AND submission_record.order_type = 'registered'
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'book_binding'
      AND submission_record.status = 'draft'
      AND submission_record.branch_locked_at IS NOT NULL
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY submission_cost_items_commercial_owner_delete
ON public.submission_cost_items
FOR DELETE TO swiftpress_function_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_cost_items.submission_id
      AND submission_record.order_type = 'registered'
      AND submission_record.customer_id = public.current_profile_id()
      AND submission_record.service_code = 'book_binding'
      AND submission_record.status = 'draft'
      AND submission_record.configuration_locked_at IS NULL
      AND public.current_user_role() = 'customer'
  )
);

CREATE POLICY order_submissions_commercial_owner_update
ON public.order_submissions
FOR UPDATE TO swiftpress_function_owner
USING (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
  AND status = 'draft'
  AND branch_locked_at IS NOT NULL
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() = 'customer'
  AND customer_id = public.current_profile_id()
  AND order_type = 'registered'
  AND guest_session_id IS NULL
  AND service_code = 'book_binding'
  AND branch_locked_at IS NOT NULL
  AND (
    (status = 'draft' AND configuration_locked_at IS NULL)
    OR
    (status = 'payment_pending' AND configuration_locked_at IS NOT NULL)
  )
);

CREATE FUNCTION public.calculate_registered_customer_book_binding_cost(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_submission public.order_submissions%ROWTYPE;
  v_rate public.book_binding_rates%ROWTYPE;
  v_file_count integer;
  v_total_pages integer;
  v_additional_pages integer;
  v_additional_blocks integer;
  v_cover_surcharge_applies boolean;
  v_subtotal numeric(12,2);
  v_files_snapshot jsonb;
  v_cost_snapshot jsonb;
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress costing requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT submission_record.*
  INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.guest_session_id IS NULL
    AND submission_record.order_type = 'registered'
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is not eligible for costing'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.paper_size IS NULL OR v_submission.quantity <= 0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is incomplete'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_submission.branch_id
    AND branch_record.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress selected branch is unavailable'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.services AS service_record
  WHERE service_record.code = 'book_binding'
    AND service_record.is_active = true
    AND service_record.allows_registered_orders = true
    AND service_record.requires_afa = true
    AND service_record.queue_lane = 'standard'
    AND service_record.estimate_mode = 'queue_based';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding service is unavailable or inconsistent'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    pg_catalog.count(*)::integer,
    pg_catalog.sum(file_record.page_count)::integer,
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'file_id', file_record.id,
        'file_sequence', file_record.file_sequence,
        'original_file_name', file_record.original_file_name,
        'mime_type', file_record.mime_type,
        'sha256_hex', file_record.sha256_hex,
        'page_count', file_record.page_count,
        'analysis_id', analysis_record.id,
        'analysis_engine_version', analysis_record.engine_version,
        'analysis_completed_at', analysis_record.completed_at
      )
      ORDER BY file_record.file_sequence
    )
  INTO v_file_count, v_total_pages, v_files_snapshot
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id = file_record.id
   AND analysis_record.service_code = 'book_binding'
   AND analysis_record.status = 'completed'
   AND analysis_record.total_pages = file_record.page_count
   AND analysis_record.engine_version IS NOT NULL
   AND analysis_record.completed_at IS NOT NULL
  WHERE file_record.submission_id = p_submission_id
    AND file_record.order_id IS NULL
    AND file_record.storage_scope = 'registered'
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status = 'valid'
    AND file_record.page_count IS NOT NULL
    AND file_record.sha256_hex IS NOT NULL;

  IF v_file_count IS NULL OR v_file_count = 0 OR v_total_pages IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete'
      USING ERRCODE = '55000';
  END IF;

  IF v_file_count <> (
    SELECT pg_catalog.count(*)::integer
    FROM public.order_files AS file_record
    WHERE file_record.submission_id = p_submission_id
      AND file_record.order_id IS NULL
      AND file_record.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding file or analysis state is contradictory'
      USING ERRCODE = '55000';
  END IF;

  SELECT rate_record.*
  INTO v_rate
  FROM public.book_binding_rates AS rate_record
  WHERE rate_record.paper_size = v_submission.paper_size
    AND rate_record.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding rate is unavailable'
      USING ERRCODE = '55000';
  END IF;

  v_additional_pages := greatest(v_total_pages - v_rate.base_page_limit, 0);
  IF v_rate.partial_block_policy = 'started_block' THEN
    v_additional_blocks :=
      (v_additional_pages + v_rate.additional_block_pages - 1)
      / v_rate.additional_block_pages;
  ELSE
    v_additional_blocks := v_additional_pages / v_rate.additional_block_pages;
  END IF;

  v_cover_surcharge_applies :=
    v_submission.book_title_line_count >= v_rate.title_line_threshold
    OR v_submission.book_name_count >= v_rate.name_count_threshold;

  DELETE FROM public.submission_cost_items
  WHERE submission_id = p_submission_id;

  INSERT INTO public.submission_cost_items (
    submission_id, item_type, service_code, book_binding_rate_id,
    description, quantity, unit_amount,
    is_provisional_snapshot, metadata
  ) VALUES (
    p_submission_id, 'book_binding_base', 'book_binding', v_rate.id,
    pg_catalog.format('Book Binding base (%s, up to %s pages)',
      pg_catalog.upper(v_submission.paper_size::text), v_rate.base_page_limit),
    v_submission.quantity, v_rate.base_amount,
    v_rate.is_provisional,
    pg_catalog.jsonb_build_object(
      'paper_size', v_submission.paper_size,
      'base_page_limit', v_rate.base_page_limit,
      'copies', v_submission.quantity
    )
  );

  IF v_additional_blocks > 0 THEN
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, book_binding_rate_id,
      description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'book_binding_additional_pages', 'book_binding', v_rate.id,
      pg_catalog.format('Additional %s-page binding block', v_rate.additional_block_pages),
      v_additional_blocks * v_submission.quantity,
      v_rate.additional_block_amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'additional_pages', v_additional_pages,
        'blocks_per_copy', v_additional_blocks,
        'copies', v_submission.quantity,
        'partial_block_policy', v_rate.partial_block_policy
      )
    );
  END IF;

  IF v_cover_surcharge_applies THEN
    INSERT INTO public.submission_cost_items (
      submission_id, item_type, service_code, book_binding_rate_id,
      description, quantity, unit_amount,
      is_provisional_snapshot, metadata
    ) VALUES (
      p_submission_id, 'book_binding_cover_surcharge', 'book_binding', v_rate.id,
      'Cover title/name surcharge',
      v_submission.quantity, v_rate.cover_surcharge_amount,
      v_rate.is_provisional,
      pg_catalog.jsonb_build_object(
        'title_line_count', v_submission.book_title_line_count,
        'name_count', v_submission.book_name_count,
        'title_line_threshold', v_rate.title_line_threshold,
        'name_count_threshold', v_rate.name_count_threshold,
        'copies', v_submission.quantity,
        'applied_once_per_copy', true
      )
    );
  END IF;

  SELECT pg_catalog.sum(cost_record.line_amount)::numeric(12,2)
  INTO v_subtotal
  FROM public.submission_cost_items AS cost_record
  WHERE cost_record.submission_id = p_submission_id;

  IF v_subtotal IS NULL OR v_subtotal <= 0 THEN
    RAISE EXCEPTION 'SwiftPress Book Binding cost could not be reconciled'
      USING ERRCODE = '55000';
  END IF;

  v_cost_snapshot := pg_catalog.jsonb_build_object(
    'version', 1,
    'calculated_at', pg_catalog.clock_timestamp(),
    'service_code', 'book_binding',
    'branch_id', v_submission.branch_id,
    'paper_size', v_submission.paper_size,
    'copies', v_submission.quantity,
    'total_pages_per_copy', v_total_pages,
    'book_title_line_count', v_submission.book_title_line_count,
    'book_name_count', v_submission.book_name_count,
    'rate', pg_catalog.to_jsonb(v_rate),
    'files', v_files_snapshot,
    'subtotal_amount', v_subtotal,
    'total_amount', v_subtotal
  );

  UPDATE public.order_submissions
  SET total_pages = v_total_pages,
      subtotal_amount = v_subtotal,
      finishing_amount = 0.00,
      addon_amount = 0.00,
      total_amount = v_subtotal,
      uses_provisional_configuration = v_rate.is_provisional,
      calculation_snapshot = v_cost_snapshot
  WHERE id = p_submission_id;

  RETURN public.get_registered_customer_book_binding_cost_preview(p_submission_id);
END;
$function$;

CREATE FUNCTION public.get_registered_customer_book_binding_cost_preview(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF public.current_profile_id() IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress preview requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'submission_id', submission_record.id,
    'status', submission_record.status,
    'is_locked', submission_record.configuration_locked_at IS NOT NULL,
    'branch', pg_catalog.jsonb_build_object(
      'id', branch_record.id,
      'name', branch_record.name,
      'address', branch_record.address
    ),
    'service', pg_catalog.jsonb_build_object(
      'code', service_record.code,
      'display_name', service_record.display_name
    ),
    'paper_size', submission_record.paper_size,
    'quantity', submission_record.quantity,
    'book_title_line_count', submission_record.book_title_line_count,
    'book_name_count', submission_record.book_name_count,
    'total_pages', submission_record.total_pages,
    'uses_provisional_configuration', submission_record.uses_provisional_configuration,
    'calculation_snapshot', submission_record.calculation_snapshot,
    'files', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', file_record.id,
          'file_sequence', file_record.file_sequence,
          'original_file_name', file_record.original_file_name,
          'mime_type', file_record.mime_type,
          'page_count', file_record.page_count,
          'has_preview', file_record.preview_object_path IS NOT NULL
        ) ORDER BY file_record.file_sequence
      )
      FROM public.order_files AS file_record
      WHERE file_record.submission_id = submission_record.id
        AND file_record.deleted_at IS NULL
    ), '[]'::jsonb),
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(
        pg_catalog.jsonb_build_object(
          'id', cost_record.id,
          'item_type', cost_record.item_type,
          'description', cost_record.description,
          'quantity', cost_record.quantity,
          'unit_amount', cost_record.unit_amount,
          'line_amount', cost_record.line_amount,
          'is_provisional_snapshot', cost_record.is_provisional_snapshot,
          'metadata', cost_record.metadata
        ) ORDER BY cost_record.id
      )
      FROM public.submission_cost_items AS cost_record
      WHERE cost_record.submission_id = submission_record.id
    ), '[]'::jsonb),
    'subtotal_amount', submission_record.subtotal_amount,
    'total_amount', submission_record.total_amount
  )
  INTO v_result
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.order_type = 'registered'
    AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code = 'book_binding'
    AND submission_record.status IN ('draft', 'payment_pending')
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.total_pages IS NOT NULL
    AND submission_record.total_amount > 0
    AND pg_catalog.jsonb_typeof(submission_record.calculation_snapshot) = 'object'
    AND submission_record.calculation_snapshot <> '{}'::jsonb;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding cost preview is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.proceed_registered_customer_book_binding_submission(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_submission public.order_submissions%ROWTYPE;
  v_item_total numeric(12,2);
BEGIN
  v_customer_id := public.current_profile_id();
  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Proceed requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT submission_record.*
  INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = v_customer_id
    AND submission_record.order_type = 'registered'
    AND submission_record.guest_session_id IS NULL
    AND submission_record.service_code = 'book_binding'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission.status = 'payment_pending'
     AND v_submission.configuration_locked_at IS NOT NULL THEN
    RETURN public.get_registered_customer_book_binding_cost_preview(p_submission_id);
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

  -- Re-prove every accepted file/analysis identity against the saved
  -- calculation snapshot immediately before locking.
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
            AND (snapshot_file.value ->> 'page_count')::integer = file_record.page_count
            AND snapshot_file.value ->> 'analysis_id' = analysis_record.id::text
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

  RETURN public.get_registered_customer_book_binding_cost_preview(p_submission_id);
END;
$function$;

-- Function calls are the only customer-facing commercial authority.
REVOKE ALL ON FUNCTION
  public.calculate_registered_customer_book_binding_cost(uuid),
  public.get_registered_customer_book_binding_cost_preview(uuid),
  public.proceed_registered_customer_book_binding_submission(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.calculate_registered_customer_book_binding_cost(uuid),
  public.get_registered_customer_book_binding_cost_preview(uuid),
  public.proceed_registered_customer_book_binding_submission(uuid)
TO authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.calculate_registered_customer_book_binding_cost(uuid)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.get_registered_customer_book_binding_cost_preview(uuid)
OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.proceed_registered_customer_book_binding_submission(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
