BEGIN;

-- Canonical definitions through 20261005181000. Historical migrations stay immutable.
-- Each explicit replacement changes only application conflict SQLSTATE to PT409.
-- CREATE OR REPLACE under the existing owner retains the function OID and ACL.
SET LOCAL search_path = public, pg_catalog;

-- Fail closed before borrowing authority; retain Supabase's ADMIN-only memberships.
DO $preflight$
DECLARE
  target record;
  function_oid oid;
  baseline jsonb := '[]'::jsonb;
  metadata jsonb;
BEGIN
  FOR target IN SELECT * FROM (VALUES
    ('public.approve_tarpaulin_layout_revision(uuid,integer,text)', 'swiftpress_registered_order_owner'),
    ('public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)', 'swiftpress_registered_order_owner'),
    ('public.confirm_branch_admin_walk_in_payment(uuid)', 'swiftpress_registered_order_owner'),
    ('public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)', 'swiftpress_registered_order_owner'),
    ('public.deactivate_branch_admin(uuid)', 'swiftpress_super_admin_staff_owner'),
    ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)', 'swiftpress_book_binding_cost_owner'),
    ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)', 'swiftpress_bw_cost_owner'),
    ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)', 'swiftpress_colored_cost_owner'),
    ('public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)', 'swiftpress_photo_cost_owner'),
    ('public.proceed_registered_customer_colored_print_submission(uuid)', 'swiftpress_registered_order_owner'),
    ('public.proceed_registered_customer_tarpaulin_submission(uuid)', 'swiftpress_registered_order_owner'),
    ('public.promote_super_admin_configuration_item(text,text)', 'swiftpress_super_admin_configuration_owner'),
    ('public.record_registered_customer_canonical_artifact(uuid,text,text)', 'swiftpress_file_validation_owner'),
    ('public.record_tarpaulin_layout_revision(uuid,uuid,integer,text,text,text,bigint,text)', 'swiftpress_registered_order_owner'),
    ('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)', 'swiftpress_registered_order_owner'),
    ('public.replace_branch_admin(uuid,uuid,uuid,text)', 'swiftpress_super_admin_staff_owner'),
    ('public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_document_print_rate(uuid,numeric,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_finishing_rate(uuid,numeric,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_photo_print_rate(uuid,numeric,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text)', 'swiftpress_super_admin_configuration_owner'),
    ('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)', 'swiftpress_registered_order_owner'),
    ('public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb)', 'swiftpress_customer_configuration_owner'),
    ('public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)', 'swiftpress_customer_configuration_owner'),
    ('public.set_super_admin_finishing_active(text,boolean,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)', 'swiftpress_super_admin_inventory_owner'),
    ('public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)', 'swiftpress_inventory_finishing_owner'),
    ('public.set_super_admin_photo_etc(uuid,integer,integer,jsonb)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_service_active(text,boolean,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_tarpaulin_default_material(uuid,uuid)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb)', 'swiftpress_super_admin_configuration_owner'),
    ('public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb)', 'swiftpress_super_admin_configuration_owner'),
    ('public.update_super_admin_printer_ink_calibration(text,jsonb,jsonb)', 'swiftpress_inventory_finishing_owner'),
    ('public.update_super_admin_shop_settings(text,text,boolean,timestamptz)', 'swiftpress_super_admin_configuration_owner'),
    ('public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz)', 'swiftpress_super_admin_configuration_owner')
  ) AS approved(signature, owner_name)
  LOOP
    function_oid := pg_catalog.to_regprocedure(target.signature);
    IF function_oid IS NULL OR NOT EXISTS (
      SELECT 1 FROM pg_catalog.pg_proc
      WHERE oid = function_oid AND pg_catalog.pg_get_userbyid(proowner) = target.owner_name
    ) THEN
      RAISE EXCEPTION 'Retry-safety function identity/owner changed: %', target.signature
        USING ERRCODE = '55000';
    END IF;
    IF pg_catalog.has_schema_privilege(target.owner_name, 'public', 'CREATE')
       OR EXISTS (
         SELECT 1 FROM pg_catalog.pg_auth_members
         WHERE roleid = target.owner_name::regrole AND member = 'postgres'::regrole
           AND (grantor = 'postgres'::regrole OR inherit_option OR set_option)
       ) THEN
      RAISE EXCEPTION 'Retry-safety owner authority differs from canonical baseline: %', target.owner_name
        USING ERRCODE = '55000';
    END IF;
    SELECT pg_catalog.jsonb_build_object(
      'oid', p.oid, 'owner', p.proowner, 'language', p.prolang,
      'security', p.prosecdef, 'volatility', p.provolatile, 'parallel', p.proparallel,
      'config', p.proconfig, 'acl', p.proacl, 'returns', p.prorettype,
      'retset', p.proretset, 'kind', p.prokind, 'strict', p.proisstrict,
      'leakproof', p.proleakproof, 'cost', p.procost, 'rows', p.prorows,
      'support', p.prosupport::oid, 'arguments', pg_catalog.pg_get_function_arguments(p.oid)
    ) INTO metadata FROM pg_catalog.pg_proc p WHERE p.oid = function_oid;
    baseline := baseline || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('signature', target.signature, 'metadata', metadata)
    );
  END LOOP;
  -- Transaction-local verification evidence; no persistent database object is added.
  PERFORM pg_catalog.set_config('swiftpress.retry_safety_metadata', baseline::text, true);
END;
$preflight$;

GRANT swiftpress_book_binding_cost_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_book_binding_cost_owner;
SET LOCAL ROLE swiftpress_book_binding_cost_owner;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:517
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
      USING ERRCODE = 'PT409';
  END IF;

  RETURN public.get_book_binding_cost_preview_engine(
    p_submission_id,
    p_customer_id,
    p_guest_session_id,
    p_guest_branch_id
  );
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_book_binding_cost_owner;
REVOKE swiftpress_book_binding_cost_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_bw_cost_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
SET LOCAL ROLE swiftpress_bw_cost_owner;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:685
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
      USING ERRCODE = 'PT409';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_colored_cost_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_colored_cost_owner;
SET LOCAL ROLE swiftpress_colored_cost_owner;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:861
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
      USING ERRCODE = 'PT409';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_colored_cost_owner;
REVOKE swiftpress_colored_cost_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_customer_configuration_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
SET LOCAL ROLE swiftpress_customer_configuration_owner;

-- Final source: 20261002121000_correct_inventory_finishing_semantics.sql:4178
CREATE OR REPLACE FUNCTION public.set_bw_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_id uuid; v_count integer; v_distinct integer;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL
    OR p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
    OR p_quantity IS NULL OR p_quantity<=0
    OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
    OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity<=0))
    OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
    OR (p_finishing_code='lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)=0)
    OR (p_finishing_code<>'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets)<>0) THEN
    RAISE EXCEPTION 'SwiftPress B&W finishing selection is invalid' USING ERRCODE='22023';
  END IF;
  SELECT s.id INTO v_id FROM public.order_submissions s
  WHERE s.id=p_submission_id AND s.service_code='bw_print' AND s.status='draft'
    AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id=p_guest_session_id AND s.expires_at>pg_catalog.clock_timestamp()
    AND s.branch_id=p_guest_branch_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration is unavailable' USING ERRCODE='P0002'; END IF;
  PERFORM public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
  IF p_finishing_code='lamination' THEN
    SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT (t.file_id,t.page_number))
    INTO v_count,v_distinct
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
    IF v_count<>pg_catalog.jsonb_array_length(p_lamination_targets) OR v_distinct<>v_count THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination targets are invalid' USING ERRCODE='22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer)
      WHERE t.quantity IS NULL OR t.quantity<1 OR t.quantity>p_quantity
    ) THEN
      RAISE EXCEPTION 'SwiftPress B&W Lamination quantity is invalid' USING ERRCODE='22023';
    END IF;
  END IF;
  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,'staple',p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
      SELECT v_id,'lamination',t.quantity,t.file_id,t.page_number
      FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
  END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration changed concurrently' USING ERRCODE='PT409'; END IF;
  RETURN public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END;
$function$;

-- Final source: 20261002121000_correct_inventory_finishing_semantics.sql:1778
CREATE OR REPLACE FUNCTION public.set_colored_print_configuration_engine(p_submission_id uuid, p_guest_branch_id uuid, p_guest_session_id uuid, p_paper_size paper_size, p_paper_stock colored_paper_stock, p_quantity integer, p_finishing_code text, p_folder_quantity integer, p_lamination_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_submission_id uuid;
  v_target_count integer;
  v_distinct_count integer;
BEGIN
  IF p_submission_id IS NULL
     OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Colored engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF p_paper_size IS NULL
     OR p_quantity IS NULL
     OR p_quantity <= 0
     OR p_finishing_code NOT IN ('none', 'staple', 'folder', 'lamination', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short')
     OR p_lamination_targets IS NULL
     OR pg_catalog.jsonb_typeof(p_lamination_targets) <> 'array'
     OR (p_paper_stock IS NULL AND p_paper_size NOT IN ('short', 'a4', 'long'))
     OR (p_paper_stock IS NOT NULL AND p_paper_size NOT IN ('a4', 'a5')) THEN
    RAISE EXCEPTION 'SwiftPress Colored stock and size configuration is invalid'
      USING ERRCODE = '22023';
  END IF;

  IF (p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND (p_folder_quantity IS NULL OR p_folder_quantity <= 0))
     OR (p_finishing_code NOT IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') AND p_folder_quantity IS NOT NULL)
     OR (p_finishing_code = 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) = 0)
     OR (p_finishing_code <> 'lamination' AND pg_catalog.jsonb_array_length(p_lamination_targets) <> 0) THEN
    RAISE EXCEPTION 'SwiftPress Colored finishing selection is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT submission_record.id
  INTO v_submission_id
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.service_code = 'colored_print'
    AND submission_record.status = 'draft'
    AND submission_record.branch_locked_at IS NOT NULL
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id = p_guest_session_id
    AND submission_record.branch_id = p_guest_branch_id
    AND submission_record.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );

  IF p_finishing_code = 'lamination' THEN
    SELECT
      pg_catalog.count(*),
      pg_catalog.count(DISTINCT (target.file_id, target.page_number))
    INTO v_target_count, v_distinct_count
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);

    IF v_target_count <> pg_catalog.jsonb_array_length(p_lamination_targets)
       OR v_distinct_count <> v_target_count
       OR EXISTS (
         SELECT 1
         FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
           AS target(file_id uuid, page_number integer, quantity integer)
         LEFT JOIN public.order_files AS file_record
           ON file_record.id = target.file_id
          AND file_record.submission_id = v_submission_id
          AND file_record.deleted_at IS NULL
         LEFT JOIN public.file_analyses AS analysis_record
           ON analysis_record.file_id = file_record.id
          AND analysis_record.service_code = 'colored_print'
          AND analysis_record.status = 'completed'
          AND analysis_record.engine_version IS NOT NULL
          AND pg_catalog.btrim(analysis_record.engine_version) <> ''
          AND analysis_record.summary ->> 'algorithm_version' = 'colored-printable-color-v5'
         LEFT JOIN public.file_page_analyses AS page_record
           ON page_record.file_analysis_id = analysis_record.id
          AND page_record.page_number = target.page_number
         WHERE file_record.id IS NULL
            OR page_record.id IS NULL
            OR page_record.analysis_payload ->> 'algorithm_version'
                IS DISTINCT FROM 'colored-printable-color-v5'
            OR page_record.analysis_payload ->> 'is_blank' <> 'false'
            OR target.quantity IS NULL
            OR target.quantity < 1
            OR target.quantity > p_quantity
       ) THEN
      RAISE EXCEPTION 'SwiftPress Colored Lamination targets must be printable pages'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  PERFORM public.swiftpress_validate_finishing_selection(p_submission_id,p_finishing_code,p_folder_quantity);
  DELETE FROM public.submission_finishing_items
  WHERE submission_id = v_submission_id;

  IF p_finishing_code = 'staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES (v_submission_id, 'staple', p_quantity);
  ELSIF p_finishing_code IN ('folder', 'folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short', 'brown_envelope_long', 'brown_envelope_short') THEN
    INSERT INTO public.submission_finishing_items(submission_id, finishing_code, quantity)
    VALUES(v_submission_id,p_finishing_code,p_folder_quantity);
  ELSIF p_finishing_code = 'lamination' THEN
    INSERT INTO public.submission_finishing_items(
      submission_id, finishing_code, quantity, target_file_id, target_page_number
    )
    SELECT v_submission_id, 'lamination', target.quantity, target.file_id, target.page_number
    FROM pg_catalog.jsonb_to_recordset(p_lamination_targets)
      AS target(file_id uuid, page_number integer, quantity integer);
  END IF;

  UPDATE public.order_submissions
  SET paper_size = p_paper_size,
      colored_paper_stock = p_paper_stock,
      quantity = p_quantity
  WHERE id = v_submission_id
    AND status = 'draft'
    AND configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Colored configuration changed concurrently'
      USING ERRCODE = 'PT409';
  END IF;

  RETURN public.get_colored_print_configuration_engine(
    p_submission_id, p_guest_branch_id, p_guest_session_id
  );
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_file_validation_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_validation_owner;
SET LOCAL ROLE swiftpress_file_validation_owner;

-- Final source: 20260906160442_complete_registered_customer_tarpaulin_print.sql:872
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
    RAISE EXCEPTION 'SwiftPress canonical artifact changed concurrently' USING ERRCODE='PT409';
  END IF;
  RETURN v_file.id;
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_validation_owner;
REVOKE swiftpress_file_validation_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_inventory_finishing_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_inventory_finishing_owner;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;

-- Final source: 20261004120000_v5_physical_ink_etc_defaults_correction.sql:269
CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_package(p_item_id uuid,p_reporting_unit public.inventory_unit,p_capacity numeric,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE i record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 SELECT id,code,category,base_unit,reporting_unit,units_per_reporting_unit,is_active INTO i FROM public.inventory_items WHERE id=p_item_id FOR UPDATE;
 IF NOT FOUND OR NOT i.is_active THEN RAISE EXCEPTION 'Active configurable inventory unavailable' USING ERRCODE='22023'; END IF;
 IF jsonb_build_object('reporting_unit',i.reporting_unit,'capacity',i.units_per_reporting_unit) IS DISTINCT FROM p_expected THEN
 RAISE EXCEPTION 'Inventory conversion changed concurrently' USING ERRCODE='PT409'; END IF;
 IF NOT ((i.code IN ('short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper',
 'a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_matte_150_paper','lamination_unit') AND p_reporting_unit='ream')
 OR (i.code='tarpaulin_eyelets' AND p_reporting_unit='pack') OR (i.code='tarpaulin_hem_tape_meter' AND p_reporting_unit='roll')
 OR (i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink')
 AND p_reporting_unit IN ('bottle','pack','cartridge'))) OR p_reporting_unit IS NULL THEN
 RAISE EXCEPTION 'Unapproved inventory/package relationship' USING ERRCODE='22023'; END IF;
 IF p_capacity IS NULL OR p_capacity::text IN ('NaN','Infinity','-Infinity') OR p_capacity<=0 OR p_capacity>9999999999
 OR p_capacity<>round(p_capacity,4) OR (i.base_unit='sheet' OR i.base_unit='piece' OR i.base_unit='milliliter') AND p_capacity<>trunc(p_capacity) THEN
 RAISE EXCEPTION 'Invalid exact package capacity' USING ERRCODE='22023'; END IF;
 UPDATE public.inventory_items SET reporting_unit=p_reporting_unit,units_per_reporting_unit=p_capacity WHERE id=i.id;
 IF i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') THEN PERFORM public.swiftpress_physical_ink_model();
 ELSIF i.code IN ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') THEN PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
END $f$;

-- Final source: 20261004120000_v5_physical_ink_etc_defaults_correction.sql:190
CREATE OR REPLACE FUNCTION public.update_super_admin_printer_ink_calibration(p_pool text,p_configuration jsonb,p_expected jsonb) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE codes text[]; current_parameters jsonb; ink record; coefficient numeric;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:physical-ink-cutover',0));
 IF p_pool='standard' THEN codes:=ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'];
 ELSIF p_pool='tarpaulin' THEN codes:=ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink'];
 ELSE RAISE EXCEPTION 'Invalid printer pool' USING ERRCODE='22023'; END IF;
 IF (SELECT count(*) FROM public.inventory_items WHERE code=ANY(codes) AND is_active)<>4 THEN
 RAISE EXCEPTION 'Complete active printer pool required' USING ERRCODE='55000'; END IF;
 SELECT jsonb_agg(jsonb_build_object('item_code',i.code,'service_code',r.service_code,'active',r.is_active,'parameters',r.formula_parameters) ORDER BY i.code,r.service_code)
 INTO current_parameters FROM public.inventory_usage_rules r JOIN public.inventory_items i ON i.id=r.inventory_item_id WHERE i.code=ANY(codes);
 IF current_parameters IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Ink calibration changed concurrently' USING ERRCODE='PT409'; END IF;
 -- Current physical metadata bounds the estimates; browser capacity is not authority.
 FOR ink IN SELECT id,code,reporting_unit,units_per_reporting_unit FROM public.inventory_items WHERE code=ANY(codes) ORDER BY id FOR UPDATE LOOP
  p_configuration:=jsonb_set(p_configuration,ARRAY[ink.code],coalesce(p_configuration->ink.code,'{}')||jsonb_build_object('container_type',ink.reporting_unit,'capacity_ml',ink.units_per_reporting_unit));
 END LOOP;
 p_configuration:=public.swiftpress_v5_materialize_ink(p_pool,p_configuration);
 FOR ink IN SELECT id,code FROM public.inventory_items WHERE code=ANY(codes) LOOP
  UPDATE public.inventory_usage_rules SET formula_parameters=(formula_parameters-'coverage_divisor_pct'-'ml_per_coverage_equivalent'-'estimation_policy'-'color_policy')||public.swiftpress_v5_rule_parameters(p_configuration,service_code,ink.code)
   WHERE inventory_item_id=ink.id AND is_active;
 END LOOP;
 IF p_pool='standard' THEN PERFORM public.swiftpress_physical_ink_model(); ELSE PERFORM public.swiftpress_tarpaulin_physical_ink_model(); END IF;
 RETURN jsonb_build_object('configured',true);
END $f$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_inventory_finishing_owner;
REVOKE swiftpress_inventory_finishing_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_photo_cost_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_photo_cost_owner;
SET LOCAL ROLE swiftpress_photo_cost_owner;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:995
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
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission changed concurrently' USING ERRCODE='PT409';END IF;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_photo_cost_owner;
REVOKE swiftpress_photo_cost_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;

-- Final source: 20260915011000_branch_admin_human_qa_remediation.sql:119
CREATE OR REPLACE FUNCTION public.approve_tarpaulin_layout_revision(
  p_order_id uuid, p_expected_version integer, p_expected_sha256_hex text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Only the owning Registered Customer may approve artwork' USING ERRCODE='42501'; END IF;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND customer_id=public.current_profile_id() AND order_type='registered';
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Artwork approval unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_version=0
  OR f.tarpaulin_layout_revision_approved_at IS NOT NULL
  OR f.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
  OR f.tarpaulin_layout_revision_version IS DISTINCT FROM p_expected_version
  OR f.tarpaulin_layout_revision_sha256_hex IS DISTINCT FROM p_expected_sha256_hex THEN
  RAISE EXCEPTION 'Artwork revision changed; review the latest revision before approval' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
  WHERE x.bucket_id=f.tarpaulin_layout_revision_bucket AND x.name=f.tarpaulin_layout_revision_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_approved_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_approved_by=public.current_profile_id()
 WHERE id=f.id;
 PERFORM public.swiftpress_tarpaulin_refresh_estimate(o.id);
 RETURN pg_catalog.jsonb_build_object('order_id',o.id,'version',p_expected_version,'approved',true);
END;
$function$;

-- Final source: 20260916131000_integrate_guest_analysis_configuration.sql:811
CREATE OR REPLACE FUNCTION public.book_binding_submission_engine(
  p_operation text,
  p_submission_id uuid,
  p_guest_branch_id uuid DEFAULT NULL,
  p_guest_session_id uuid DEFAULT NULL,
  p_configuration jsonb DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_rate public.book_binding_rates%ROWTYPE;
  v_files jsonb;
  v_cost_items jsonb;
  v_file_count integer;
  v_total_pages integer;
  v_additional_pages integer;
  v_additional_blocks integer;
  v_subtotal numeric(12,2);
  v_item_total numeric(12,2);
  v_snapshot jsonb;
  v_paper_size public.paper_size;
  v_quantity integer;
  v_title_count smallint;
  v_name_count smallint;
BEGIN
  IF p_operation NOT IN ('get_configuration','set_configuration','calculate','preview','proceed')
     OR p_submission_id IS NULL
     OR p_guest_branch_id IS NULL
     OR p_guest_session_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine input is invalid'
      USING ERRCODE = '22023';
  END IF;

  SELECT s.* INTO v_submission
  FROM public.order_submissions s
  WHERE s.id = p_submission_id
    AND s.service_code = 'book_binding'
    AND s.order_type = 'walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id = p_guest_session_id
    AND s.branch_id = p_guest_branch_id
    AND s.expires_at > pg_catalog.clock_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Book Binding submission is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_operation IN ('get_configuration','set_configuration','calculate')
     AND (v_submission.status <> 'draft' OR v_submission.branch_locked_at IS NULL
       OR v_submission.configuration_locked_at IS NOT NULL) THEN
    RAISE EXCEPTION 'SwiftPress Book Binding configuration is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_operation IN ('get_configuration','set_configuration') THEN
    PERFORM 1
    FROM public.order_files f JOIN public.file_analyses a
      ON a.file_id=f.id AND a.service_code='book_binding'
    WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
      AND f.order_id IS NULL AND f.validation_status='valid'
      AND f.page_count>0 AND f.sha256_hex IS NOT NULL
      AND a.status='completed' AND a.total_pages=f.page_count
      AND a.engine_version IS NOT NULL AND a.completed_at IS NOT NULL;
    IF NOT FOUND OR EXISTS (
      SELECT 1 FROM public.order_files f
      LEFT JOIN public.file_analyses a ON a.file_id=f.id AND a.service_code='book_binding'
      WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL
        AND (f.order_id IS NOT NULL OR f.validation_status<>'valid'
          OR f.page_count IS NULL OR f.sha256_hex IS NULL OR a.id IS NULL
          OR a.status<>'completed' OR a.total_pages<>f.page_count
          OR a.engine_version IS NULL OR a.completed_at IS NULL)
    ) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete'
        USING ERRCODE = '55000';
    END IF;

    IF p_operation = 'set_configuration' THEN
      IF pg_catalog.jsonb_typeof(p_configuration) <> 'object'
         OR p_configuration->>'paper_size' NOT IN ('short','a4','long')
         OR p_configuration->>'quantity' !~ '^[1-9][0-9]*$'
         OR (p_configuration->>'quantity')::numeric > 2147483647
         OR p_configuration->>'book_title_line_count' !~ '^(0|[1-9][0-9]*)$'
         OR (p_configuration->>'book_title_line_count')::numeric > 32767
         OR p_configuration->>'book_name_count' !~ '^(0|[1-9][0-9]*)$'
         OR (p_configuration->>'book_name_count')::numeric > 32767 THEN
        RAISE EXCEPTION 'SwiftPress Book Binding configuration is invalid'
          USING ERRCODE = '22023';
      END IF;
      v_paper_size := (p_configuration->>'paper_size')::public.paper_size;
      v_quantity := (p_configuration->>'quantity')::integer;
      v_title_count := (p_configuration->>'book_title_line_count')::smallint;
      v_name_count := (p_configuration->>'book_name_count')::smallint;
      UPDATE public.order_submissions SET paper_size=v_paper_size,
        quantity=v_quantity, book_title_line_count=v_title_count,
        book_name_count=v_name_count WHERE id=p_submission_id
      RETURNING * INTO v_submission;
    END IF;
    RETURN pg_catalog.jsonb_build_object(
      'submission_id',v_submission.id,'service_code','book_binding',
      'paper_size',v_submission.paper_size,'quantity',v_submission.quantity,
      'book_title_line_count',v_submission.book_title_line_count,
      'book_name_count',v_submission.book_name_count);
  END IF;

  IF p_operation = 'calculate' THEN
    IF v_submission.paper_size IS NULL OR v_submission.quantity<=0 THEN
      RAISE EXCEPTION 'SwiftPress Book Binding configuration is incomplete' USING ERRCODE='55000';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.branches b WHERE b.id=v_submission.branch_id AND b.is_active)
       OR NOT EXISTS (SELECT 1 FROM public.services s WHERE s.code='book_binding'
         AND s.is_active AND s.requires_afa AND s.queue_lane='standard'
         AND s.estimate_mode='queue_based'
         AND s.allows_walk_in_orders) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding service is unavailable or inconsistent' USING ERRCODE='55000';
    END IF;
    SELECT count(*)::integer,sum(f.page_count)::integer,
      jsonb_agg(jsonb_build_object('file_id',f.id,'file_sequence',f.file_sequence,
        'original_file_name',f.original_file_name,'mime_type',f.mime_type,
        'sha256_hex',f.sha256_hex,'page_count',f.page_count,'analysis_id',a.id,
        'analysis_engine_version',a.engine_version,'analysis_completed_at',a.completed_at)
        ORDER BY f.file_sequence)
    INTO v_file_count,v_total_pages,v_files
    FROM public.order_files f JOIN public.file_analyses a
      ON a.file_id=f.id AND a.service_code='book_binding' AND a.status='completed'
      AND a.total_pages=f.page_count AND a.engine_version IS NOT NULL AND a.completed_at IS NOT NULL
    WHERE f.submission_id=p_submission_id AND f.order_id IS NULL
      AND f.storage_scope='walk_in_temporary'::public.storage_scope
      AND f.deleted_at IS NULL AND f.validation_status='valid'
      AND f.page_count IS NOT NULL AND f.sha256_hex IS NOT NULL;
    IF v_file_count=0 OR v_total_pages IS NULL OR v_file_count<>(SELECT count(*) FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.order_id IS NULL AND f.deleted_at IS NULL) THEN
      RAISE EXCEPTION 'SwiftPress Book Binding analysis is incomplete' USING ERRCODE='55000';
    END IF;
    SELECT * INTO v_rate FROM public.book_binding_rates r
    WHERE r.paper_size=v_submission.paper_size AND r.is_active;
    IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding rate is unavailable' USING ERRCODE='55000'; END IF;
    v_additional_pages:=greatest(v_total_pages-v_rate.base_page_limit,0);
    v_additional_blocks:=CASE WHEN v_rate.partial_block_policy='started_block'
      THEN (v_additional_pages+v_rate.additional_block_pages-1)/v_rate.additional_block_pages
      ELSE v_additional_pages/v_rate.additional_block_pages END;
    DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
    INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
    VALUES(p_submission_id,'book_binding_base','book_binding',v_rate.id,
      format('Book Binding base (%s, up to %s pages)',upper(v_submission.paper_size::text),v_rate.base_page_limit),
      v_submission.quantity,v_rate.base_amount,v_rate.is_provisional,
      jsonb_build_object('paper_size',v_submission.paper_size,'base_page_limit',v_rate.base_page_limit,'copies',v_submission.quantity));
    IF v_additional_blocks>0 THEN
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'book_binding_additional_pages','book_binding',v_rate.id,
        format('Additional %s-page binding block',v_rate.additional_block_pages),v_additional_blocks*v_submission.quantity,
        v_rate.additional_block_amount,v_rate.is_provisional,jsonb_build_object('additional_pages',v_additional_pages,'blocks_per_copy',v_additional_blocks,'copies',v_submission.quantity,'partial_block_policy',v_rate.partial_block_policy));
    END IF;
    IF v_submission.book_title_line_count>=v_rate.title_line_threshold OR v_submission.book_name_count>=v_rate.name_count_threshold THEN
      INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,book_binding_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata)
      VALUES(p_submission_id,'book_binding_cover_surcharge','book_binding',v_rate.id,'Cover title/name surcharge',v_submission.quantity,
        v_rate.cover_surcharge_amount,v_rate.is_provisional,jsonb_build_object('title_line_count',v_submission.book_title_line_count,'name_count',v_submission.book_name_count,'title_line_threshold',v_rate.title_line_threshold,'name_count_threshold',v_rate.name_count_threshold,'copies',v_submission.quantity,'applied_once_per_copy',true));
    END IF;
    SELECT sum(c.line_amount)::numeric(12,2) INTO v_subtotal FROM public.submission_cost_items c WHERE c.submission_id=p_submission_id;
    IF v_subtotal IS NULL OR v_subtotal<=0 THEN RAISE EXCEPTION 'SwiftPress Book Binding cost could not be reconciled' USING ERRCODE='55000'; END IF;
    v_snapshot:=jsonb_build_object('version',1,'calculated_at',clock_timestamp(),'service_code','book_binding','branch_id',v_submission.branch_id,'paper_size',v_submission.paper_size,'copies',v_submission.quantity,'total_pages_per_copy',v_total_pages,'book_title_line_count',v_submission.book_title_line_count,'book_name_count',v_submission.book_name_count,'rate',to_jsonb(v_rate),'files',v_files,'subtotal_amount',v_subtotal,'total_amount',v_subtotal);
    UPDATE public.order_submissions SET total_pages=v_total_pages,subtotal_amount=v_subtotal,
      finishing_amount=0,addon_amount=0,total_amount=v_subtotal,
      uses_provisional_configuration=v_rate.is_provisional,calculation_snapshot=v_snapshot
    WHERE id=p_submission_id RETURNING * INTO v_submission;
  END IF;

  IF p_operation = 'proceed' THEN
    IF v_submission.status='payment_pending' AND v_submission.configuration_locked_at IS NOT NULL THEN
      p_operation:='preview';
    ELSE
      IF v_submission.status<>'draft' OR v_submission.branch_locked_at IS NULL
         OR v_submission.configuration_locked_at IS NOT NULL OR v_submission.total_pages IS NULL
         OR v_submission.total_amount<=0 OR v_submission.calculation_snapshot='{}'::jsonb THEN
        RAISE EXCEPTION 'SwiftPress Book Binding submission is not eligible to Proceed' USING ERRCODE='55000';
      END IF;
      SELECT sum(c.line_amount)::numeric(12,2) INTO v_item_total FROM public.submission_cost_items c
      WHERE c.submission_id=p_submission_id AND c.service_code='book_binding';
      IF v_item_total IS NULL OR v_item_total<>v_submission.total_amount
         OR v_submission.subtotal_amount<>v_submission.total_amount
         OR v_submission.finishing_amount<>0 OR v_submission.addon_amount<>0 THEN
        RAISE EXCEPTION 'SwiftPress Book Binding total does not reconcile with cost items' USING ERRCODE='55000';
      END IF;
      IF EXISTS(SELECT 1 FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id
        WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND
        (f.order_id IS NOT NULL OR f.validation_status<>'valid' OR f.page_count IS NULL
         OR a.status<>'completed' OR a.total_pages<>f.page_count OR NOT EXISTS(
          SELECT 1 FROM jsonb_array_elements(v_submission.calculation_snapshot->'files') x
          WHERE x.value->>'file_id'=f.id::text AND x.value->>'sha256_hex'=f.sha256_hex
            AND (x.value->>'page_count')::integer=f.page_count AND x.value->>'analysis_id'=a.id::text))) THEN
        RAISE EXCEPTION 'SwiftPress Book Binding files or analyses changed after costing' USING ERRCODE='55000';
      END IF;
      UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=clock_timestamp(),
        calculation_snapshot=calculation_snapshot||jsonb_build_object('locked_at',clock_timestamp(),'locked_total_amount',total_amount)
      WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL RETURNING * INTO v_submission;
      IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Book Binding submission changed concurrently' USING ERRCODE='PT409'; END IF;
      p_operation:='preview';
    END IF;
  END IF;

  IF p_operation NOT IN ('preview','calculate') THEN
    RAISE EXCEPTION 'SwiftPress Book Binding engine state is invalid' USING ERRCODE='55000';
  END IF;
  IF v_submission.status NOT IN ('draft','payment_pending') OR v_submission.branch_locked_at IS NULL
     OR v_submission.total_pages IS NULL OR v_submission.total_amount<=0
     OR jsonb_typeof(v_submission.calculation_snapshot)<>'object' OR v_submission.calculation_snapshot='{}'::jsonb THEN
    RAISE EXCEPTION 'SwiftPress Book Binding cost preview is unavailable' USING ERRCODE='P0002';
  END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'page_count',f.page_count,'has_preview',f.preview_object_path IS NOT NULL) ORDER BY f.file_sequence),'[]') INTO v_files FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',c.id,'item_type',c.item_type,'description',c.description,'quantity',c.quantity,'unit_amount',c.unit_amount,'line_amount',c.line_amount,'is_provisional_snapshot',c.is_provisional_snapshot,'metadata',c.metadata) ORDER BY c.id),'[]') INTO v_cost_items FROM public.submission_cost_items c WHERE c.submission_id=p_submission_id;
  RETURN jsonb_build_object('submission_id',v_submission.id,'status',v_submission.status,
    'is_locked',v_submission.configuration_locked_at IS NOT NULL,'branch',(SELECT jsonb_build_object('id',b.id,'name',b.name,'address',b.address) FROM public.branches b WHERE b.id=v_submission.branch_id),
    'service',(SELECT jsonb_build_object('code',s.code,'display_name',s.display_name) FROM public.services s WHERE s.code='book_binding'),
    'paper_size',v_submission.paper_size,'quantity',v_submission.quantity,'book_title_line_count',v_submission.book_title_line_count,
    'book_name_count',v_submission.book_name_count,'total_pages',v_submission.total_pages,'uses_provisional_configuration',v_submission.uses_provisional_configuration,
    'calculation_snapshot',v_submission.calculation_snapshot,'files',v_files,'cost_items',v_cost_items,
    'subtotal_amount',v_submission.subtotal_amount,'total_amount',v_submission.total_amount);
END;
$function$;

-- Final source: 20260915001000_branch_admin_walkin_payment_confirmation.sql:68
CREATE OR REPLACE FUNCTION public.confirm_branch_admin_walk_in_payment(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_branch_id uuid;
  v_order public.orders%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_payment public.payments%ROWTYPE;
  v_payment_count integer;
  v_queue_position integer;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_profile_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR v_profile_id IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.branches AS branch_record
       WHERE branch_record.id = v_branch_id AND branch_record.is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress payment confirmation is unavailable'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_order
  FROM public.orders AS order_record
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = v_branch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment confirmation is unavailable'
      USING ERRCODE = '42501';
  END IF;

  IF v_order.order_type <> 'walk_in'
     OR v_order.guest_session_id IS NULL
     OR v_order.customer_id IS NOT NULL
     OR v_order.queue_lane <> 'standard'
     OR v_order.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print') THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  IF v_order.status = 'confirmed' THEN
    IF (SELECT pg_catalog.count(*) FROM public.payments AS payment_record
        WHERE payment_record.order_id = v_order.id
          AND payment_record.submission_id = v_order.submission_id
          AND payment_record.branch_id = v_order.branch_id
          AND payment_record.method IN ('cash', 'gcash_counter')
          AND payment_record.status = 'successful'
          AND payment_record.amount = v_order.total_amount
          AND payment_record.paid_at = v_order.confirmed_at) <> 1
       OR (SELECT pg_catalog.count(*) FROM public.queue_entries AS queue_record
           WHERE queue_record.order_id = v_order.id
             AND queue_record.branch_id = v_order.branch_id
             AND queue_record.queue_lane = 'standard'
             AND queue_record.removed_at IS NULL
             AND queue_record.enqueued_at = v_order.confirmed_at) <> 1
       OR (SELECT pg_catalog.count(*) FROM public.order_status_history AS history_record
           WHERE history_record.order_id = v_order.id
             AND history_record.from_status = 'pending'
             AND history_record.to_status = 'confirmed'
             AND history_record.actor_type = 'admin'
             AND history_record.changed_by IS NOT NULL
             AND history_record.changed_at = v_order.confirmed_at) <> 1
       OR NOT EXISTS (
         SELECT 1 FROM public.order_estimates AS estimate_record
         WHERE estimate_record.order_id = v_order.id
           AND estimate_record.branch_id = v_order.branch_id
           AND estimate_record.queue_lane = 'standard'
       ) THEN
      RAISE EXCEPTION 'SwiftPress confirmed payment state is inconsistent'
        USING ERRCODE = '55000';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
      'order_id', v_order.id,
      'order_reference', v_order.order_reference,
      'order_status', v_order.status,
      'payment_status', 'successful',
      'already_confirmed', true
    );
  END IF;

  IF v_order.status <> 'pending' THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_submission
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = v_order.submission_id;

  IF NOT FOUND
     OR v_submission.branch_id IS DISTINCT FROM v_order.branch_id
     OR v_submission.service_code IS DISTINCT FROM v_order.service_code
     OR v_submission.order_type <> 'walk_in'
     OR v_submission.guest_session_id IS DISTINCT FROM v_order.guest_session_id
     OR v_submission.customer_id IS NOT NULL
     OR v_submission.status <> 'payment_pending'
     OR v_submission.configuration_locked_at IS NULL
     OR v_submission.total_amount IS DISTINCT FROM v_order.total_amount
     OR v_submission.quantity IS DISTINCT FROM v_order.quantity
     OR v_submission.paper_size IS DISTINCT FROM v_order.paper_size
     OR v_submission.total_pages IS DISTINCT FROM v_order.total_pages THEN
    RAISE EXCEPTION 'SwiftPress order is not eligible for payment confirmation'
      USING ERRCODE = '55000';
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_payment_count
  FROM public.payments AS payment_record
  WHERE payment_record.order_id = v_order.id;

  IF v_payment_count <> 1 THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_payment
  FROM public.payments AS payment_record
  WHERE payment_record.order_id = v_order.id
    AND payment_record.submission_id = v_order.submission_id
    AND payment_record.branch_id = v_order.branch_id
    AND payment_record.method IN ('cash', 'gcash_counter')
    AND payment_record.status = 'pending'
    AND payment_record.amount = v_order.total_amount
    AND payment_record.paid_at IS NULL
    AND payment_record.failed_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress payment attempt is unavailable'
      USING ERRCODE = '55000';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
  );

  SELECT COALESCE(pg_catalog.max(queue_record.position), 0) + 1
  INTO v_queue_position
  FROM public.queue_entries AS queue_record
  WHERE queue_record.branch_id = v_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL;

  UPDATE public.payments
  SET status = 'successful', paid_at = v_now
  WHERE id = v_payment.id;

  UPDATE public.orders
  SET status = 'confirmed', confirmed_at = v_now
  WHERE id = v_order.id AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress order changed concurrently'
      USING ERRCODE = 'PT409';
  END IF;

  INSERT INTO public.order_status_history(
    order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
  ) VALUES (
    v_order.id, 'pending', 'confirmed', 'admin', v_profile_id,
    'Branch Admin confirmed Walk-in payment', v_now
  );

  INSERT INTO public.queue_entries(
    order_id, branch_id, queue_lane, position, enqueued_at
  ) VALUES (
    v_order.id, v_branch_id, 'standard', v_queue_position, v_now
  );

  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);

  RETURN pg_catalog.jsonb_build_object(
    'order_id', v_order.id,
    'order_reference', v_order.order_reference,
    'order_status', 'confirmed',
    'payment_status', 'successful',
    'paid_at', v_now,
    'already_confirmed', false
  );
END;
$function$;

-- Final source: 20260919020000_integrate_guest_payment_order_handoff.sql:496
CREATE OR REPLACE FUNCTION public.confirm_guest_paymongo_payment(
  p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,
  p_amount_centavos bigint,p_paid_at timestamptz,p_event_id text,p_livemode boolean
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_queue_position integer;
  v_history_count integer;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501';
  END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id!~'^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos<=0 OR p_paid_at IS NULL
     OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id)='' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=v_payment.submission_id FOR UPDATE;
  IF v_payment.status='successful' THEN
    SELECT * INTO v_order FROM public.orders WHERE id=v_payment.order_id;
  ELSE
    SELECT * INTO v_order FROM public.orders WHERE id=v_payment.order_id FOR UPDATE;
  END IF;

  IF v_submission.id IS NULL OR v_order.id IS NULL
     OR v_submission.order_type<>'walk_in' OR v_submission.customer_id IS NOT NULL
     OR v_submission.guest_session_id IS NULL
     OR v_submission.service_code NOT IN ('book_binding','bw_print','colored_print','photo_print')
     OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL
     OR v_submission.branch_id IS DISTINCT FROM v_payment.branch_id
     OR v_order.submission_id IS DISTINCT FROM v_submission.id
     OR v_order.branch_id IS DISTINCT FROM v_submission.branch_id
     OR v_order.guest_session_id IS DISTINCT FROM v_submission.guest_session_id
     OR v_order.customer_id IS NOT NULL OR v_order.order_type<>'walk_in'
     OR v_order.service_code IS DISTINCT FROM v_submission.service_code
     OR v_order.queue_lane<>'standard' OR v_order.total_amount IS DISTINCT FROM v_submission.total_amount
     OR v_order.quantity IS DISTINCT FROM v_submission.quantity
     OR v_order.paper_size IS DISTINCT FROM v_submission.paper_size
     OR v_order.total_pages IS DISTINCT FROM v_submission.total_pages
     OR v_order.uses_provisional_configuration IS DISTINCT FROM v_submission.uses_provisional_configuration
     OR v_order.customer_display_name_snapshot<>'Walk-in Customer'
     OR v_order.service_display_name_snapshot IS DISTINCT FROM
       (SELECT display_name FROM public.services WHERE code=v_submission.service_code AND is_active)
     OR v_order.pricing_snapshot IS DISTINCT FROM (
       v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
         'cost_items', COALESCE((
           SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
           FROM public.submission_cost_items AS item
           WHERE item.submission_id=v_submission.id
         ),'[]'::jsonb)
       )
     )
     OR v_payment.amount IS DISTINCT FROM v_submission.total_amount
     OR (v_payment.amount*100)::bigint<>p_amount_centavos
     OR v_payment.method<>'gcash_online' OR v_payment.provider<>'paymongo'
     OR v_payment.provider_reference IS DISTINCT FROM p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress locked Guest transaction does not match the provider payment' USING ERRCODE='55000';
  END IF;

  IF v_payment.status='successful' THEN
    SELECT pg_catalog.count(*)::integer INTO v_history_count FROM public.order_status_history
    WHERE order_id=v_order.id AND from_status='pending' AND to_status='confirmed'
      AND actor_type='payment_gateway';
    IF v_order.status NOT IN ('confirmed','processing','ready_for_claiming','completed')
       OR v_order.confirmed_at IS DISTINCT FROM p_paid_at
       OR v_payment.paid_at IS DISTINCT FROM p_paid_at
       OR v_payment.metadata->>'provider_payment_id' IS DISTINCT FROM p_provider_payment_id
       OR v_payment.metadata->>'provider_event_id' IS DISTINCT FROM p_event_id
       OR (v_payment.metadata->>'livemode')::boolean IS DISTINCT FROM p_livemode
       OR v_history_count<>1 THEN
      RAISE EXCEPTION 'SwiftPress finalized Guest payment is inconsistent' USING ERRCODE='55000';
    END IF;
    RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order.id,
      'order_reference',v_order.order_reference,'status','successful','already_finalized',true);
  END IF;
  IF v_payment.status<>'pending' OR v_order.status<>'pending'
     OR v_order.confirmed_at IS NOT NULL OR v_payment.paid_at IS NOT NULL
     OR EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=v_order.id)
     OR EXISTS(SELECT 1 FROM public.order_status_history WHERE order_id=v_order.id
       AND from_status='pending' AND to_status='confirmed')
     OR (SELECT pg_catalog.count(*) FROM public.order_status_history
         WHERE order_id=v_order.id AND from_status IS NULL
           AND to_status='pending' AND actor_type='system')<>1
     OR NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
       AND deleted_at IS NULL AND order_id=v_order.id)
     OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
       AND deleted_at IS NULL AND order_id IS DISTINCT FROM v_order.id) THEN
    RAISE EXCEPTION 'SwiftPress pending Guest transaction is inconsistent' USING ERRCODE='55000';
  END IF;

  UPDATE public.orders SET status='confirmed',confirmed_at=p_paid_at
  WHERE id=v_order.id AND status='pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest order changed concurrently' USING ERRCODE='PT409'; END IF;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at)
  VALUES(v_order.id,'pending','confirmed','payment_gateway','Authoritative PayMongo payment confirmation',p_paid_at);
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text||':standard',0));
  SELECT COALESCE(pg_catalog.max(position),0)+1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id=v_submission.branch_id
    AND queue_lane='standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
  VALUES(v_order.id,v_submission.branch_id,'standard',v_queue_position,p_paid_at);
  UPDATE public.payments SET status='successful',paid_at=p_paid_at,
    metadata=COALESCE(metadata,'{}'::jsonb)||pg_catalog.jsonb_build_object(
      'provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,
      'livemode',p_livemode,'verified_at',pg_catalog.clock_timestamp())
  WHERE id=v_payment.id AND status='pending';
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order.id,
    'order_reference',v_order.order_reference,'status','successful','already_finalized',false);
END;
$function$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:1027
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
      USING ERRCODE = 'PT409';
  END IF;

  RETURN v_cost_preview || pg_catalog.jsonb_build_object(
    'status', 'payment_pending',
    'is_locked', true,
    'calculation_snapshot', v_locked_snapshot
  );
END;
$function$;

-- Final source: 20260906160442_complete_registered_customer_tarpaulin_print.sql:389
CREATE OR REPLACE FUNCTION public.proceed_registered_customer_tarpaulin_submission(p_submission_id uuid)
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
 IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin submission changed concurrently' USING ERRCODE='PT409'; END IF;
 RETURN public.get_registered_customer_tarpaulin_cost_preview(s.id);
END;$fn$;

-- Final source: 20260915011000_branch_admin_human_qa_remediation.sql:74
CREATE OR REPLACE FUNCTION public.record_tarpaulin_layout_revision(
  p_order_id uuid, p_uploaded_by uuid, p_expected_version integer,
  p_file_name text, p_object_path text, p_mime_type text,
  p_size_bytes bigint, p_sha256_hex text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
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
  RAISE EXCEPTION 'Tarpaulin revision changed or is already approved' USING ERRCODE='PT409'; END IF;
 IF p_object_path IS NULL OR p_object_path NOT LIKE 'tarpaulin-revisions/'||o.id::text||'/%'
  OR p_object_path=f.tarpaulin_layout_revision_object_path
  OR NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
   WHERE x.bucket_id='order-files' AND x.name=p_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Validated revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_version=tarpaulin_layout_revision_version+1,
  tarpaulin_layout_revision_file_name=p_file_name,
  tarpaulin_layout_revision_bucket='order-files',
  tarpaulin_layout_revision_object_path=p_object_path,
  tarpaulin_layout_revision_mime_type=p_mime_type,
  tarpaulin_layout_revision_size_bytes=p_size_bytes,
  tarpaulin_layout_revision_sha256_hex=p_sha256_hex,
  tarpaulin_layout_revision_uploaded_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_uploaded_by=p_uploaded_by,
  tarpaulin_layout_revision_approved_at=NULL,
  tarpaulin_layout_revision_approved_by=NULL,
  tarpaulin_layout_revision_changes_requested_at=NULL,
  tarpaulin_layout_revision_changes_requested_by=NULL,
  tarpaulin_layout_revision_change_request=NULL
 WHERE id=f.id;
 RETURN pg_catalog.jsonb_build_object(
   'version',f.tarpaulin_layout_revision_version+1,
   'superseded_object_path',f.tarpaulin_layout_revision_object_path);
END;
$function$;

-- Final source: 20260930100000_guest_canonical_order_recovery.sql:81
CREATE OR REPLACE FUNCTION public.regenerate_branch_admin_walk_in_claim_credential(
  p_order_id uuid, p_expected_generation integer
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_token_row public.claim_tokens%ROWTYPE;
  v_branch_id uuid;
  v_actor_id uuid;
  v_now timestamptz;
  v_token text;
  v_fingerprint text;
  v_key text;
  v_attempt integer;
  v_count integer;
BEGIN
  IF p_order_id IS NULL OR p_expected_generation IS NULL OR p_expected_generation < 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery input is invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM public.get_branch_admin_context();
  v_branch_id := public.current_branch_id();
  v_actor_id := public.current_profile_id();

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_order_id::text || ':guest-claim-recovery', 0)
  );
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND OR v_order.branch_id IS DISTINCT FROM v_branch_id
     OR NOT public.is_branch_admin_for(v_order.branch_id)
     OR v_order.order_type <> 'walk_in' OR v_order.customer_id IS NOT NULL
     OR v_order.guest_session_id IS NULL OR v_order.queue_lane <> 'standard'
     OR v_order.service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     OR v_order.status <> 'ready_for_claiming'
     OR NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.order_id = p_order_id AND p.status = 'successful') THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_token_row FROM public.claim_tokens
  WHERE order_id = p_order_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND OR v_token_row.generation_number IS DISTINCT FROM p_expected_generation THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  IF v_token_row.encrypted_token IS NULL OR pg_catalog.btrim(v_token_row.token_hash) = ''
     OR v_token_row.token_fingerprint !~ '^[0-9a-f]{12}$'
     OR v_token_row.invalidated_at IS NOT NULL
     OR v_token_row.invalidation_reason IS NOT NULL OR v_token_row.invalidated_by IS NOT NULL
     OR v_token_row.generation_number < 1 OR v_token_row.generation_number >= 32767 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim recovery is unavailable' USING ERRCODE = '55000';
  END IF;

  v_key := public.swiftpress_claim_token_encryption_key();
  FOR v_attempt IN 1..10 LOOP
    v_token := pg_catalog.lpad((100000 + ((('x' || pg_catalog.encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 900000)))::text, 6, '0');
    v_fingerprint := pg_catalog.substr(pg_catalog.encode(extensions.digest(v_token, 'sha256'), 'hex'), 1, 12);
    EXIT WHEN v_fingerprint <> v_token_row.token_fingerprint;
  END LOOP;
  IF v_fingerprint = v_token_row.token_fingerprint THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential generation is unavailable' USING ERRCODE = '55000';
  END IF;

  v_now := pg_catalog.clock_timestamp();
  UPDATE public.claim_tokens SET status = 'invalidated', encrypted_token = NULL,
    invalidated_at = v_now, invalidation_reason = 'regenerated', invalidated_by = v_actor_id
  WHERE id = v_token_row.id AND status = 'active';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'SwiftPress Guest claim credential changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;

  INSERT INTO public.claim_tokens (
    order_id, generation_number, status, token_hash, encrypted_token,
    token_fingerprint, generated_by
  ) VALUES (
    p_order_id, (v_token_row.generation_number + 1)::smallint, 'active',
    extensions.crypt(v_token, extensions.gen_salt('bf', 10)),
    pg_catalog.encode(extensions.pgp_sym_encrypt(v_token, v_key, 'cipher-algo=aes256,compress-algo=0'), 'base64'),
    v_fingerprint, v_actor_id
  );

  INSERT INTO public.release_records (
    order_id, branch_id, action_type, verification_method, performed_by,
    order_reference_snapshot, customer_display_name_snapshot,
    order_type_snapshot, token_fingerprint, metadata, occurred_at
  ) VALUES (
    p_order_id, v_order.branch_id, 'token_regenerated', NULL, v_actor_id,
    v_order.order_reference, v_order.customer_display_name_snapshot,
    v_order.order_type, v_fingerprint,
    pg_catalog.jsonb_build_object(
      'service_code', v_order.service_code,
      'previous_generation', v_token_row.generation_number,
      'new_generation', v_token_row.generation_number + 1,
      'previous_token_fingerprint', v_token_row.token_fingerprint,
      'recovery_reason', 'guest_access_unavailable'
    ), v_now
  );

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id, 'order_reference', v_order.order_reference,
    'service_code', v_order.service_code,
    'generation_number', v_token_row.generation_number + 1, 'token', v_token
  );
END;
$function$;

-- Final source: 20260915011000_branch_admin_human_qa_remediation.sql:150
CREATE OR REPLACE FUNCTION public.request_tarpaulin_layout_revision_changes(
  p_order_id uuid, p_expected_version integer,
  p_expected_sha256_hex text, p_change_request text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE; normalized text;
BEGIN
 normalized:=pg_catalog.btrim(normalize(p_change_request,NFKC));
 IF normalized IS NULL OR normalized='' OR pg_catalog.char_length(normalized)>1000 THEN
  RAISE EXCEPTION 'Artwork change request must contain 1 to 1000 characters' USING ERRCODE='22023';
 END IF;
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN
  RAISE EXCEPTION 'Only the owning Registered Customer may request artwork changes' USING ERRCODE='42501';
 END IF;
 SELECT * INTO o FROM public.orders
 WHERE id=p_order_id AND customer_id=public.current_profile_id() AND order_type='registered';
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Artwork change request unavailable' USING ERRCODE='42501';
 END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_version=0
  OR f.tarpaulin_layout_revision_approved_at IS NOT NULL
  OR f.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
  OR f.tarpaulin_layout_revision_version IS DISTINCT FROM p_expected_version
  OR f.tarpaulin_layout_revision_sha256_hex IS DISTINCT FROM p_expected_sha256_hex THEN
  RAISE EXCEPTION 'Artwork revision changed; review the latest revision before requesting changes' USING ERRCODE='PT409';
 END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_changes_requested_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_changes_requested_by=public.current_profile_id(),
  tarpaulin_layout_revision_change_request=normalized
 WHERE id=f.id;
 PERFORM public.swiftpress_tarpaulin_refresh_estimate(o.id);
 RETURN pg_catalog.jsonb_build_object('order_id',o.id,'version',p_expected_version,'changes_requested',true);
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_super_admin_configuration_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
SET LOCAL ROLE swiftpress_super_admin_configuration_owner;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:428
CREATE OR REPLACE FUNCTION public.promote_super_admin_configuration_item(p_kind text,p_identifier text) RETURNS void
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
  IF v_rows<>1 THEN RAISE EXCEPTION 'Provisional item changed; refresh and retry' USING ERRCODE='PT409'; END IF;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:186
CREATE OR REPLACE FUNCTION public.replace_super_admin_book_binding_rate(p_id uuid,p_base_page_limit integer,p_base_amount numeric,p_additional_block_pages integer,p_additional_block_amount numeric,p_policy public.book_binding_block_policy,p_title_line_threshold smallint,p_name_count_threshold smallint,p_cover_surcharge_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_base_page_limit IS NULL OR p_base_amount IS NULL OR p_additional_block_pages IS NULL OR p_additional_block_amount IS NULL OR p_policy IS NULL OR p_title_line_threshold IS NULL OR p_name_count_threshold IS NULL OR p_cover_surcharge_amount IS NULL OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Book Binding rule' USING ERRCODE='22023'; END IF;
  SELECT paper_size INTO v_row FROM public.book_binding_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Book Binding rule changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.book_binding_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.book_binding_rates(paper_size,base_page_limit,base_amount,additional_block_pages,additional_block_amount,partial_block_policy,title_line_threshold,name_count_threshold,cover_surcharge_amount,is_active,is_provisional) VALUES(v_row.paper_size,p_base_page_limit,p_base_amount,p_additional_block_pages,p_additional_block_amount,p_policy,p_title_line_threshold,p_name_count_threshold,p_cover_surcharge_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:170
CREATE OR REPLACE FUNCTION public.replace_super_admin_document_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_tier text;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid rate' USING ERRCODE='22023'; END IF;
  SELECT service_code,paper_size,coverage_tier_id INTO v_row FROM public.document_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  SELECT tier_code INTO v_tier FROM public.coverage_tiers WHERE id=v_row.coverage_tier_id;
  IF v_tier IN ('bw_blank','bw_logo','colored_blank') THEN RAISE EXCEPTION 'Fixed document rate cannot be replaced' USING ERRCODE='55000'; END IF;
  UPDATE public.document_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) VALUES(v_row.service_code,v_row.paper_size,v_row.coverage_tier_id,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:228
CREATE OR REPLACE FUNCTION public.replace_super_admin_finishing_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid finishing rate' USING ERRCODE='22023'; END IF;
  SELECT finishing_code INTO v_row FROM public.finishing_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.finishing_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.finishing_rates(finishing_code,amount,is_active,is_provisional) VALUES(v_row.finishing_code,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:414
CREATE OR REPLACE FUNCTION public.replace_super_admin_global_etc_baseline(p_id uuid,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid global ETC baseline' USING ERRCODE='22023'; END IF;
  SELECT baseline_code,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis INTO v_row FROM public.etc_baselines WHERE id=p_id AND branch_id IS NULL AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Global ETC baseline changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.etc_baselines SET is_active=false WHERE id=p_id;
  INSERT INTO public.etc_baselines(baseline_code,branch_id,baseline_type,service_code,finishing_code,queue_lane,calculation_mode,calculation_basis,minimum_duration_seconds,maximum_duration_seconds,is_active,is_provisional) VALUES(v_row.baseline_code,NULL,v_row.baseline_type,v_row.service_code,v_row.finishing_code,v_row.queue_lane,v_row.calculation_mode,v_row.calculation_basis,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:200
CREATE OR REPLACE FUNCTION public.replace_super_admin_photo_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Photo rate' USING ERRCODE='22023'; END IF;
  SELECT photo_option_id,material INTO v_row FROM public.photo_print_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Photo rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.photo_print_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.photo_print_rates(photo_option_id,material,amount,is_active,is_provisional) VALUES(v_row.photo_option_id,v_row.material,p_amount,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:399
CREATE OR REPLACE FUNCTION public.replace_super_admin_tarpaulin_addon_rate(p_id uuid,p_amount numeric,p_min_seconds integer,p_max_seconds integer,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<0 OR p_min_seconds IS NULL OR p_min_seconds<0 OR p_max_seconds IS NULL OR p_max_seconds<p_min_seconds OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on rate' USING ERRCODE='22023'; END IF;
  SELECT addon_code INTO v_row FROM public.tarpaulin_addon_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF v_row.addon_code='four_corner_eyelets' THEN RAISE EXCEPTION 'Included add-on rate is fixed' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_addon_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_addon_rates(addon_code,amount,minimum_extra_seconds,maximum_extra_seconds,is_active,is_provisional) VALUES(v_row.addon_code,p_amount,p_min_seconds,p_max_seconds,true,p_provisional) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:369
CREATE OR REPLACE FUNCTION public.replace_super_admin_tarpaulin_rate(p_id uuid,p_amount numeric,p_provisional boolean,p_note text) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_id uuid;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_provisional IS NULL OR length(coalesce(p_note,''))>500 THEN RAISE EXCEPTION 'Invalid Tarpaulin rate' USING ERRCODE='22023'; END IF;
  SELECT tarpaulin_size_id,tarpaulin_material_id INTO v_row FROM public.tarpaulin_rates WHERE id=p_id AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.tarpaulin_sizes WHERE id=v_row.tarpaulin_size_id AND is_active) OR NOT EXISTS(SELECT 1 FROM public.tarpaulin_materials WHERE id=v_row.tarpaulin_material_id AND is_active) THEN RAISE EXCEPTION 'Tarpaulin selector inactive' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_rates SET is_active=false WHERE id=p_id;
  INSERT INTO public.tarpaulin_rates(tarpaulin_size_id,tarpaulin_material_id,amount,is_active,is_provisional,provisional_note) VALUES(v_row.tarpaulin_size_id,v_row.tarpaulin_material_id,p_amount,true,p_provisional,nullif(pg_catalog.btrim(p_note),'')) RETURNING id INTO v_id;
  RETURN v_id;
END;$f$;

-- Final source: 20261002121000_correct_inventory_finishing_semantics.sql:5071
CREATE OR REPLACE FUNCTION public.set_super_admin_finishing_active(p_code text, p_expected boolean, p_target boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('staple','folder','lamination','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid finishing activation' USING ERRCODE='22023'; END IF;
  IF p_code='folder' AND p_target THEN RAISE EXCEPTION 'Historical generic Folder cannot be activated for new selections' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.finishing_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Finishing option missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Finishing option changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.finishing_rates WHERE finishing_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active finishing rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.finishing_options SET is_active=p_target WHERE code=p_code; END IF;
END;$function$;

-- Final source: 20261004120000_v5_physical_ink_etc_defaults_correction.sql:1254
CREATE OR REPLACE FUNCTION public.set_super_admin_photo_etc(p_id uuid,p_print_seconds integer,p_preparation_seconds integer,p_expected jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE o record;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:super-admin:global-configuration',0));
 SELECT category,configuration INTO o FROM public.photo_print_options WHERE id=p_id AND is_orderable AND is_active FOR UPDATE;
 IF NOT FOUND OR o.configuration IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Photo ETC changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 IF p_print_seconds IS NULL OR p_print_seconds<=0 OR
 (o.category='package' AND (p_preparation_seconds IS NULL OR p_preparation_seconds<=0)) OR
 (o.category='loose_print' AND p_preparation_seconds IS NOT NULL) THEN RAISE EXCEPTION 'Invalid Photo ETC' USING ERRCODE='22023'; END IF;
 UPDATE public.photo_print_options SET configuration=configuration||CASE WHEN o.category='package' THEN jsonb_build_object('per_set_seconds',p_print_seconds,'preparation_seconds',p_preparation_seconds) ELSE jsonb_build_object('per_piece_seconds',p_print_seconds) END WHERE id=p_id;
END $f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:157
CREATE OR REPLACE FUNCTION public.set_super_admin_service_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid service activation' USING ERRCODE='22023'; END IF;
  SELECT is_active INTO v_active FROM public.services WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Service missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Service changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.services SET is_active=p_target WHERE code=p_code; END IF;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:384
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_addon_active(p_code text,p_expected boolean,p_target boolean) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_code IS NULL OR p_code NOT IN ('four_corner_eyelets','perimeter_eyelets','hemming_all_sides','layout_design') OR p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Invalid Tarpaulin add-on activation' USING ERRCODE='22023'; END IF;
  IF p_code='four_corner_eyelets' AND NOT p_target THEN RAISE EXCEPTION 'Included add-on cannot be deactivated' USING ERRCODE='55000'; END IF;
  SELECT is_active INTO v_active FROM public.tarpaulin_addon_options WHERE code=p_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin add-on missing' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Tarpaulin add-on changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF p_target AND NOT EXISTS(SELECT 1 FROM public.tarpaulin_addon_rates WHERE addon_code=p_code AND is_active) THEN RAISE EXCEPTION 'Active Tarpaulin add-on rate required' USING ERRCODE='55000'; END IF;
  IF v_active IS DISTINCT FROM p_target THEN UPDATE public.tarpaulin_addon_options SET is_active=p_target WHERE code=p_code; END IF;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:353
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_default_material(p_expected uuid,p_target uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_current uuid;v_target_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_expected IS NULL OR p_target IS NULL THEN RAISE EXCEPTION 'Material identifiers required' USING ERRCODE='22023'; END IF;
  SELECT id INTO v_current FROM public.tarpaulin_materials WHERE is_active AND is_default FOR UPDATE;
  IF NOT FOUND OR v_current IS DISTINCT FROM p_expected OR (SELECT count(*) FROM public.tarpaulin_materials WHERE is_active AND is_default)<>1 THEN RAISE EXCEPTION 'Default material changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  SELECT is_active INTO v_target_active FROM public.tarpaulin_materials WHERE id=p_target FOR UPDATE;
  IF NOT FOUND OR NOT v_target_active THEN RAISE EXCEPTION 'Target material must be active' USING ERRCODE='22023'; END IF;
  IF v_current=p_target THEN RETURN; END IF;
  UPDATE public.tarpaulin_materials SET is_default=false WHERE id=v_current;
  UPDATE public.tarpaulin_materials SET is_default=true WHERE id=p_target;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:320
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_material_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_rule record;v_entry jsonb;v_inventory_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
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
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:296
CREATE OR REPLACE FUNCTION public.set_super_admin_tarpaulin_size_active(p_id uuid,p_expected boolean,p_target boolean,p_rates jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row record;v_entry jsonb;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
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
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:144
CREATE OR REPLACE FUNCTION public.update_super_admin_shop_settings(p_shop_name text,p_tagline text,p_show_pricing boolean,p_expected_updated_at timestamptz) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_updated_at timestamptz;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_shop_name IS NULL OR length(pg_catalog.btrim(p_shop_name)) NOT BETWEEN 1 AND 200 OR p_tagline IS NULL OR length(pg_catalog.btrim(p_tagline)) > 500 OR p_show_pricing IS NULL OR p_expected_updated_at IS NULL THEN RAISE EXCEPTION 'Invalid shop settings' USING ERRCODE='22023'; END IF;
  SELECT updated_at INTO v_updated_at FROM public.shop_settings WHERE id=1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Shop settings missing' USING ERRCODE='55000'; END IF;
  IF v_updated_at IS DISTINCT FROM p_expected_updated_at THEN RAISE EXCEPTION 'Shop settings changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.shop_settings SET shop_name=pg_catalog.btrim(p_shop_name),tagline=pg_catalog.btrim(p_tagline),show_pricing=p_show_pricing WHERE id=1;
END;$f$;

-- Final source: 20260928130000_super_admin_global_configuration_management.sql:265
CREATE OR REPLACE FUNCTION public.update_super_admin_tarpaulin_settings(p_min_short numeric,p_min_long numeric,p_max_short numeric,p_max_long numeric,p_min_area numeric,p_increment numeric,p_max_quantity integer,p_dpi integer,p_expected_updated_at timestamptz) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_updated_at timestamptz;
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
  IF p_min_short IS NULL OR p_min_long IS NULL OR p_max_short IS NULL OR p_max_long IS NULL OR p_min_area IS NULL OR p_increment IS NULL OR p_max_quantity IS NULL OR p_dpi IS NULL OR p_expected_updated_at IS NULL OR p_min_short<=0 OR p_min_long<p_min_short OR p_max_short<p_min_short OR p_max_long<p_min_long OR p_max_short>p_max_long OR p_min_area<=0 OR p_increment<=0 OR p_max_quantity<=0 OR p_dpi<=0 THEN RAISE EXCEPTION 'Invalid Tarpaulin settings' USING ERRCODE='22023'; END IF;
  SELECT updated_at INTO v_updated_at FROM public.tarpaulin_settings WHERE id=1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarpaulin settings missing' USING ERRCODE='55000'; END IF;
  IF v_updated_at IS DISTINCT FROM p_expected_updated_at THEN RAISE EXCEPTION 'Tarpaulin settings changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  IF EXISTS(SELECT 1 FROM public.tarpaulin_sizes s WHERE s.is_active AND (s.short_side_ft<p_min_short OR s.short_side_ft>p_max_short OR s.long_side_ft<p_min_long OR s.long_side_ft>p_max_long OR pg_catalog.mod(s.short_side_ft-p_min_short,p_increment)<>0 OR pg_catalog.mod(s.long_side_ft-p_min_long,p_increment)<>0)) THEN RAISE EXCEPTION 'Active Tarpaulin size conflicts with proposed settings' USING ERRCODE='55000'; END IF;
  UPDATE public.tarpaulin_settings SET minimum_short_side_ft=p_min_short,minimum_long_side_ft=p_min_long,maximum_short_side_ft=p_max_short,maximum_long_side_ft=p_max_long,minimum_billable_area_sq_ft=p_min_area,dimension_increment_ft=p_increment,maximum_quantity=p_max_quantity,recommended_resolution_dpi=p_dpi WHERE id=1;
END;$f$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_super_admin_inventory_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;

-- Final source: 20261002121000_correct_inventory_finishing_semantics.sql:1037
CREATE OR REPLACE FUNCTION public.set_super_admin_inventory_minimum_threshold(p_branch_id uuid, p_inventory_item_id uuid, p_expected_minimum_threshold numeric, p_target_minimum_threshold numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_quantity numeric(14,4); v_old numeric(14,4);
BEGIN
  IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
  IF p_branch_id IS NULL OR p_inventory_item_id IS NULL THEN RAISE EXCEPTION 'Explicit branch and item required' USING ERRCODE='22023'; END IF;
  IF p_expected_minimum_threshold IS NULL OR p_target_minimum_threshold IS NULL
    OR p_expected_minimum_threshold::text IN ('NaN','Infinity','-Infinity')
    OR p_target_minimum_threshold::text IN ('NaN','Infinity','-Infinity')
    OR p_expected_minimum_threshold<0 OR p_target_minimum_threshold<0
    OR p_expected_minimum_threshold>9999999999.9999 OR p_target_minimum_threshold>9999999999.9999
    OR p_expected_minimum_threshold<>pg_catalog.round(p_expected_minimum_threshold,4)
    OR p_target_minimum_threshold<>pg_catalog.round(p_target_minimum_threshold,0) THEN
    RAISE EXCEPTION 'Invalid threshold' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id=p_branch_id) OR
    NOT EXISTS (SELECT 1 FROM public.inventory_items WHERE id=p_inventory_item_id AND is_active) THEN
    RAISE EXCEPTION 'Branch or active item unavailable' USING ERRCODE='P0002'; END IF;
  SELECT quantity_on_hand,minimum_threshold INTO v_quantity,v_old FROM public.branch_inventory
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Balance unavailable' USING ERRCODE='P0002'; END IF;
  IF v_old<>p_expected_minimum_threshold THEN
    RAISE EXCEPTION 'Inventory threshold changed; refresh and retry' USING ERRCODE='PT409'; END IF;
  UPDATE public.branch_inventory SET minimum_threshold=p_target_minimum_threshold
    WHERE branch_id=p_branch_id AND inventory_item_id=p_inventory_item_id;
  RETURN pg_catalog.jsonb_build_object('branch_id',p_branch_id,'inventory_item_id',p_inventory_item_id,
    'quantity_on_hand',v_quantity,'previous_minimum_threshold',v_old,'minimum_threshold',p_target_minimum_threshold,
    'is_low_stock',v_quantity<=p_target_minimum_threshold,
    'stock_status',CASE WHEN v_quantity=0 THEN 'out_of_stock'
      WHEN v_quantity<=p_target_minimum_threshold THEN 'low_stock' ELSE 'in_stock' END);
END;$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_super_admin_staff_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_staff_owner;
SET LOCAL ROLE swiftpress_super_admin_staff_owner;

-- Final source: 20260928112459_super_admin_staff_management.sql:138
CREATE OR REPLACE FUNCTION public.deactivate_branch_admin(p_profile_id uuid) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_profile record;
  v_branch_active boolean;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch Admin identity required' USING ERRCODE = '22023';
  END IF;
  SELECT branch_id INTO v_branch_id FROM public.profiles WHERE id = p_profile_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch Admin profile not found' USING ERRCODE = '22023';
  END IF;
  SELECT is_active INTO v_branch_active FROM public.branches WHERE id = v_branch_id FOR UPDATE;
  SELECT id, role, branch_id, is_active INTO v_profile FROM public.profiles WHERE id = p_profile_id FOR UPDATE;
  IF NOT FOUND OR v_profile.role <> 'branch_admin'::public.user_role THEN
    RAISE EXCEPTION 'Branch Admin profile required' USING ERRCODE = '22023';
  END IF;
  IF v_profile.branch_id IS DISTINCT FROM v_branch_id THEN
    RAISE EXCEPTION 'Staff assignment changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  IF NOT v_profile.is_active THEN RETURN; END IF;
  IF v_branch_active THEN
    RAISE EXCEPTION 'Replace the administrator or deactivate the branch first' USING ERRCODE = '55000';
  END IF;
  UPDATE public.profiles SET is_active = false WHERE id = p_profile_id;
END;
$function$;

-- Final source: 20260928112459_super_admin_staff_management.sql:82
CREATE OR REPLACE FUNCTION public.replace_branch_admin(
  p_branch_id uuid, p_expected_current_admin_profile_id uuid,
  p_replacement_profile_id uuid, p_replacement_full_name text
) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog
AS $function$
DECLARE
  v_current uuid;
  v_replacement record;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE = '42501';
  END IF;
  IF p_branch_id IS NULL OR p_replacement_profile_id IS NULL THEN
    RAISE EXCEPTION 'Branch and replacement identity are required' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.branches WHERE id = p_branch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch not found' USING ERRCODE = '22023';
  END IF;
  SELECT id INTO v_current FROM public.profiles
    WHERE branch_id = p_branch_id AND role = 'branch_admin'::public.user_role AND is_active;
  IF v_current IS DISTINCT FROM p_expected_current_admin_profile_id THEN
    RAISE EXCEPTION 'Current administrator changed; refresh and retry' USING ERRCODE = 'PT409';
  END IF;
  SELECT id, role, branch_id, is_active INTO v_replacement FROM public.profiles
    WHERE id = p_replacement_profile_id FOR UPDATE;
  IF FOUND THEN
    IF v_replacement.role <> 'branch_admin'::public.user_role THEN
      RAISE EXCEPTION 'Replacement must already be a Branch Admin' USING ERRCODE = '22023';
    END IF;
    IF v_replacement.is_active AND
       (v_replacement.branch_id <> p_branch_id OR v_replacement.id IS DISTINCT FROM v_current) THEN
      RAISE EXCEPTION 'Active administrator cannot be moved' USING ERRCODE = '55000';
    END IF;
    IF v_replacement.id = v_current THEN
      RETURN p_replacement_profile_id;
    END IF;
  ELSIF p_replacement_full_name IS NULL OR pg_catalog.btrim(p_replacement_full_name) = '' THEN
    RAISE EXCEPTION 'Replacement name required' USING ERRCODE = '22023';
  END IF;
  IF v_current IS NOT NULL THEN
    UPDATE public.profiles SET is_active = false WHERE id = v_current;
  END IF;
  IF v_replacement.id IS NOT NULL THEN
    UPDATE public.profiles SET branch_id = p_branch_id, is_active = true
      WHERE id = p_replacement_profile_id;
  ELSE
    INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
      VALUES (p_replacement_profile_id, pg_catalog.btrim(p_replacement_full_name),
        'branch_admin'::public.user_role, p_branch_id, true);
  END IF;
  RETURN p_replacement_profile_id;
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_staff_owner;
REVOKE swiftpress_super_admin_staff_owner FROM postgres GRANTED BY postgres;

-- Reject metadata drift and verify that temporary migration authority is gone.
DO $postflight$
DECLARE
  target jsonb;
  metadata jsonb;
  owner_name text;
BEGIN
  FOR target IN SELECT value FROM pg_catalog.jsonb_array_elements(
    pg_catalog.current_setting('swiftpress.retry_safety_metadata')::jsonb
  ) LOOP
    SELECT pg_catalog.jsonb_build_object(
      'oid', p.oid, 'owner', p.proowner, 'language', p.prolang,
      'security', p.prosecdef, 'volatility', p.provolatile, 'parallel', p.proparallel,
      'config', p.proconfig, 'acl', p.proacl, 'returns', p.prorettype,
      'retset', p.proretset, 'kind', p.prokind, 'strict', p.proisstrict,
      'leakproof', p.proleakproof, 'cost', p.procost, 'rows', p.prorows,
      'support', p.prosupport::oid, 'arguments', pg_catalog.pg_get_function_arguments(p.oid)
    ) INTO metadata FROM pg_catalog.pg_proc p
    WHERE p.oid = pg_catalog.to_regprocedure(target->>'signature');
    IF metadata IS DISTINCT FROM target->'metadata' THEN
      RAISE EXCEPTION 'Retry-safety function metadata drift: %', target->>'signature'
        USING ERRCODE = '55000';
    END IF;
  END LOOP;
  FOREACH owner_name IN ARRAY ARRAY[
    'swiftpress_book_binding_cost_owner',
    'swiftpress_bw_cost_owner',
    'swiftpress_colored_cost_owner',
    'swiftpress_customer_configuration_owner',
    'swiftpress_file_validation_owner',
    'swiftpress_inventory_finishing_owner',
    'swiftpress_photo_cost_owner',
    'swiftpress_registered_order_owner',
    'swiftpress_super_admin_configuration_owner',
    'swiftpress_super_admin_inventory_owner',
    'swiftpress_super_admin_staff_owner'
  ] LOOP
    IF pg_catalog.has_schema_privilege(owner_name, 'public', 'CREATE')
       OR EXISTS (
         SELECT 1 FROM pg_catalog.pg_auth_members
         WHERE roleid = owner_name::regrole AND member = 'postgres'::regrole
           AND (grantor = 'postgres'::regrole OR inherit_option OR set_option)
       ) THEN
      RAISE EXCEPTION 'Retry-safety temporary migration authority remains: %', owner_name
        USING ERRCODE = '55000';
    END IF;
  END LOOP;
END;
$postflight$;

NOTIFY pgrst, 'reload schema';
COMMIT;
