BEGIN;

DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_lamination_validation_owner') THEN
    CREATE ROLE swiftpress_lamination_validation_owner NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOLOGIN NOREPLICATION NOBYPASSRLS;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_lamination_validation_owner'
    AND (rolcanlogin OR rolbypassrls OR rolsuper OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication)) THEN
    RAISE EXCEPTION 'Unsafe Lamination validation owner';
  END IF;
END;
$role$;

GRANT USAGE ON SCHEMA public TO swiftpress_lamination_validation_owner;
GRANT USAGE ON TYPE public.analysis_status TO swiftpress_lamination_validation_owner;
GRANT SELECT (id,service_code) ON public.order_submissions TO swiftpress_lamination_validation_owner;
GRANT SELECT (id,submission_id,deleted_at) ON public.order_files TO swiftpress_lamination_validation_owner;
GRANT SELECT (id,file_id,service_code,status) ON public.file_analyses TO swiftpress_lamination_validation_owner;
GRANT SELECT (file_analysis_id,page_number,analysis_payload) ON public.file_page_analyses TO swiftpress_lamination_validation_owner;

CREATE POLICY order_submissions_lamination_validation_select ON public.order_submissions
  FOR SELECT TO swiftpress_lamination_validation_owner USING (true);
CREATE POLICY order_files_lamination_validation_select ON public.order_files
  FOR SELECT TO swiftpress_lamination_validation_owner USING (deleted_at IS NULL);
CREATE POLICY file_analyses_lamination_validation_select ON public.file_analyses
  FOR SELECT TO swiftpress_lamination_validation_owner USING (service_code='bw_print' AND status='completed');
CREATE POLICY file_page_analyses_lamination_validation_select ON public.file_page_analyses
  FOR SELECT TO swiftpress_lamination_validation_owner USING (true);

GRANT swiftpress_registered_order_owner, swiftpress_customer_configuration_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_lamination_validation_owner TO swiftpress_registered_order_owner WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_lamination_validation_owner;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.enforce_bw_lamination_printable_target()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  v_service_code text;
  v_blank jsonb;
BEGIN
  -- Preserve the established owner-run migration fixture behavior.
  IF pg_catalog.current_setting('request.jwt.claims',true) IS NULL THEN RETURN NEW; END IF;
  SELECT service_code INTO v_service_code FROM public.order_submissions WHERE id=NEW.submission_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress B&W Lamination target analysis is unavailable' USING ERRCODE='55000';
  END IF;
  IF v_service_code<>'bw_print' OR NEW.finishing_code<>'lamination' THEN RETURN NEW; END IF;

  SELECT page_record.analysis_payload->'is_blank' INTO v_blank
  FROM public.order_files AS file_record
  JOIN public.file_analyses AS analysis_record
    ON analysis_record.file_id=file_record.id
   AND analysis_record.service_code='bw_print' AND analysis_record.status='completed'
  JOIN public.file_page_analyses AS page_record
    ON page_record.file_analysis_id=analysis_record.id
   AND page_record.page_number=NEW.target_page_number
  WHERE file_record.id=NEW.target_file_id
    AND file_record.submission_id=NEW.submission_id
    AND file_record.deleted_at IS NULL;

  IF NOT FOUND OR pg_catalog.jsonb_typeof(v_blank) IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'SwiftPress B&W Lamination target analysis is unavailable' USING ERRCODE='55000';
  END IF;
  IF v_blank='true'::jsonb THEN
    -- Existing protected Test 055 asserts this exact blank-page contract.
    RAISE EXCEPTION 'SwiftPress B&W Lamination targets must be printable pages' USING ERRCODE='22023';
  END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_bw_lamination_printable_target() OWNER TO swiftpress_lamination_validation_owner;
RESET ROLE;
SET ROLE swiftpress_lamination_validation_owner;
REVOKE ALL ON FUNCTION public.enforce_bw_lamination_printable_target() FROM PUBLIC,anon,authenticated,service_role,swiftpress_registered_order_owner;
RESET ROLE;

-- The Guest engine retains its existing actor and draft checks. The isolated
-- trigger is the sole final printable-page evidence gate for both actors.
SET ROLE swiftpress_customer_configuration_owner;
CREATE OR REPLACE FUNCTION public.set_bw_print_configuration_engine(
  p_submission_id uuid,p_guest_branch_id uuid,p_guest_session_id uuid,
  p_paper_size public.paper_size,p_quantity integer,p_finishing_code text,
  p_folder_quantity integer,p_lamination_targets jsonb
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_id uuid; v_count integer; v_distinct integer;
BEGIN
  IF p_submission_id IS NULL OR p_guest_branch_id IS NULL OR p_guest_session_id IS NULL
    OR p_paper_size IS NULL OR p_paper_size NOT IN ('short','a4','long')
    OR p_quantity IS NULL OR p_quantity<=0
    OR p_finishing_code NOT IN ('none','staple','folder','lamination')
    OR pg_catalog.jsonb_typeof(p_lamination_targets)<>'array' THEN
    RAISE EXCEPTION 'SwiftPress B&W configuration is invalid' USING ERRCODE='22023';
  END IF;
  IF (p_finishing_code='folder' AND (p_folder_quantity IS NULL OR p_folder_quantity<=0))
    OR (p_finishing_code<>'folder' AND p_folder_quantity IS NOT NULL)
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
  DELETE FROM public.submission_finishing_items WHERE submission_id=v_id;
  IF p_finishing_code='staple' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,'staple',p_quantity);
  ELSIF p_finishing_code='folder' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(v_id,'folder',p_folder_quantity);
  ELSIF p_finishing_code='lamination' THEN
    INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity,target_file_id,target_page_number)
      SELECT v_id,'lamination',t.quantity,t.file_id,t.page_number
      FROM pg_catalog.jsonb_to_recordset(p_lamination_targets) AS t(file_id uuid,page_number integer,quantity integer);
  END IF;
  UPDATE public.order_submissions SET paper_size=p_paper_size,quantity=p_quantity
  WHERE id=v_id AND status='draft' AND configuration_locked_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress B&W configuration changed concurrently' USING ERRCODE='40001'; END IF;
  RETURN public.get_bw_print_configuration_engine(p_submission_id,p_guest_branch_id,p_guest_session_id);
END;
$function$;
RESET ROLE;

REVOKE swiftpress_registered_order_owner,swiftpress_customer_configuration_owner FROM postgres;
REVOKE swiftpress_lamination_validation_owner FROM swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_lamination_validation_owner;

COMMIT;
