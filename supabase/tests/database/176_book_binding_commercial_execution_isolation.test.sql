BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM extensions.no_plan();

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
          AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
          AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_book_binding_cost_owner')
  AND NOT pg_catalog.has_schema_privilege(
    'swiftpress_book_binding_cost_owner', 'public', 'CREATE'
  ),
  'dedicated Book cost owner has only safe role attributes'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner)
       = 'swiftpress_book_binding_cost_owner'),
  3::bigint,
  'all three Book commercial engines use the dedicated owner'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(prosecdef)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'all Book commercial engines remain SECURITY DEFINER'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(proconfig @> ARRAY['search_path=pg_catalog'])
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'all Book commercial engines use only pg_catalog on search_path'
);

SELECT extensions.ok(
  (SELECT provolatile = 's'
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT pg_catalog.bool_and(provolatile = 'v')
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'preview is STABLE while calculation and Proceed are VOLATILE'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(proconfig @> ARRAY['statement_timeout=60s'])
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
   )),
  'calculation and Proceed engines retain the 60-second production timeout'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(proconfig @> ARRAY['statement_timeout=60s'])
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,
     'public.proceed_registered_customer_book_binding_submission(uuid)'::regprocedure,
     'public.calculate_guest_book_binding_cost(uuid,text,uuid)'::regprocedure,
     'public.proceed_guest_book_binding_submission(uuid,text,uuid)'::regprocedure
   )),
  'calculation and Proceed wrappers retain the 60-second production timeout'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure,
      'public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute Book commercial engines'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
      ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
    ) AS engine(signature)
    CROSS JOIN (VALUES ('anon'),('authenticated'),('service_role')) AS api(role_name)
    WHERE pg_catalog.has_function_privilege(
      api.role_name, engine.signature, 'EXECUTE'
    )
  ),
  'anon, authenticated, and service_role cannot execute engines directly'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.has_function_privilege(
       'swiftpress_registered_order_owner', engine.signature, 'EXECUTE'
     )
     AND pg_catalog.has_function_privilege(
       'swiftpress_function_owner', engine.signature, 'EXECUTE'
     )
   )
   FROM (VALUES
     ('public.get_book_binding_cost_preview_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.calculate_book_binding_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure),
     ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'::regprocedure)
   ) AS engine(signature)),
  'only the two protected wrapper owners receive engine EXECUTE'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_registered_customer_book_binding_cost_preview(uuid)'::regprocedure,
     'public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,
     'public.proceed_registered_customer_book_binding_submission(uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner)
       = 'swiftpress_registered_order_owner'),
  3::bigint,
  'Registered wrappers retain the registered-order owner'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_guest_book_binding_cost_preview(uuid,text,uuid)'::regprocedure,
     'public.calculate_guest_book_binding_cost(uuid,text,uuid)'::regprocedure,
     'public.proceed_guest_book_binding_submission(uuid,text,uuid)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner) = 'swiftpress_function_owner'),
  3::bigint,
  'Guest wrappers retain the function owner'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure,
     'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner)
       = 'swiftpress_customer_configuration_owner'),
  2::bigint,
  'Book configuration engines remain under the separate configuration owner'
);

SELECT extensions.ok(
  (SELECT count(*) = 7 AND count(DISTINCT polrelid) = 4
   FROM pg_catalog.pg_policy
   WHERE polroles = ARRAY['swiftpress_book_binding_cost_owner'::regrole::oid])
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy
    WHERE polroles @> ARRAY['swiftpress_book_binding_cost_owner'::regrole::oid]
      AND (
        pg_catalog.pg_get_expr(polqual, polrelid) !~ 'book_binding'
        OR COALESCE(pg_catalog.pg_get_expr(polwithcheck, polrelid), 'book_binding')
          !~ 'book_binding'
      )
  ),
  'exactly seven Book-scoped policies span only the four commercial tables'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy
    WHERE polroles @> ARRAY['swiftpress_book_binding_cost_owner'::regrole::oid]
      AND concat_ws(
        ' ',
        pg_catalog.pg_get_expr(polqual, polrelid),
        pg_catalog.pg_get_expr(polwithcheck, polrelid)
      ) ~ '(current_profile_id|current_user_role|can_access_branch|swiftpress_is_service_role_request|validate_guest_access_token)'
  ),
  'narrow policies contain no broad actor or Guest-token helper predicates'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(relrowsecurity)
   FROM pg_catalog.pg_class
   WHERE oid IN (
     'public.order_submissions'::regclass,
     'public.order_files'::regclass,
     'public.file_analyses'::regclass,
     'public.submission_cost_items'::regclass
   )),
  'RLS remains enabled on every protected commercial table'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('anon'),('authenticated'),('service_role')
    ) AS api(role_name)
    CROSS JOIN (VALUES
      ('public.order_submissions'::regclass),
      ('public.order_files'::regclass),
      ('public.file_analyses'::regclass),
      ('public.submission_cost_items'::regclass)
    ) AS protected(table_oid)
    WHERE pg_catalog.has_table_privilege(
      api.role_name, protected.table_oid, 'SELECT,INSERT,UPDATE,DELETE'
    )
  ),
  'API roles gain no raw transactional Book commercial table privileges'
);

SELECT extensions.ok(
  NOT pg_catalog.has_table_privilege(
    'swiftpress_book_binding_cost_owner',
    'public.order_submissions',
    'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'swiftpress_book_binding_cost_owner',
    'public.order_files',
    'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'swiftpress_book_binding_cost_owner',
    'public.file_analyses',
    'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'swiftpress_book_binding_cost_owner',
    'public.submission_cost_items',
    'SELECT'
  )
  AND NOT pg_catalog.has_table_privilege(
    'swiftpress_book_binding_cost_owner',
    'public.book_binding_rates',
    'SELECT'
  ),
  'dedicated owner has column grants rather than broad SELECT grants'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     prosrc ~ 'current_profile_id'
     AND prosrc ~ 'current_user_role'
     AND prosrc ~ '_book_binding_.*engine'
     AND prosrc !~ '(FROM|JOIN|UPDATE|INSERT INTO|DELETE FROM)[[:space:]]+public\.'
   )
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_registered_customer_book_binding_cost_preview(uuid)'::regprocedure,
     'public.calculate_registered_customer_book_binding_cost(uuid)'::regprocedure,
     'public.proceed_registered_customer_book_binding_submission(uuid)'::regprocedure
   )),
  'Registered wrappers are thin authorization delegates without table scans'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     prosrc ~ 'validate_guest_access_token'
     AND prosrc ~ '_book_binding_.*engine'
     AND prosrc !~ 'public\.book_binding_submission_engine\('
     AND prosrc !~ '(FROM|JOIN|UPDATE|INSERT INTO|DELETE FROM)[[:space:]]+public\.'
   )
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_guest_book_binding_cost_preview(uuid,text,uuid)'::regprocedure,
     'public.calculate_guest_book_binding_cost(uuid,text,uuid)'::regprocedure,
     'public.proceed_guest_book_binding_submission(uuid,text,uuid)'::regprocedure
   )),
  'Guest wrappers retain token validation and leave the legacy broad engine'
);

SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(proowner)
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)'::regprocedure),
  'swiftpress_registered_order_owner',
  'legacy multi-operation engine remains intact under its existing owner'
);

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_book_binding_cost_owner', 'SET'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    JOIN pg_catalog.pg_roles AS role_record
      ON role_record.oid = membership.roleid
    JOIN pg_catalog.pg_roles AS member_record
      ON member_record.oid = membership.member
    WHERE role_record.rolname = 'swiftpress_book_binding_cost_owner'
      AND member_record.rolname IN ('anon','authenticated','service_role')
  ),
  'migration leaves no postgres SET authority or API membership in the owner'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES
  ('00000000-0000-4000-8000-000000176001','Book Isolation 176','QA 176',true),
  ('00000000-0000-4000-8000-000000176009','Wrong Branch 176','QA 176',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000176001';

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000176011',
    'authenticated','authenticated','book-owner-176@example.invalid','',
    pg_catalog.clock_timestamp(),'{}','{}',
    pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
  ),
  (
    '00000000-0000-4000-8000-000000176012',
    'authenticated','authenticated','book-other-176@example.invalid','',
    pg_catalog.clock_timestamp(),'{}','{}',
    pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
  );

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-4000-8000-000000176011','Book Owner 176','customer',NULL,true),
  ('00000000-0000-4000-8000-000000176012','Book Other 176','customer',NULL,true);

INSERT INTO public.guest_sessions (
  id, branch_id, access_token_hash, status, submission_expires_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000176021',
    '00000000-0000-4000-8000-000000176001',
    extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),
    'open',pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
  ),
  (
    '00000000-0000-4000-8000-000000176022',
    '00000000-0000-4000-8000-000000176001',
    extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),
    'open',pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
  );

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, guest_session_id, service_code, order_type,
  status, paper_size, quantity, book_title_line_count, book_name_count,
  subtotal_amount, finishing_amount, addon_amount, total_amount,
  branch_locked_at, expires_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000176101',
    '00000000-0000-4000-8000-000000176001',
    '00000000-0000-4000-8000-000000176011',NULL,
    'book_binding','registered','draft','a4',3,2,4,0,0,0,0,
    pg_catalog.clock_timestamp(),NULL
  ),
  (
    '00000000-0000-4000-8000-000000176102',
    '00000000-0000-4000-8000-000000176001',NULL,
    '00000000-0000-4000-8000-000000176021',
    'book_binding','walk_in','draft','a4',3,2,4,0,0,0,0,
    pg_catalog.clock_timestamp(),
    pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
  ),
  (
    '00000000-0000-4000-8000-000000176103',
    '00000000-0000-4000-8000-000000176001',
    '00000000-0000-4000-8000-000000176011',NULL,
    'bw_print','registered','draft','a4',1,0,0,0,0,0,0,
    pg_catalog.clock_timestamp(),NULL
  ),
  (
    '00000000-0000-4000-8000-000000176104',
    '00000000-0000-4000-8000-000000176001',NULL,
    '00000000-0000-4000-8000-000000176021',
    'book_binding','walk_in','draft','a4',1,0,0,0,0,0,0,
    pg_catalog.clock_timestamp(),
    pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
  );

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex,
  original_bucket, original_object_path, page_count, validation_status
)
VALUES
  (
    '00000000-0000-4000-8000-000000176201',
    '00000000-0000-4000-8000-000000176101',1,'registered',
    'Registered-Book-523-176.pdf','application/pdf','pdf',523000,
    repeat('b',64),repeat('b',64),'order-files','registered/176/book',
    523,'valid'
  ),
  (
    '00000000-0000-4000-8000-000000176202',
    '00000000-0000-4000-8000-000000176102',1,'walk_in_temporary',
    'Guest-Book-523-176.pdf','application/pdf','pdf',523000,
    repeat('d',64),repeat('d',64),'order-files','walk-in/176/book',
    523,'valid'
  ),
  (
    '00000000-0000-4000-8000-000000176204',
    '00000000-0000-4000-8000-000000176104',1,'walk_in_temporary',
    'Guest-Incomplete-176.pdf','application/pdf','pdf',1000,
    repeat('e',64),repeat('e',64),'order-files','walk-in/176/incomplete',
    10,'valid'
  );

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES
  (
    '00000000-0000-4000-8000-000000176301',
    '00000000-0000-4000-8000-000000176201','book_binding','completed',
    'swiftpress-afa-v1',523,'{"processor":"book_binding","page_count":523}',
    pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
  ),
  (
    '00000000-0000-4000-8000-000000176302',
    '00000000-0000-4000-8000-000000176202','book_binding','completed',
    'swiftpress-afa-v1',523,'{"processor":"book_binding","page_count":523}',
    pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
  );

SET LOCAL statement_timeout = '5s';
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000176011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

DO $capture_registered$
DECLARE
  started_at timestamptz;
  captured jsonb;
BEGIN
  started_at := pg_catalog.clock_timestamp();
  captured := public.calculate_registered_customer_book_binding_cost(
    '00000000-0000-4000-8000-000000176101'
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test176_registered_result',captured::text,true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test176_registered_elapsed_ms',
    (1000 * pg_catalog.date_part(
      'epoch',pg_catalog.clock_timestamp()-started_at
    ))::text,
    true
  );
END;
$capture_registered$;

RESET ROLE;

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test176_registered_result')::jsonb
    ->>'total_amount')::numeric,
  2310.00::numeric,
  'valid Registered 523-page fixture calculates exactly PHP 2310.00'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_registered_elapsed_ms')::numeric
    < 5000,
  pg_catalog.format(
    'Registered calculation completes under five seconds (%s ms)',
    pg_catalog.current_setting('swiftpress.test176_registered_elapsed_ms')
  )
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_registered_result')::jsonb
    ?& ARRAY[
      'submission_id','status','is_locked','branch','service','paper_size',
      'quantity','book_title_line_count','book_name_count','total_pages',
      'uses_provisional_configuration','calculation_snapshot','files',
      'cost_items','subtotal_amount','total_amount'
    ]
  AND (
    SELECT count(*)
    FROM pg_catalog.jsonb_object_keys(
      pg_catalog.current_setting('swiftpress.test176_registered_result')::jsonb
    )
  ) = 16
  AND pg_catalog.jsonb_array_length(
    pg_catalog.current_setting('swiftpress.test176_registered_result')::jsonb
      ->'cost_items'
  ) = 3,
  'Registered preview preserves the exact historical field contract'
);

SET LOCAL ROLE service_role;

DO $capture_guest$
DECLARE
  started_at timestamptz;
  captured jsonb;
BEGIN
  started_at := pg_catalog.clock_timestamp();
  captured := public.calculate_guest_book_binding_cost(
    '00000000-0000-4000-8000-000000176021',repeat('a',64),
    '00000000-0000-4000-8000-000000176102'
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test176_guest_result',captured::text,true
  );
  PERFORM pg_catalog.set_config(
    'swiftpress.test176_guest_elapsed_ms',
    (1000 * pg_catalog.date_part(
      'epoch',pg_catalog.clock_timestamp()-started_at
    ))::text,
    true
  );
END;
$capture_guest$;

RESET ROLE;

SELECT extensions.is(
  (pg_catalog.current_setting('swiftpress.test176_guest_result')::jsonb
    ->>'total_amount')::numeric,
  2310.00::numeric,
  'valid Guest 523-page fixture calculates exactly PHP 2310.00'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_guest_elapsed_ms')::numeric
    < 5000,
  pg_catalog.format(
    'Guest calculation completes under five seconds (%s ms)',
    pg_catalog.current_setting('swiftpress.test176_guest_elapsed_ms')
  )
);

SET LOCAL ROLE service_role;
SELECT pg_catalog.set_config(
  'swiftpress.test176_guest_preview',
  public.get_guest_book_binding_cost_preview(
    '00000000-0000-4000-8000-000000176021',repeat('a',64),
    '00000000-0000-4000-8000-000000176102'
  )::text,
  true
);
RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_guest_result')::jsonb
    = pg_catalog.current_setting('swiftpress.test176_guest_preview')::jsonb,
  'Guest calculation returns the same historical preview contract'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000176011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

SELECT pg_catalog.set_config(
  'swiftpress.test176_registered_proceed',
  public.proceed_registered_customer_book_binding_submission(
    '00000000-0000-4000-8000-000000176101'
  )::text,
  true
);

SELECT pg_catalog.set_config(
  'swiftpress.test176_registered_repeat',
  public.proceed_registered_customer_book_binding_submission(
    '00000000-0000-4000-8000-000000176101'
  )::text,
  true
);

RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_registered_proceed')::jsonb
    ->>'status' = 'payment_pending'
  AND (
    pg_catalog.current_setting('swiftpress.test176_registered_proceed')::jsonb
      ->>'is_locked'
  )::boolean,
  'Registered Proceed succeeds and locks the calculated submission'
);

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test176_registered_repeat')::jsonb,
  pg_catalog.current_setting('swiftpress.test176_registered_proceed')::jsonb,
  'repeated Registered Proceed remains idempotent'
);

SET LOCAL ROLE service_role;
SELECT pg_catalog.set_config(
  'swiftpress.test176_guest_proceed',
  public.proceed_guest_book_binding_submission(
    '00000000-0000-4000-8000-000000176021',repeat('a',64),
    '00000000-0000-4000-8000-000000176102'
  )::text,
  true
);
SELECT pg_catalog.set_config(
  'swiftpress.test176_guest_repeat',
  public.proceed_guest_book_binding_submission(
    '00000000-0000-4000-8000-000000176021',repeat('a',64),
    '00000000-0000-4000-8000-000000176102'
  )::text,
  true
);
RESET ROLE;

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test176_guest_proceed')::jsonb
    ->>'status' = 'payment_pending'
  AND pg_catalog.current_setting('swiftpress.test176_guest_repeat')::jsonb
    = pg_catalog.current_setting('swiftpress.test176_guest_proceed')::jsonb,
  'Guest Proceed succeeds and repeated Proceed remains idempotent'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000176012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok(
  $$SELECT public.get_registered_customer_book_binding_cost_preview('00000000-0000-4000-8000-000000176101')$$,
  'P0002','SwiftPress Book Binding cost preview is unavailable',
  'cross-customer Registered access fails closed'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000176011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT extensions.throws_ok(
  $$SELECT public.get_registered_customer_book_binding_cost_preview('00000000-0000-4000-8000-000000176102')$$,
  'P0002','SwiftPress Book Binding cost preview is unavailable',
  'Registered wrapper cannot operate on a Guest submission'
);
SELECT extensions.throws_ok(
  $$SELECT public.calculate_registered_customer_book_binding_cost('00000000-0000-4000-8000-000000176103')$$,
  'P0002','SwiftPress Book Binding submission is not eligible for costing',
  'commercial calculation cannot operate on another service'
);
RESET ROLE;

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_cost_preview('00000000-0000-4000-8000-000000176022',repeat('c',64),'00000000-0000-4000-8000-000000176102')$$,
  'P0002','SwiftPress Book Binding cost preview is unavailable',
  'wrong Guest session fails closed'
);
RESET ROLE;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_function_owner;
SELECT extensions.throws_ok(
  $$SELECT public.get_book_binding_cost_preview_engine('00000000-0000-4000-8000-000000176102',NULL,'00000000-0000-4000-8000-000000176021','00000000-0000-4000-8000-000000176009')$$,
  'P0002','SwiftPress Book Binding cost preview is unavailable',
  'wrong Guest branch fails closed inside the narrow engine'
);
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

UPDATE public.guest_sessions
SET created_at = pg_catalog.clock_timestamp()-pg_catalog.make_interval(mins=>2),
    submission_expires_at = pg_catalog.clock_timestamp()
  - pg_catalog.make_interval(mins=>1)
WHERE id = '00000000-0000-4000-8000-000000176021';
UPDATE public.order_submissions
SET expires_at = pg_catalog.clock_timestamp()-pg_catalog.make_interval(mins=>1)
WHERE id = '00000000-0000-4000-8000-000000176104';

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_guest_book_binding_cost('00000000-0000-4000-8000-000000176021',repeat('a',64),'00000000-0000-4000-8000-000000176104')$$,
  '28000','SwiftPress Guest credentials are invalid or expired',
  'expired Guest session and submission fail closed'
);
RESET ROLE;

UPDATE public.guest_sessions
SET submission_expires_at = pg_catalog.clock_timestamp()
  + pg_catalog.make_interval(mins=>30)
WHERE id = '00000000-0000-4000-8000-000000176021';

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_guest_book_binding_cost('00000000-0000-4000-8000-000000176021',repeat('a',64),'00000000-0000-4000-8000-000000176104')$$,
  'P0002','SwiftPress Book Binding submission is not eligible for costing',
  'expired Guest submission fails closed with a still-valid session'
);
RESET ROLE;

UPDATE public.order_submissions
SET expires_at = pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
WHERE id = '00000000-0000-4000-8000-000000176104';

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_guest_book_binding_cost('00000000-0000-4000-8000-000000176021',repeat('a',64),'00000000-0000-4000-8000-000000176104')$$,
  '55000','SwiftPress Book Binding analysis is incomplete',
  'incomplete analysis fails closed'
);
RESET ROLE;

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages,
  summary, started_at, completed_at
)
VALUES (
  '00000000-0000-4000-8000-000000176304',
  '00000000-0000-4000-8000-000000176204','book_binding','completed',
  'swiftpress-afa-v1',9,'{"processor":"book_binding","page_count":9}',
  pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
);

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.calculate_guest_book_binding_cost('00000000-0000-4000-8000-000000176021',repeat('a',64),'00000000-0000-4000-8000-000000176104')$$,
  '55000','SwiftPress Book Binding analysis is incomplete',
  'file and analysis page-count mismatch fails closed'
);
RESET ROLE;

SELECT * FROM extensions.finish();
ROLLBACK;
