BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;

SELECT extensions.plan(28);

SELECT extensions.is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  43::bigint,
  'exactly 43 public application tables remain'
);

SELECT extensions.is(
  (SELECT count(*)
   FROM pg_catalog.pg_proc AS function_record
   WHERE function_record.oid IN (
     'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure,
     'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(function_record.proowner)
       = 'swiftpress_customer_configuration_owner'),
  2::bigint,
  'both Book Binding configuration engines use the narrow configuration owner'
);

SELECT extensions.ok(
  (SELECT provolatile = 's' FROM pg_catalog.pg_proc
   WHERE oid = 'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure)
  AND
  (SELECT provolatile = 'v' FROM pg_catalog.pg_proc
   WHERE oid = 'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure),
  'read engine remains STABLE and setter remains VOLATILE'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(prosecdef)
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure,
     'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
   )),
  'both configuration engines remain SECURITY DEFINER'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(proconfig @> ARRAY['search_path=pg_catalog'])
   FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure,
     'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
   )),
  'both configuration engines retain search_path=pg_catalog'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(function_record.proacl, pg_catalog.acldefault('f', function_record.proowner))
    ) AS acl_record
    WHERE function_record.oid IN (
      'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure,
      'public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
    )
      AND acl_record.grantee = 0
      AND acl_record.privilege_type = 'EXECUTE'
  ),
  'PUBLIC cannot execute either configuration engine'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure),
      ('public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure)
    ) AS engine(signature)
    CROSS JOIN (VALUES ('anon'),('authenticated'),('service_role')) AS api(role_name)
    WHERE pg_catalog.has_function_privilege(api.role_name, engine.signature, 'EXECUTE')
  ),
  'API roles cannot execute either configuration engine directly'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(pg_catalog.has_function_privilege(
     'swiftpress_function_owner', engine.signature, 'EXECUTE'
   ))
   FROM (VALUES
     ('public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure),
     ('public.set_book_binding_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure)
   ) AS engine(signature)),
  'Guest wrapper owner retains EXECUTE on both configuration engines'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_proc
   WHERE oid IN (
     'public.get_guest_book_binding_configuration(uuid,text,uuid)'::regprocedure,
     'public.set_guest_book_binding_configuration(uuid,text,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure
   )
     AND pg_catalog.pg_get_userbyid(proowner) = 'swiftpress_function_owner'),
  2::bigint,
  'Guest wrappers retain the frozen function owner'
);

SELECT extensions.ok(
  (SELECT pg_catalog.bool_and(
     pg_catalog.has_function_privilege('service_role', wrapper.signature, 'EXECUTE')
     AND NOT pg_catalog.has_function_privilege('anon', wrapper.signature, 'EXECUTE')
     AND NOT pg_catalog.has_function_privilege('authenticated', wrapper.signature, 'EXECUTE')
   )
   FROM (VALUES
     ('public.get_guest_book_binding_configuration(uuid,text,uuid)'::regprocedure),
     ('public.set_guest_book_binding_configuration(uuid,text,uuid,public.paper_size,integer,smallint,smallint)'::regprocedure)
   ) AS wrapper(signature)),
  'Guest wrapper API execution remains service-role-only'
);

SELECT extensions.is(
  (SELECT pg_catalog.pg_get_userbyid(proowner)
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)'::regprocedure),
  'swiftpress_registered_order_owner',
  'Book Binding commercial submission engine retains the shared owner'
);

SELECT extensions.is(
  (SELECT count(*) FROM pg_catalog.pg_policy
   WHERE polname IN (
     'order_submissions_book_binding_engine_all',
     'order_files_book_binding_engine_select',
     'file_analyses_book_binding_engine_select'
   )
     AND polroles @> ARRAY['swiftpress_registered_order_owner'::regrole::oid]),
  3::bigint,
  'existing shared-owner Book Binding commercial policies remain intact'
);

SELECT extensions.ok(
  (SELECT count(*) = 3 AND count(DISTINCT polrelid) = 3
   FROM pg_catalog.pg_policy
   WHERE polname IN (
     'order_submissions_book_binding_configuration_engine_all',
     'order_files_book_binding_configuration_engine_select',
     'file_analyses_book_binding_configuration_engine_select'
   )
     AND polroles = ARRAY['swiftpress_customer_configuration_owner'::regrole::oid]),
  'exactly three narrow Book configuration policies span the required tables'
);

SELECT extensions.ok(
  (SELECT polcmd = '*'
   FROM pg_catalog.pg_policy
   WHERE polname = 'order_submissions_book_binding_configuration_engine_all')
  AND
  (SELECT pg_catalog.bool_and(polcmd = 'r')
   FROM pg_catalog.pg_policy
   WHERE polname IN (
     'order_files_book_binding_configuration_engine_select',
     'file_analyses_book_binding_configuration_engine_select'
   )),
  'narrow policies expose one bounded submission mutation and SELECT-only file evidence'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS policy_record
    JOIN pg_catalog.pg_class AS table_record ON table_record.oid = policy_record.polrelid
    JOIN pg_catalog.pg_namespace AS schema_record ON schema_record.oid = table_record.relnamespace
    WHERE schema_record.nspname = 'public'
      AND table_record.relname = 'file_page_analyses'
      AND policy_record.polname LIKE '%book_binding_configuration%'
  ),
  'Book configuration isolation adds no file-page-analysis policy'
);

SELECT extensions.ok(
  (SELECT prosrc !~ 'SELECT[[:space:]]+s\\.\\*'
          AND prosrc !~ 'SELECT[[:space:]]+submission_record\\.\\*'
   FROM pg_catalog.pg_proc
   WHERE oid = 'public.book_binding_configuration_engine(uuid,uuid,uuid)'::regprocedure),
  'read engine no longer uses a row-shaped SELECT star'
);

SELECT extensions.ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES
      ('created_at'),('total_pages'),('updated_at'),('uses_provisional_configuration')
    ) AS denied(column_name)
    WHERE pg_catalog.has_column_privilege(
      'swiftpress_customer_configuration_owner',
      'public.order_submissions',
      denied.column_name,
      'SELECT'
    )
  ),
  'narrow owner did not gain the four unused order-submission columns'
);

SELECT extensions.ok(
  (SELECT NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper
          AND NOT rolcreatedb AND NOT rolcreaterole AND NOT rolreplication
          AND NOT rolbypassrls
   FROM pg_catalog.pg_roles
   WHERE rolname = 'swiftpress_customer_configuration_owner')
  AND NOT pg_catalog.has_schema_privilege(
    'swiftpress_customer_configuration_owner', 'public', 'CREATE'
  )
  AND (SELECT pg_catalog.bool_and(relrowsecurity)
       FROM pg_catalog.pg_class
       WHERE oid IN (
         'public.order_submissions'::regclass,
         'public.order_files'::regclass,
         'public.file_analyses'::regclass
       )),
  'narrow owner remains restricted and RLS remains enabled'
);

SELECT extensions.ok(
  NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_customer_configuration_owner', 'SET'
  )
  AND NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_registered_order_owner', 'SET'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    JOIN pg_catalog.pg_roles AS role_record
      ON role_record.oid = membership.roleid
    JOIN pg_catalog.pg_roles AS member_record
      ON member_record.oid = membership.member
    WHERE role_record.rolname = 'swiftpress_customer_configuration_owner'
      AND member_record.rolname IN ('anon','authenticated','service_role')
  ),
  'migration leaves no postgres SET authority or API membership in the narrow owner'
);

INSERT INTO public.branches(id,name,address,is_active)
VALUES
  ('00000000-0000-4000-8000-000000175001','Guest Book 175','QA',true),
  ('00000000-0000-4000-8000-000000175009','Wrong Branch 175','QA',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000175001';

INSERT INTO public.guest_sessions(
  id,branch_id,access_token_hash,status,submission_expires_at
)
VALUES
  ('00000000-0000-4000-8000-000000175002','00000000-0000-4000-8000-000000175001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)),
  ('00000000-0000-4000-8000-000000175006','00000000-0000-4000-8000-000000175001',extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),'open',pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30));

INSERT INTO public.order_submissions(
  id,branch_id,guest_session_id,service_code,order_type,expires_at,status,
  branch_locked_at,configuration_locked_at,quantity,paper_size,
  book_title_line_count,book_name_count
)
VALUES(
  '00000000-0000-4000-8000-000000175003',
  '00000000-0000-4000-8000-000000175001',
  '00000000-0000-4000-8000-000000175002',
  'book_binding','walk_in',
  pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30),
  'draft',pg_catalog.clock_timestamp(),NULL,1,NULL,0,0
);

INSERT INTO public.order_files(
  id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,
  extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,
  original_object_path,page_count,validation_status
)
VALUES(
  '00000000-0000-4000-8000-000000175004',
  '00000000-0000-4000-8000-000000175003',1,'walk_in_temporary',
  'Book-523-175.pdf','application/pdf','pdf',523000,repeat('b',64),
  repeat('b',64),'order-files','walk-in/175/1',523,'valid'
);

INSERT INTO public.file_analyses(
  id,file_id,service_code,status,engine_version,total_pages,summary,
  started_at,completed_at
)
VALUES(
  '00000000-0000-4000-8000-000000175005',
  '00000000-0000-4000-8000-000000175004','book_binding','completed',
  'swiftpress-afa-v1',523,
  '{"processor":"book_binding","page_count":523}'::jsonb,
  pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
);

SET LOCAL statement_timeout = '5s';
SET LOCAL ROLE service_role;

DO $capture_valid$
DECLARE
  started_at timestamptz;
  captured jsonb;
BEGIN
  started_at := pg_catalog.clock_timestamp();
  captured := public.get_guest_book_binding_configuration(
    '00000000-0000-4000-8000-000000175002',repeat('a',64),
    '00000000-0000-4000-8000-000000175003'
  );
  PERFORM pg_catalog.set_config('swiftpress.test175_result',captured::text,true);
  PERFORM pg_catalog.set_config(
    'swiftpress.test175_elapsed_ms',
    (
      1000 * pg_catalog.date_part(
        'epoch', pg_catalog.clock_timestamp() - started_at
      )
    )::text,
    true
  );
END;
$capture_valid$;

RESET ROLE;

SELECT extensions.is(
  pg_catalog.current_setting('swiftpress.test175_result')::jsonb,
  pg_catalog.jsonb_build_object(
    'submission_id','00000000-0000-4000-8000-000000175003',
    'service_code','book_binding','paper_size',NULL,'quantity',1,
    'book_title_line_count',0,'book_name_count',0
  ),
  'valid 523-page fixture preserves the exact historical JSON contract'
);

SELECT extensions.ok(
  pg_catalog.current_setting('swiftpress.test175_elapsed_ms')::numeric < 5000,
  pg_catalog.format(
    'Guest Book configuration completes under five seconds (%s ms)',
    pg_catalog.current_setting('swiftpress.test175_elapsed_ms')
  )
);

SET LOCAL ROLE service_role;
SELECT pg_catalog.set_config(
  'swiftpress.test175_set_result',
  public.set_guest_book_binding_configuration(
    '00000000-0000-4000-8000-000000175002',repeat('a',64),
    '00000000-0000-4000-8000-000000175003','a4',3,
    2::smallint,4::smallint
  )::text,
  true
);
RESET ROLE;

SELECT extensions.ok(
  (SELECT paper_size='a4' AND quantity=3
          AND book_title_line_count=2 AND book_name_count=4
   FROM public.order_submissions
   WHERE id='00000000-0000-4000-8000-000000175003')
  AND pg_catalog.current_setting('swiftpress.test175_set_result')::jsonb
      = pg_catalog.jsonb_build_object(
        'submission_id','00000000-0000-4000-8000-000000175003',
        'service_code','book_binding','paper_size','a4','quantity',3,
        'book_title_line_count',2,'book_name_count',4
      ),
  'setter updates and returns the exact four Book Binding configuration fields'
);

SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000175006',repeat('c',64),'00000000-0000-4000-8000-000000175003')$$,
  'P0002','SwiftPress Book Binding configuration is unavailable',
  'cross-session access fails closed'
);
RESET ROLE;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_function_owner;
SELECT extensions.throws_ok(
  $$SELECT public.book_binding_configuration_engine('00000000-0000-4000-8000-000000175003','00000000-0000-4000-8000-000000175009','00000000-0000-4000-8000-000000175002')$$,
  'P0002','SwiftPress Book Binding configuration is unavailable',
  'wrong branch fails closed inside the configuration engine'
);
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

UPDATE public.guest_sessions
SET created_at=pg_catalog.clock_timestamp()-pg_catalog.make_interval(mins=>2),
    submission_expires_at=pg_catalog.clock_timestamp()-pg_catalog.make_interval(mins=>1)
WHERE id='00000000-0000-4000-8000-000000175002';
UPDATE public.order_submissions
SET expires_at=pg_catalog.clock_timestamp()-pg_catalog.make_interval(mins=>1)
WHERE id='00000000-0000-4000-8000-000000175003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000175002',repeat('a',64),'00000000-0000-4000-8000-000000175003')$$,
  '28000','SwiftPress Guest credentials are invalid or expired',
  'expired Guest state fails closed'
);
RESET ROLE;
UPDATE public.guest_sessions
SET submission_expires_at=pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
WHERE id='00000000-0000-4000-8000-000000175002';
UPDATE public.order_submissions
SET expires_at=pg_catalog.clock_timestamp()+pg_catalog.make_interval(mins=>30)
WHERE id='00000000-0000-4000-8000-000000175003';

UPDATE public.order_submissions SET service_code='bw_print'
WHERE id='00000000-0000-4000-8000-000000175003';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000175002',repeat('a',64),'00000000-0000-4000-8000-000000175003')$$,
  'P0002','SwiftPress Book Binding configuration is unavailable',
  'wrong service fails closed'
);
RESET ROLE;
UPDATE public.order_submissions SET service_code='book_binding'
WHERE id='00000000-0000-4000-8000-000000175003';

DELETE FROM public.file_analyses
WHERE id='00000000-0000-4000-8000-000000175005';
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000175002',repeat('a',64),'00000000-0000-4000-8000-000000175003')$$,
  '55000','SwiftPress Book Binding analysis is incomplete',
  'incomplete analysis fails closed'
);
RESET ROLE;

INSERT INTO public.file_analyses(
  id,file_id,service_code,status,engine_version,total_pages,summary,
  started_at,completed_at
)
VALUES(
  '00000000-0000-4000-8000-000000175005',
  '00000000-0000-4000-8000-000000175004','book_binding','completed',
  'swiftpress-afa-v1',522,
  '{"processor":"book_binding","page_count":522}'::jsonb,
  pg_catalog.clock_timestamp(),pg_catalog.clock_timestamp()
);
SET LOCAL ROLE service_role;
SELECT extensions.throws_ok(
  $$SELECT public.get_guest_book_binding_configuration('00000000-0000-4000-8000-000000175002',repeat('a',64),'00000000-0000-4000-8000-000000175003')$$,
  '55000','SwiftPress Book Binding analysis is incomplete',
  'file and analysis page-count mismatch fails closed'
);
RESET ROLE;

SELECT * FROM extensions.finish();
ROLLBACK;
