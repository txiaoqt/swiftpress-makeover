BEGIN;

DO $bridge$
DECLARE
  v_throttle regprocedure := pg_catalog.to_regprocedure(
    'public.throttle_branch_admin_claim_verification()'
  );
  v_owner text;
BEGIN
  IF v_throttle IS NULL THEN
    RAISE EXCEPTION
      'Expected function public.throttle_branch_admin_claim_verification() does not exist';
  END IF;

  SELECT pg_catalog.pg_get_userbyid(function_record.proowner)
  INTO v_owner
  FROM pg_catalog.pg_proc AS function_record
  WHERE function_record.oid = v_throttle;

  IF v_owner IS DISTINCT FROM 'postgres' THEN
    RAISE EXCEPTION
      'Expected public.throttle_branch_admin_claim_verification() owner postgres, found %',
      v_owner;
  END IF;
END;
$bridge$;

GRANT EXECUTE ON FUNCTION public.throttle_branch_admin_claim_verification()
TO swiftpress_registered_order_owner WITH GRANT OPTION;

COMMIT;
