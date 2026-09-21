BEGIN;

REVOKE GRANT OPTION FOR EXECUTE
ON FUNCTION public.throttle_branch_admin_claim_verification()
FROM swiftpress_registered_order_owner
CASCADE;

COMMIT;
