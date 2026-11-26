-- Additive reporting correction after the atomic 200000/201000/202000 bundle.
-- Only the row-independent STABLE role check becomes a statement-local InitPlan.
-- No role/claim cache, helper change, report rewrite, grant or policy consolidation.
BEGIN;
SET LOCAL search_path = pg_catalog;

CREATE TEMP TABLE srpc_report_functions ON COMMIT DROP AS
SELECT oid, to_jsonb(p) AS metadata FROM pg_proc p
WHERE pronamespace = 'public'::regnamespace;
CREATE TEMP TABLE srpc_report_policies ON COMMIT DROP AS
SELECT oid, to_jsonb(p) AS metadata FROM pg_policy p;

DO $guard$
BEGIN
  IF (SELECT count(*) FROM supabase_migrations.schema_migrations) <> 321
     OR (SELECT max(version) FROM supabase_migrations.schema_migrations) <> '20261201202000'
     OR (SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace
         AND proname LIKE 'swiftpress_srpc_rls_%' AND provolatile='s' AND NOT prosecdef) <> 10 THEN
    RAISE EXCEPTION 'Install and verify the atomic three-migration SRPC bundle first';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policy WHERE polrelid='public.branch_inventory'::regclass
      AND polname='branch_inventory_sa5_reporting_view_select'
      AND polcmd='r' AND polpermissive
      AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid]
      AND polwithcheck IS NULL
      AND pg_get_expr(polqual,polrelid)=
        '((CURRENT_USER = ''swiftpress_super_admin_reporting_owner''::name) AND public.is_super_admin())'
  ) THEN
    RAISE EXCEPTION 'Reporting inventory policy drift; stop before correction';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.is_super_admin()'::regprocedure
      AND provolatile='s' AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND md5(replace(prosrc,chr(13),''))='bb8453efc39f5e4b3d9d00baa546f01e')
     OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.current_user_role()'::regprocedure
      AND provolatile='s' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND md5(replace(prosrc,chr(13),''))='9ea7f8dc7043c1a898646acc36c20f5a')
     OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure
      AND provolatile='s' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND md5(replace(prosrc,chr(13),''))='1f48b8d2e5822421a5999b59380696ce') THEN
    RAISE EXCEPTION 'Reporting authorization or calculation contract drift';
  END IF;
END;
$guard$;

ALTER POLICY branch_inventory_sa5_reporting_view_select ON public.branch_inventory
USING ((CURRENT_USER = 'swiftpress_super_admin_reporting_owner'::name)
       AND (SELECT public.is_super_admin()));

DO $preserve$
BEGIN
  IF EXISTS (
    SELECT 1 FROM srpc_report_functions b
    FULL JOIN (SELECT oid,to_jsonb(p) AS metadata FROM pg_proc p
               WHERE pronamespace='public'::regnamespace) a USING (oid)
    WHERE b.metadata IS DISTINCT FROM a.metadata
  ) THEN RAISE EXCEPTION 'Protected function metadata changed'; END IF;
  IF EXISTS (
    SELECT 1 FROM srpc_report_policies b
    FULL JOIN (SELECT oid,to_jsonb(p) AS metadata FROM pg_policy p) a USING (oid)
    WHERE (CASE WHEN b.metadata->>'polname'='branch_inventory_sa5_reporting_view_select'
                 AND b.metadata->>'polrelid'=('public.branch_inventory'::regclass::oid)::text
                THEN b.metadata-'polqual' ELSE b.metadata END)
      IS DISTINCT FROM
          (CASE WHEN b.metadata->>'polname'='branch_inventory_sa5_reporting_view_select'
                 AND b.metadata->>'polrelid'=('public.branch_inventory'::regclass::oid)::text
                THEN a.metadata-'polqual' ELSE a.metadata END)
  ) THEN RAISE EXCEPTION 'Unapproved policy metadata changed'; END IF;
END;
$preserve$;
COMMIT;
