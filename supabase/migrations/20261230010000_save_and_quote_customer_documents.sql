-- Compose existing customer-only RPCs under the caller's permissions.
-- The setter locks the submission through calculation and transaction commit.
CREATE FUNCTION public.save_and_quote_customer_document(
  p_submission_id uuid,
  p_service text,
  p_paper_size public.paper_size,
  p_quantity integer,
  p_paper_stock public.colored_paper_stock DEFAULT NULL,
  p_finishing_code text DEFAULT 'none',
  p_folder_quantity integer DEFAULT NULL,
  p_lamination_targets jsonb DEFAULT '[]'::jsonb,
  p_book_title_line_count smallint DEFAULT NULL,
  p_book_name_count smallint DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  configuration jsonb;
  quote jsonb;
BEGIN
  CASE p_service
    WHEN 'bw_print' THEN
      configuration := public.set_registered_customer_bw_print_configuration(
        p_submission_id, p_paper_size, p_quantity, p_finishing_code, p_folder_quantity, p_lamination_targets);
    WHEN 'colored_print' THEN
      configuration := public.set_registered_customer_colored_print_configuration(
        p_submission_id, p_paper_size, p_paper_stock, p_quantity, p_finishing_code, p_folder_quantity, p_lamination_targets);
    WHEN 'book_binding' THEN
      PERFORM public.set_registered_customer_book_binding_configuration(
        p_submission_id, p_paper_size, p_quantity, p_book_title_line_count, p_book_name_count);
      configuration := public.get_registered_customer_book_binding_preferences(p_submission_id);
    ELSE
      RAISE EXCEPTION 'Unsupported document service' USING ERRCODE = '22023';
  END CASE;

  BEGIN
    CASE p_service
      WHEN 'bw_print' THEN quote := public.calculate_registered_customer_bw_print_cost(p_submission_id);
      WHEN 'colored_print' THEN quote := public.calculate_registered_customer_colored_print_cost(p_submission_id);
      WHEN 'book_binding' THEN quote := public.calculate_registered_customer_book_binding_cost(p_submission_id);
    END CASE;
  EXCEPTION WHEN transaction_rollback THEN RAISE;
  WHEN OTHERS THEN
    -- A valid configuration may be saved while file analysis is unfinished.
    IF SQLSTATE <> '55000' OR SQLERRM <> (CASE p_service
        WHEN 'bw_print' THEN 'SwiftPress B&W analysis is incomplete'
        WHEN 'colored_print' THEN 'SwiftPress Colored analysis is incomplete'
        ELSE 'SwiftPress Book Binding analysis is incomplete' END) THEN
      -- Roll back only pricing changes. Preserve the original saved-but-unpriced
      -- outcome and never expose internal error text to the browser.
      RETURN jsonb_build_object('configuration', configuration, 'pending', false,
                                'quote', NULL, 'pricing_error', SQLSTATE);
    END IF;
    RETURN jsonb_build_object('configuration', configuration, 'pending', true, 'quote', NULL);
  END;
  RETURN jsonb_build_object('configuration', configuration, 'pending', false, 'quote', quote);
END;
$function$;

REVOKE ALL ON FUNCTION public.save_and_quote_customer_document(
  uuid,text,public.paper_size,integer,public.colored_paper_stock,text,integer,jsonb,smallint,smallint
) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.save_and_quote_customer_document(
  uuid,text,public.paper_size,integer,public.colored_paper_stock,text,integer,jsonb,smallint,smallint
) TO authenticated;
