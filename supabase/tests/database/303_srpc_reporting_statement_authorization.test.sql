BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

SELECT ok(EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.branch_inventory'::regclass
  AND polname='branch_inventory_sa5_reporting_view_select' AND polcmd='r' AND polpermissive
  AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polwithcheck IS NULL
  AND pg_get_expr(polqual,polrelid) LIKE '%CURRENT_USER%swiftpress_super_admin_reporting_owner%'
  AND pg_get_expr(polqual,polrelid) LIKE '%SELECT is_super_admin()%'),
  'only the existing reporting context gains a statement-local role check');
SELECT is((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc
  WHERE oid='public.get_super_admin_reports(uuid,date,date)'::regprocedure),
  '1f48b8d2e5822421a5999b59380696ce','report calculations and financial classifications are byte-equivalent');
SELECT ok((SELECT provolatile='s' AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND md5(replace(prosrc,chr(13),''))='bb8453efc39f5e4b3d9d00baa546f01e'
  FROM pg_proc WHERE oid='public.is_super_admin()'::regprocedure),
  'existing invoker role helper and statement-snapshot contract remain unchanged');
SELECT ok((SELECT provolatile='s' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND md5(replace(prosrc,chr(13),''))='9ea7f8dc7043c1a898646acc36c20f5a'
  FROM pg_proc WHERE oid='public.current_user_role()'::regprocedure),
  'active-profile lookup and modern/legacy claim precedence remain unchanged');
SELECT ok(has_function_privilege('authenticated','public.get_super_admin_reports(uuid,date,date)','EXECUTE')
  AND NOT has_function_privilege('anon','public.get_super_admin_reports(uuid,date,date)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.get_super_admin_reports(uuid,date,date)','EXECUTE'),
  'report RPC execution ACL remains narrow');
SELECT ok(NOT has_table_privilege('authenticated','public.vw_inventory_status','SELECT')
  AND NOT has_table_privilege('anon','public.vw_inventory_status','SELECT')
  AND NOT has_table_privilege('service_role','public.vw_inventory_status','SELECT'),
  'no direct global inventory view access was added');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.branch_inventory'::regclass),
  'underlying inventory RLS remains enabled');

CREATE TEMP TABLE srpc_report_claims(label text,modern text,legacy text);
INSERT INTO srpc_report_claims VALUES
 ('modern-super',jsonb_build_object('sub',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1),'role','authenticated')::text,''),
 ('legacy-super','',(SELECT id::text FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1)),
 ('modern-customer',jsonb_build_object('sub',(SELECT id FROM public.profiles WHERE role='customer' AND is_active LIMIT 1),'role','authenticated')::text,''),
 ('modern-branch-admin',jsonb_build_object('sub',(SELECT id FROM public.profiles WHERE role='branch_admin' AND is_active LIMIT 1),'role','authenticated')::text,''),
 ('modern-precedes-legacy',jsonb_build_object('sub',(SELECT id FROM public.profiles WHERE role='customer' AND is_active LIMIT 1))::text,
   (SELECT id::text FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1)),
 ('no-identity','{}',''),
 ('missing-profile','{"sub":"00000000-0000-4000-8000-000000303099"}',''),
 ('malformed-subject','{"sub":"not-a-uuid"}',''),
 ('malformed-json','{','');
SELECT ok((SELECT count(*)=3 FROM srpc_report_claims WHERE label IN ('modern-super','modern-customer','modern-branch-admin')
  AND modern::jsonb->>'sub' IS NOT NULL),'real isolated active role fixtures exist');
CREATE TEMP TABLE srpc_report_matrix(phase text,caller text,label text,result text);
CREATE TEMP TABLE srpc_report_metadata AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p
WHERE pronamespace='public'::regnamespace;

-- Independent frozen original predicate, followed by the installed correction.
-- Both execute the real view with its nested table RLS, never a stand-in predicate.
ALTER POLICY branch_inventory_sa5_reporting_view_select ON public.branch_inventory
USING ((CURRENT_USER='swiftpress_super_admin_reporting_owner'::name) AND public.is_super_admin());
DO $matrix$
DECLARE claim record; caller text; result text; phase text;
BEGIN
  FOREACH phase IN ARRAY ARRAY['baseline','candidate'] LOOP
    IF phase='candidate' THEN
      EXECUTE 'ALTER POLICY branch_inventory_sa5_reporting_view_select ON public.branch_inventory
        USING ((CURRENT_USER=''swiftpress_super_admin_reporting_owner''::name) AND (SELECT public.is_super_admin()))';
    END IF;
    FOR claim IN SELECT * FROM srpc_report_claims ORDER BY label LOOP
      PERFORM set_config('request.jwt.claims',claim.modern,true);
      PERFORM set_config('request.jwt.claim.sub',coalesce(claim.legacy,''),true);
      FOREACH caller IN ARRAY ARRAY['swiftpress_super_admin_reporting_owner',
        'swiftpress_registered_order_owner','authenticated','anon','service_role'] LOOP
        EXECUTE format('SET LOCAL ROLE %I',caller);
        BEGIN
          SELECT count(*)::text INTO result FROM public.vw_inventory_status;
        EXCEPTION WHEN OTHERS THEN result:='SQLSTATE:'||SQLSTATE;
        END;
        RESET ROLE;
        INSERT INTO srpc_report_matrix VALUES(phase,caller,claim.label,result);
      END LOOP;
    END LOOP;
  END LOOP;
END;
$matrix$;
SELECT is(c.result,b.result,format('nested RLS and error equivalence: %s / %s',c.caller,c.label))
FROM srpc_report_matrix b JOIN srpc_report_matrix c USING(caller,label)
WHERE b.phase='baseline' AND c.phase='candidate' ORDER BY c.caller,c.label;
-- The same prepared query and physical session must recheck an active profile.
SELECT set_config('request.jwt.claims',(SELECT modern FROM srpc_report_claims WHERE label='modern-super'),true);
PREPARE srpc_report_snapshot_probe AS SELECT public.get_super_admin_reports(NULL,current_date-1,current_date);
SET LOCAL ROLE authenticated;
SELECT lives_ok('EXECUTE srpc_report_snapshot_probe','prepared report initially permits the active Super Admin');
RESET ROLE;
SAVEPOINT srpc_report_revocation;
UPDATE public.profiles SET is_active=false
WHERE id=(SELECT (modern::jsonb->>'sub')::uuid FROM srpc_report_claims WHERE label='modern-super');
SET LOCAL ROLE authenticated;
SELECT throws_ok('EXECUTE srpc_report_snapshot_probe','42501','Active Super Admin required',
  'same prepared query denies the next statement after profile revocation');
RESET ROLE;
ROLLBACK TO SAVEPOINT srpc_report_revocation;
SET LOCAL ROLE authenticated;
SELECT lives_ok('EXECUTE srpc_report_snapshot_probe','same prepared query sees restored active authority');
RESET ROLE;
DEALLOCATE srpc_report_snapshot_probe;
SELECT ok(NOT EXISTS(SELECT 1 FROM srpc_report_metadata b FULL JOIN
 (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace) a USING(oid)
 WHERE b.metadata IS DISTINCT FROM a.metadata),'no production helper, calculation or RPC metadata changed');
SELECT ok((SELECT count(*)=10 AND bool_and(provolatile='s' AND NOT prosecdef)
 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_srpc_rls_%'),
 'the original atomic three-migration snapshot correction remains intact');
SELECT * FROM finish();
ROLLBACK;
