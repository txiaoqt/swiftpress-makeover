BEGIN;

-- Isolate the Guest-facing B&W commercial engines from the accumulated
-- policies of the shared registered-order owner. Authorization remains in
-- the protected wrappers and the actor predicates already frozen in each
-- engine. This owner is deliberately non-login and cannot bypass RLS.
DO $do$
DECLARE
  role_record pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT *
  INTO role_record
  FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_bw_cost_owner';

  IF NOT FOUND THEN
    CREATE ROLE swiftpress_bw_cost_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOREPLICATION NOBYPASSRLS;
  ELSIF role_record.rolcanlogin
     OR role_record.rolinherit
     OR role_record.rolsuper
     OR role_record.rolcreatedb
     OR role_record.rolcreaterole
     OR role_record.rolreplication
     OR role_record.rolbypassrls THEN
    RAISE EXCEPTION
      'Existing swiftpress_bw_cost_owner has conflicting role attributes'
      USING ERRCODE = '55000';
  END IF;
END;
$do$;

GRANT USAGE ON SCHEMA public TO swiftpress_bw_cost_owner;

GRANT USAGE ON TYPE
  public.order_type,
  public.submission_status,
  public.paper_size,
  public.file_validation_status,
  public.analysis_status,
  public.cost_item_type
TO swiftpress_bw_cost_owner;

-- SELECT * is frozen in calculate/proceed, so order_submissions requires
-- table-level SELECT. Mutation remains restricted to the exact frozen fields.
GRANT SELECT ON public.order_submissions TO swiftpress_bw_cost_owner;
GRANT UPDATE (
  status,
  total_pages,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount,
  calculation_snapshot,
  uses_provisional_configuration,
  configuration_locked_at
) ON public.order_submissions TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  submission_id,
  order_id,
  file_sequence,
  original_file_name,
  mime_type,
  sha256_hex,
  page_count,
  validation_status,
  preview_object_path,
  deleted_at
) ON public.order_files TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  file_id,
  service_code,
  status,
  engine_version,
  total_pages,
  summary,
  completed_at
) ON public.file_analyses TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  file_analysis_id,
  page_number,
  coverage_tier_id,
  tier_code_snapshot,
  tier_name_snapshot,
  black_coverage_pct,
  analysis_payload
) ON public.file_page_analyses TO swiftpress_bw_cost_owner;

-- The preview snapshot intentionally serializes the full finishing row.
GRANT SELECT ON public.submission_finishing_items
TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  submission_id,
  item_type,
  service_code,
  description,
  quantity,
  unit_amount,
  line_amount,
  is_provisional_snapshot,
  metadata
) ON public.submission_cost_items TO swiftpress_bw_cost_owner;

GRANT INSERT (
  submission_id,
  item_type,
  service_code,
  file_page_analysis_id,
  document_print_rate_id,
  finishing_rate_id,
  description,
  quantity,
  unit_amount,
  is_provisional_snapshot,
  metadata
) ON public.submission_cost_items TO swiftpress_bw_cost_owner;

GRANT DELETE ON public.submission_cost_items
TO swiftpress_bw_cost_owner;

GRANT USAGE, SELECT ON SEQUENCE public.submission_cost_items_id_seq
TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  service_code,
  tier_code,
  trigger_type,
  display_name,
  minimum_coverage_pct,
  maximum_coverage_pct,
  is_active
) ON public.coverage_tiers TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  service_code,
  paper_size,
  coverage_tier_id,
  amount,
  is_provisional,
  is_active
) ON public.document_print_rates TO swiftpress_bw_cost_owner;

GRANT SELECT (
  id,
  finishing_code,
  amount,
  is_provisional,
  is_active
) ON public.finishing_rates TO swiftpress_bw_cost_owner;

GRANT SELECT (id, name, address)
ON public.branches TO swiftpress_bw_cost_owner;

GRANT SELECT (code, display_name)
ON public.services TO swiftpress_bw_cost_owner;

-- Direct service predicates keep the dedicated owner independent from the
-- unrelated customer, payment, operations, and Branch Admin policy graph.
CREATE POLICY order_submissions_bw_cost_owner_select
ON public.order_submissions
FOR SELECT
TO swiftpress_bw_cost_owner
USING (service_code = 'bw_print');

CREATE POLICY order_submissions_bw_cost_owner_update
ON public.order_submissions
FOR UPDATE
TO swiftpress_bw_cost_owner
USING (service_code = 'bw_print')
WITH CHECK (service_code = 'bw_print');

CREATE POLICY order_files_bw_cost_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_bw_cost_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'bw_print'
  )
);

CREATE POLICY file_analyses_bw_cost_owner_select
ON public.file_analyses
FOR SELECT
TO swiftpress_bw_cost_owner
USING (service_code = 'bw_print');

CREATE POLICY file_page_analyses_bw_cost_owner_select
ON public.file_page_analyses
FOR SELECT
TO swiftpress_bw_cost_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.file_analyses AS analysis_record
    WHERE analysis_record.id = file_page_analyses.file_analysis_id
      AND analysis_record.service_code = 'bw_print'
  )
);

CREATE POLICY submission_finishing_items_bw_cost_owner_select
ON public.submission_finishing_items
FOR SELECT
TO swiftpress_bw_cost_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = submission_finishing_items.submission_id
      AND submission_record.service_code = 'bw_print'
  )
);

CREATE POLICY submission_cost_items_bw_cost_owner_select
ON public.submission_cost_items
FOR SELECT
TO swiftpress_bw_cost_owner
USING (service_code = 'bw_print');

CREATE POLICY submission_cost_items_bw_cost_owner_insert
ON public.submission_cost_items
FOR INSERT
TO swiftpress_bw_cost_owner
WITH CHECK (service_code = 'bw_print');

CREATE POLICY submission_cost_items_bw_cost_owner_delete
ON public.submission_cost_items
FOR DELETE
TO swiftpress_bw_cost_owner
USING (service_code = 'bw_print');

-- Ownership transfer follows the established temporary SET-membership
-- pattern. Both memberships and temporary schema CREATE are closed below.
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_bw_cost_owner TO swiftpress_registered_order_owner
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

ALTER FUNCTION public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_bw_cost_owner;
ALTER FUNCTION public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_bw_cost_owner;
ALTER FUNCTION public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_bw_cost_owner;

-- The former owner can transfer ownership because it temporarily has SET on
-- the dedicated owner. Move into the new owner before normalizing ACLs so the
-- REVOKE/GRANT operations execute with legitimate function-owner authority.
SET ROLE swiftpress_bw_cost_owner;

REVOKE ALL ON FUNCTION
  public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid),
  public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid),
  public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)
FROM PUBLIC, anon, authenticated, service_role, swiftpress_registered_order_owner;

-- Current source confirms only the Guest wrapper owner directly invokes
-- these engines. Registered wrappers retain their independent frozen bodies.
GRANT EXECUTE ON FUNCTION
  public.get_bw_print_cost_preview_engine(uuid,uuid,uuid,uuid),
  public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid),
  public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)
TO swiftpress_function_owner;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
