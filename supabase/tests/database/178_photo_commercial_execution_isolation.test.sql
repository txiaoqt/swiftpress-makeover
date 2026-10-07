BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SET LOCAL statement_timeout = '5s';

SELECT extensions.plan(43);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'Photo commercial isolation creates no application table'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
      AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
      AND NOT rolbypassrls
   FROM pg_catalog.pg_roles WHERE rolname = 'swiftpress_photo_cost_owner'),
  'Photo commercial owner has every required safe role attribute'
);

SELECT extensions.ok(
  NOT pg_catalog.has_schema_privilege('swiftpress_photo_cost_owner', 'public', 'CREATE')
  AND NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_auth_members
    WHERE (roleid = 'swiftpress_photo_cost_owner'::regrole
           OR member = 'swiftpress_photo_cost_owner'::regrole)
      AND (inherit_option OR set_option OR member <> 'postgres'::regrole
           OR NOT admin_option OR grantor <> 'supabase_admin'::regrole)
  ),
  'Photo owner retains no schema CREATE or unsafe membership'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
  ) AND proowner = 'swiftpress_photo_cost_owner'::regrole),
  3::bigint,
  'exactly the three Photo commercial engines use the Photo owner'
);

SELECT extensions.ok(
  (SELECT bool_and(proowner <> 'swiftpress_photo_cost_owner'::regrole)
   FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text)'::regprocedure
  )),
  'Photo configuration engines remain outside the commercial owner'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_registered_customer_photo_print_cost_preview(uuid)'::regprocedure,
    'public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,
    'public.proceed_registered_customer_photo_print_submission(uuid)'::regprocedure
  ) AND proowner = 'swiftpress_registered_order_owner'::regrole),
  3::bigint,
  'Registered Photo wrappers retain the Registered order owner'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_guest_photo_print_cost_preview(uuid,text,uuid)'::regprocedure,
    'public.calculate_guest_photo_print_cost(uuid,text,uuid)'::regprocedure,
    'public.proceed_guest_photo_print_submission(uuid,text,uuid)'::regprocedure
  ) AND proowner = 'swiftpress_function_owner'::regrole),
  3::bigint,
  'Guest Photo wrappers retain the function owner'
);

SELECT extensions.ok(
  (SELECT bool_and(prosecdef AND proconfig @> ARRAY['search_path=pg_catalog'])
   FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
  )),
  'Photo engines remain SECURITY DEFINER with safe search_path'
);

SELECT extensions.ok(
  (SELECT provolatile = 's' FROM pg_catalog.pg_proc WHERE oid =
    'public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND (SELECT bool_and(provolatile = 'v') FROM pg_catalog.pg_proc WHERE oid IN (
    'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
  )),
  'Photo preview remains STABLE and calculate/Proceed remain VOLATILE'
);

SELECT extensions.ok(
  (SELECT bool_and(proconfig @> ARRAY['statement_timeout=60s'])
   FROM pg_catalog.pg_proc WHERE oid IN (
    'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
    'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
  )),
  'Photo calculate and Proceed engines retain the 60-second timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
    ) AS a
    WHERE p.oid IN (
      'public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    ) AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute Photo commercial engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM (VALUES ('anon'::name),('authenticated'::name),('service_role'::name)) AS r(role_name)
    CROSS JOIN (VALUES
      ('public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS e(signature)
    WHERE pg_catalog.has_function_privilege(r.role_name, e.signature, 'EXECUTE')
  ),
  'anon authenticated and service_role cannot execute Photo engines'
);

SELECT extensions.ok(
  (SELECT bool_and(
    pg_catalog.has_function_privilege('swiftpress_function_owner', signature, 'EXECUTE')
    AND pg_catalog.has_function_privilege('swiftpress_registered_order_owner', signature, 'EXECUTE'))
   FROM (VALUES
    ('public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
    ('public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
    ('public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS e(signature)),
  'both protected wrapper owners can execute all Photo engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc AS p
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
    ) AS a
    WHERE p.oid IN (
      'public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    ) AND a.privilege_type = 'EXECUTE' AND a.grantee NOT IN (
      'swiftpress_photo_cost_owner'::regrole,
      'swiftpress_function_owner'::regrole,
      'swiftpress_registered_order_owner'::regrole
    )
  ),
  'Photo engine ACL contains only the owner and two protected wrapper owners'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_policy
    WHERE 'swiftpress_photo_cost_owner'::regrole = ANY(polroles)
      AND lower(COALESCE(pg_catalog.pg_get_expr(polqual,polrelid),'') || ' ' ||
                COALESCE(pg_catalog.pg_get_expr(polwithcheck,polrelid),'')) ~
          'current_profile_id|current_user_role|can_access_branch|swiftpress_is_service_role_request|validate_guest_access_token|auth\\.'
  ),
  'Photo policies contain no actor JWT Guest-token or service-role helper expansion'
);

SELECT extensions.ok(
  NOT pg_catalog.has_table_privilege('anon','public.file_analyses','SELECT')
  AND NOT pg_catalog.has_table_privilege('authenticated','public.submission_cost_items','SELECT')
  AND NOT pg_catalog.has_table_privilege('service_role','public.submission_cost_items','INSERT'),
  'Photo isolation adds no API raw-table grants'
);

SELECT extensions.ok(
  (SELECT bool_and(relrowsecurity) FROM pg_catalog.pg_class WHERE oid IN (
    'public.order_submissions'::regclass,
    'public.order_files'::regclass,
    'public.file_analyses'::regclass,
    'public.submission_cost_items'::regclass,
    'public.inventory_usage_rules'::regclass
  )),
  'RLS remains enabled on protected Photo commercial tables'
);

SELECT extensions.ok(
  (SELECT bool_and(pg_catalog.pg_get_functiondef(signature) LIKE '%' || target || '%')
   FROM (VALUES
    ('public.get_registered_customer_photo_print_cost_preview(uuid)'::regprocedure,'get_photo_print_cost_preview_engine'),
    ('public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure,'calculate_photo_print_cost_engine'),
    ('public.proceed_registered_customer_photo_print_submission(uuid)'::regprocedure,'proceed_photo_print_submission_engine')
   ) AS w(signature,target)),
  'Registered Photo wrappers delegate to matching Photo engines'
);

SELECT extensions.ok(
  (SELECT bool_and(lower(pg_catalog.pg_get_functiondef(signature)) !~
    'from public\\.(order_submissions|order_files|file_analyses|submission_cost_items|inventory_usage_rules|photo_print_options|photo_print_rates)')
   FROM (VALUES
    ('public.get_registered_customer_photo_print_cost_preview(uuid)'::regprocedure),
    ('public.calculate_registered_customer_photo_print_cost(uuid)'::regprocedure),
    ('public.proceed_registered_customer_photo_print_submission(uuid)'::regprocedure)
   ) AS w(signature)),
  'Registered Photo wrappers contain no direct commercial-table scans'
);

SELECT extensions.ok(
  (SELECT bool_and(prosrc LIKE '%validate_guest_access_token%')
   FROM pg_catalog.pg_proc WHERE oid IN (
    'public.get_guest_photo_print_cost_preview(uuid,text,uuid)'::regprocedure,
    'public.calculate_guest_photo_print_cost(uuid,text,uuid)'::regprocedure,
    'public.proceed_guest_photo_print_submission(uuid,text,uuid)'::regprocedure
  )),
  'Guest Photo wrappers retain Guest access-token validation'
);

SELECT extensions.ok(
  (SELECT lower(pg_catalog.pg_get_expr(polqual,polrelid)) LIKE '%order_files%'
      AND lower(pg_catalog.pg_get_expr(polqual,polrelid)) LIKE '%order_submissions%'
      AND lower(pg_catalog.pg_get_expr(polqual,polrelid)) NOT LIKE '%file_analyses.service_code%'
   FROM pg_catalog.pg_policy
   WHERE polname = 'file_analyses_photo_cost_owner_select'),
  'Photo owner sees any analysis attached through the Photo submission/file relationship'
);

SELECT extensions.ok(
  (SELECT NOT rolbypassrls FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_photo_cost_owner'),
  'Photo commercial owner has no BYPASSRLS'
);

INSERT INTO public.branches(id,name,address,is_active) VALUES
  ('00000000-0000-4000-8000-000000178001','Photo Isolation 178','QA 178',true),
  ('00000000-0000-4000-8000-000000178002','Other Photo Isolation 178','Other QA 178',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000178001' OR id='00000000-0000-4000-8000-000000178002';

INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
  ('00000000-0000-4000-8000-000000178011','authenticated','authenticated','photo-owner-178@example.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000178012','authenticated','authenticated','photo-other-178@example.invalid','',now(),'{}','{}',now(),now());

INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-4000-8000-000000178011','Photo Owner 178','customer',NULL,true),
  ('00000000-0000-4000-8000-000000178012','Photo Other 178','customer',NULL,true);

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,branch_locked_at) VALUES
  ('00000000-0000-4000-8000-000000178101','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','photo_print','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178102','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178012','photo_print','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178103','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','book_binding','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178104','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','photo_print','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178105','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','photo_print','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178106','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','photo_print','registered','draft',1,now()),
  ('00000000-0000-4000-8000-000000178107','00000000-0000-4000-8000-000000178001','00000000-0000-4000-8000-000000178011','photo_print','registered','draft',1,now());

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,original_bucket,original_object_path,validation_status) VALUES
  ('00000000-0000-4000-8000-000000178201','00000000-0000-4000-8000-000000178101',1,'registered','Portrait 178.jpg','image/jpeg','jpg',4096,repeat('a',64),'order-files','test/178/registered.jpg','valid'),
  ('00000000-0000-4000-8000-000000178207','00000000-0000-4000-8000-000000178106',1,'registered','Unexpected Analysis.jpg','image/jpeg','jpg',4096,repeat('d',64),'order-files','test/178/analysis.jpg','valid'),
  ('00000000-0000-4000-8000-000000178208','00000000-0000-4000-8000-000000178107',1,'registered','Invalid Photo.pdf','application/pdf','pdf',4096,repeat('e',64),'order-files','test/178/invalid.pdf','valid');

ALTER TABLE public.order_files DISABLE TRIGGER validate_service_file_limit;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,original_bucket,original_object_path,validation_status) VALUES
  ('00000000-0000-4000-8000-000000178205','00000000-0000-4000-8000-000000178105',1,'registered','Multiple One.jpg','image/jpeg','jpg',4096,repeat('b',64),'order-files','test/178/multiple-1.jpg','valid'),
  ('00000000-0000-4000-8000-000000178206','00000000-0000-4000-8000-000000178105',2,'registered','Multiple Two.png','image/png','png',4096,repeat('c',64),'order-files','test/178/multiple-2.png','valid');
ALTER TABLE public.order_files ENABLE TRIGGER validate_service_file_limit;

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000178011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT extensions.lives_ok(
  $$SELECT public.set_registered_customer_photo_print_configuration('00000000-0000-4000-8000-000000178101','package','package_2x2',NULL,3,'["formal_attire"]',NULL)$$,
  'Registered Photo accepts the established 2x2 quantity-three Formal Attire fixture'
);
RESET ROLE;

UPDATE public.order_submissions AS target
SET photo_option_id = source.photo_option_id,
    photo_material = source.photo_material,
    quantity = source.quantity,
    calculation_snapshot = pg_catalog.jsonb_build_object(
      'draft_photo_configuration',
      source.calculation_snapshot->'draft_photo_configuration'
    )
FROM public.order_submissions AS source
WHERE source.id = '00000000-0000-4000-8000-000000178101'
  AND target.id IN (
    '00000000-0000-4000-8000-000000178104',
    '00000000-0000-4000-8000-000000178105',
    '00000000-0000-4000-8000-000000178106',
    '00000000-0000-4000-8000-000000178107'
  );

INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,total_pages,summary,started_at,completed_at)
VALUES ('00000000-0000-4000-8000-000000178301','00000000-0000-4000-8000-000000178207','bw_print','completed','unexpected-178',1,'{}',now(),now());

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $guests$
DECLARE
  v_owner_session uuid; v_owner_token text; v_owner_submission uuid;
  v_same_session uuid; v_same_token text;
  v_other_session uuid; v_other_token text;
  v_expired_submission uuid;
BEGIN
  SELECT session_id,access_token INTO v_owner_session,v_owner_token
  FROM public.create_guest_session('00000000-0000-4000-8000-000000178001');
  SELECT session_id,access_token INTO v_same_session,v_same_token
  FROM public.create_guest_session('00000000-0000-4000-8000-000000178001');
  SELECT session_id,access_token INTO v_other_session,v_other_token
  FROM public.create_guest_session('00000000-0000-4000-8000-000000178002');
  v_owner_submission := public.create_guest_submission(v_owner_session,v_owner_token,'photo_print');
  v_expired_submission := public.create_guest_submission(v_owner_session,v_owner_token,'photo_print');
  PERFORM pg_catalog.set_config('swiftpress.test178_owner_session',v_owner_session::text,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_owner_token',v_owner_token,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_owner_submission',v_owner_submission::text,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_same_session',v_same_session::text,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_same_token',v_same_token,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_other_session',v_other_session::text,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_other_token',v_other_token,true);
  PERFORM pg_catalog.set_config('swiftpress.test178_expired_submission',v_expired_submission::text,true);
END;
$guests$;
RESET ROLE;

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,original_bucket,original_object_path,validation_status)
VALUES ('00000000-0000-4000-8000-000000178209',current_setting('swiftpress.test178_owner_submission')::uuid,1,'walk_in_temporary','Guest Portrait 178.jpg','image/jpeg','jpg',4096,repeat('f',64),'order-files','test/178/guest.jpg','valid');

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT extensions.lives_ok(
  $$SELECT public.set_guest_photo_print_configuration(current_setting('swiftpress.test178_owner_session')::uuid,current_setting('swiftpress.test178_owner_token'),current_setting('swiftpress.test178_owner_submission')::uuid,'package','package_2x2',NULL,3,'["formal_attire"]',NULL)$$,
  'Guest Photo accepts the equivalent established package fixture'
);
RESET ROLE;

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000178011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT extensions.is(
  (public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178101')->>'total_amount')::numeric,
  170.00::numeric,
  'Registered Photo calculate completes under five seconds at PHP 170.00'
);
SELECT extensions.is(
  (public.get_registered_customer_photo_print_cost_preview('00000000-0000-4000-8000-000000178101')->>'total_amount')::numeric,
  170.00::numeric,
  'Registered Photo preview preserves the exact established result'
);
SELECT extensions.lives_ok(
  $$SELECT public.proceed_registered_customer_photo_print_submission('00000000-0000-4000-8000-000000178101')$$,
  'Registered Photo Proceed succeeds'
);
SELECT extensions.lives_ok(
  $$SELECT public.proceed_registered_customer_photo_print_submission('00000000-0000-4000-8000-000000178101')$$,
  'Repeated Registered Photo Proceed remains idempotent'
);
RESET ROLE;
SELECT extensions.is(
  (SELECT count(*) FROM public.submission_cost_items WHERE submission_id='00000000-0000-4000-8000-000000178101'),
  2::bigint,
  'Repeated Registered Photo Proceed creates no duplicate base/add-on items'
);
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178102')$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Registered Photo rejects another customer submission'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost(current_setting('swiftpress.test178_owner_submission')::uuid)$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Registered Photo wrapper cannot operate on a Guest submission'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178103')$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Registered Photo rejects a wrong-service submission'
);
RESET ROLE;

SELECT pg_catalog.set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT extensions.is(
  (public.calculate_guest_photo_print_cost(current_setting('swiftpress.test178_owner_session')::uuid,current_setting('swiftpress.test178_owner_token'),current_setting('swiftpress.test178_owner_submission')::uuid)->>'total_amount')::numeric,
  170.00::numeric,
  'Guest Photo calculate completes under five seconds at the same PHP 170.00'
);
SELECT extensions.is(
  (public.get_guest_photo_print_cost_preview(current_setting('swiftpress.test178_owner_session')::uuid,current_setting('swiftpress.test178_owner_token'),current_setting('swiftpress.test178_owner_submission')::uuid)->>'total_amount')::numeric,
  170.00::numeric,
  'Guest Photo preview preserves the authoritative result'
);
SELECT extensions.lives_ok(
  $$SELECT public.proceed_guest_photo_print_submission(current_setting('swiftpress.test178_owner_session')::uuid,current_setting('swiftpress.test178_owner_token'),current_setting('swiftpress.test178_owner_submission')::uuid)$$,
  'Guest Photo Proceed succeeds'
);
SELECT extensions.lives_ok(
  $$SELECT public.proceed_guest_photo_print_submission(current_setting('swiftpress.test178_owner_session')::uuid,current_setting('swiftpress.test178_owner_token'),current_setting('swiftpress.test178_owner_submission')::uuid)$$,
  'Repeated Guest Photo Proceed remains idempotent'
);
RESET ROLE;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_function_owner;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_photo_print_cost_engine(current_setting('swiftpress.test178_owner_submission')::uuid,NULL,current_setting('swiftpress.test178_same_session')::uuid,'00000000-0000-4000-8000-000000178001')$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Photo engine rejects a wrong Guest session'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_photo_print_cost_engine(current_setting('swiftpress.test178_owner_submission')::uuid,NULL,current_setting('swiftpress.test178_other_session')::uuid,'00000000-0000-4000-8000-000000178002')$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Photo engine rejects a wrong Guest branch'
);
RESET ROLE;
UPDATE public.order_submissions SET expires_at = pg_catalog.clock_timestamp() - interval '1 second'
WHERE id = current_setting('swiftpress.test178_expired_submission')::uuid;
SET LOCAL ROLE swiftpress_function_owner;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_photo_print_cost_engine(current_setting('swiftpress.test178_expired_submission')::uuid,NULL,current_setting('swiftpress.test178_owner_session')::uuid,'00000000-0000-4000-8000-000000178001')$$,
  'P0002','SwiftPress Photo submission is unavailable',
  'Photo engine rejects an expired Guest submission'
);
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000178011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178104')$$,
  '55000','Exactly one validated Photo image without AFA is required',
  'Photo costing rejects zero valid images'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178105')$$,
  '55000','Exactly one validated Photo image without AFA is required',
  'Photo costing rejects multiple active valid images'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178106')$$,
  '55000','Exactly one validated Photo image without AFA is required',
  'Photo costing sees and rejects an unexpected wrong-service analysis row'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_photo_print_cost('00000000-0000-4000-8000-000000178107')$$,
  '55000','Exactly one validated Photo image without AFA is required',
  'Photo costing rejects an invalid MIME and extension'
);
RESET ROLE;

SELECT * FROM extensions.finish();
ROLLBACK;
