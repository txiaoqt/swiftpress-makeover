BEGIN;

-- Include the canonical persisted order branch in the customer-safe history
-- projection. Customer history remains scoped only by order ownership; the
-- selected ordering branch is intentionally not part of this function.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_orders()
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
    RAISE EXCEPTION
      'SwiftPress orders require an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', order_record.id,
        'order_reference', order_record.order_reference,
        'service_display_name', order_record.service_display_name_snapshot,
        'branch_name', branch_record.name,
        'status', order_record.status,
        'total_amount', order_record.total_amount,
        'total_pages', order_record.total_pages,
        'created_at', order_record.created_at,
        'earliest_ready_at', estimate_record.earliest_ready_at,
        'estimate_status', estimate_record.status
      )
      ORDER BY order_record.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.orders AS order_record
  JOIN public.branches AS branch_record
    ON branch_record.id = order_record.branch_id
  LEFT JOIN public.order_estimates AS estimate_record
    ON estimate_record.order_id = order_record.id
  WHERE order_record.customer_id = public.current_profile_id()
    AND order_record.order_type = 'registered';

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_registered_customer_orders()
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.get_registered_customer_orders()
TO authenticated;

RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

COMMIT;
