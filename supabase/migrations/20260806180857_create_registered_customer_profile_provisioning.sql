BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-customer profile provisioning foundation.
--
-- This migration provisions public.profiles rows for approved
-- self-service Registered Customer signups created through:
--   - email/password registration carrying the approved
--     customer marker and a nonblank full name; or
--   - Google OAuth, identified through trusted app metadata.
--
-- The function always relies on the existing public.profiles
-- defaults for:
--   - role = customer
--   - branch_id = NULL
--   - is_active = true
--
-- This migration intentionally does not:
--   - create a new table, enum, or column
--   - provision Branch Admin or Super Admin profiles
--   - accept role, branch, or activation values from metadata
--   - configure Google OAuth in Supabase
--   - implement application pages or callback routes
--   - enable Row Level Security or create policies
--   - modify any completed migration or permanent test
-- ============================================================

GRANT USAGE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT INSERT (
  id,
  full_name
)
ON TABLE public.profiles
TO swiftpress_function_owner;

CREATE FUNCTION public.provision_registered_customer_profile()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_is_email_customer boolean;
  v_is_google_customer boolean;
  v_full_name text;
BEGIN
  v_is_email_customer :=
    COALESCE(
      NEW.raw_user_meta_data
        ->> 'swiftpress_account_type',
      ''
    ) = 'customer';

  v_is_google_customer :=
    COALESCE(
      NEW.raw_app_meta_data ->> 'provider',
      ''
    ) = 'google';

  IF NOT v_is_email_customer
     AND NOT v_is_google_customer THEN
    RETURN NEW;
  END IF;

  IF pg_catalog.jsonb_typeof(
    NEW.raw_user_meta_data -> 'full_name'
  ) = 'string' THEN
    v_full_name := pg_catalog.btrim(
      NEW.raw_user_meta_data ->> 'full_name'
    );
  END IF;

  IF (
    v_full_name IS NULL
    OR v_full_name = ''
  )
  AND v_is_google_customer
  AND pg_catalog.jsonb_typeof(
    NEW.raw_user_meta_data -> 'name'
  ) = 'string' THEN
    v_full_name := pg_catalog.btrim(
      NEW.raw_user_meta_data ->> 'name'
    );
  END IF;

  IF (
    v_full_name IS NULL
    OR v_full_name = ''
  )
  AND v_is_google_customer
  AND NEW.email IS NOT NULL
  AND pg_catalog.strpos(NEW.email, '@') > 1 THEN
    v_full_name := pg_catalog.btrim(
      pg_catalog.split_part(
        NEW.email,
        '@',
        1
      )
    );
  END IF;

  IF v_full_name IS NULL
     OR v_full_name = '' THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE =
        'Registered customer signup requires a nonblank full name';
  END IF;

  INSERT INTO public.profiles (
    id,
    full_name
  )
  VALUES (
    NEW.id,
    v_full_name
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$function$;

REVOKE ALL
ON FUNCTION public.provision_registered_customer_profile()
FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION
  public.provision_registered_customer_profile() IS
  'Creates the least-privileged SwiftPress customer profile for approved email/password or Google self-service signups.';

CREATE TRIGGER
  provision_registered_customer_profile_after_auth_insert
AFTER INSERT
ON auth.users
FOR EACH ROW
EXECUTE FUNCTION
  public.provision_registered_customer_profile();

-- PostgreSQL requires the new owner to have CREATE on the
-- containing schema during ownership transfer and requires the
-- migration executor to be able to SET ROLE to that owner.
-- Both authorities are temporary and are revoked before commit.

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.provision_registered_customer_profile()
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;