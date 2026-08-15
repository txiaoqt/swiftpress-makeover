BEGIN;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;

GRANT EXECUTE ON FUNCTION
  public.current_profile_id(), public.current_user_role(),
  public.can_access_branch(uuid), public.is_branch_admin_for(uuid)
TO swiftpress_registered_order_owner;

RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

COMMIT;
