BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT no_plan();

SELECT is(
  (SELECT count(*) FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  40::bigint,
  'non-AFA cancellation compatibility adds no application table'
);

SELECT has_function(
  'public',
  'request_registered_customer_active_order_cancellation',
  ARRAY['uuid'],
  'customer cancellation request function still exists'
);
SELECT ok(
  (SELECT pg_catalog.pg_get_userbyid(proowner) =
            'swiftpress_registered_order_owner'
          AND prosecdef
          AND provolatile = 'v'
          AND 'search_path=pg_catalog' = ANY(
            COALESCE(proconfig, ARRAY[]::text[])
          )
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure),
  'customer cancellation preserves owner, volatility, SECURITY DEFINER, and search_path'
);
SELECT ok(
  pg_catalog.has_function_privilege(
    'authenticated',
    'public.request_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon',
    'public.request_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'service_role',
    'public.request_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS privilege_record
    WHERE function_record.oid =
      'public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'customer cancellation remains authenticated-only outside its owner'
);

SELECT has_function(
  'public',
  'finalize_registered_customer_active_order_cancellation',
  ARRAY['uuid'],
  'privileged cancellation finalizer still exists'
);
SELECT ok(
  (SELECT pg_catalog.pg_get_userbyid(proowner) =
            'swiftpress_file_analysis_owner'
          AND prosecdef
          AND provolatile = 'v'
          AND 'search_path=pg_catalog' = ANY(
            COALESCE(proconfig, ARRAY[]::text[])
          )
   FROM pg_catalog.pg_proc
   WHERE oid =
     'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure),
  'cancellation finalizer preserves owner, volatility, SECURITY DEFINER, and search_path'
);
SELECT ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.finalize_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'authenticated',
    'public.finalize_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT pg_catalog.has_function_privilege(
    'anon',
    'public.finalize_registered_customer_active_order_cancellation(uuid)',
    'EXECUTE'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc AS function_record
    CROSS JOIN LATERAL pg_catalog.aclexplode(
      COALESCE(
        function_record.proacl,
        pg_catalog.acldefault('f', function_record.proowner)
      )
    ) AS privilege_record
    WHERE function_record.oid =
      'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure
      AND privilege_record.grantee = 0
      AND privilege_record.privilege_type = 'EXECUTE'
  ),
  'cancellation finalizer remains service-role-only outside its owner'
);

SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure
  ) LIKE '%service_code IN (%''bw_print''%''colored_print''%''book_binding''%''photo_print''%''tarpaulin_printing''%)%'
  AND pg_catalog.pg_get_functiondef(
    'public.request_registered_customer_active_order_cancellation(uuid)'::regprocedure
  ) NOT LIKE '%scanned_document%',
  'customer request recognizes exactly the five approved Registered service codes'
);
SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure
  ) LIKE '%service_code IN (%''bw_print''%''colored_print''%''book_binding''%''photo_print''%''tarpaulin_printing''%)%'
  AND pg_catalog.pg_get_functiondef(
    'public.finalize_registered_customer_active_order_cancellation(uuid)'::regprocedure
  ) NOT LIKE '%scanned_document%',
  'privileged finalizer recognizes exactly the five approved Registered service codes'
);

SELECT is(
  (SELECT count(*) FROM pg_catalog.pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'order_submissions'
     AND policyname IN (
       'order_submissions_registered_order_owner_cancel_update',
       'order_submissions_registered_order_owner_canceled_lock',
       'order_submissions_file_analysis_owner_canceled_lock'
     )),
  3::bigint,
  'the three approved cancellation policies exist'
);
SELECT ok(
  (SELECT qual LIKE '%photo_print%'
          AND qual LIKE '%tarpaulin_printing%'
          AND qual LIKE '%order_type%registered%'
          AND qual LIKE '%customer_id%current_profile_id%'
          AND qual LIKE '%guest_session_id IS NULL%'
          AND qual LIKE '%status%draft%'
          AND qual LIKE '%configuration_locked_at IS NULL%'
          AND with_check LIKE '%photo_print%'
          AND with_check LIKE '%tarpaulin_printing%'
          AND with_check LIKE '%status%expired%'
          AND with_check LIKE '%configuration_locked_at IS NULL%'
   FROM pg_catalog.pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'order_submissions'
     AND policyname =
       'order_submissions_registered_order_owner_cancel_update'),
  'customer cancel-update policy admits both non-AFA services and preserves lifecycle predicates'
);
SELECT ok(
  (SELECT qual LIKE '%photo_print%'
          AND qual LIKE '%tarpaulin_printing%'
          AND qual LIKE '%order_type%registered%'
          AND qual LIKE '%customer_id%current_profile_id%'
          AND qual LIKE '%guest_session_id IS NULL%'
          AND qual LIKE '%status%expired%'
          AND qual LIKE '%configuration_locked_at IS NULL%'
          AND with_check LIKE '%photo_print%'
          AND with_check LIKE '%tarpaulin_printing%'
          AND with_check LIKE '%status%expired%'
          AND with_check LIKE '%configuration_locked_at IS NULL%'
   FROM pg_catalog.pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'order_submissions'
     AND policyname =
       'order_submissions_registered_order_owner_canceled_lock'),
  'customer canceled-row lock admits both non-AFA services and preserves lifecycle predicates'
);
SELECT ok(
  (SELECT qual LIKE '%photo_print%'
          AND qual LIKE '%tarpaulin_printing%'
          AND qual LIKE '%order_type%registered%'
          AND qual LIKE '%customer_id IS NOT NULL%'
          AND qual LIKE '%guest_session_id IS NULL%'
          AND qual LIKE '%status%expired%'
          AND qual LIKE '%configuration_locked_at IS NULL%'
          AND with_check LIKE '%photo_print%'
          AND with_check LIKE '%tarpaulin_printing%'
          AND with_check LIKE '%status%expired%'
          AND with_check LIKE '%configuration_locked_at IS NULL%'
   FROM pg_catalog.pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'order_submissions'
     AND policyname =
       'order_submissions_file_analysis_owner_canceled_lock'),
  'finalizer canceled-row lock admits both non-AFA services and preserves lifecycle predicates'
);

SELECT ok(
  (SELECT qual LIKE '%bw_print%'
          AND qual LIKE '%colored_print%'
          AND qual LIKE '%book_binding%'
          AND qual NOT LIKE '%photo_print%'
          AND qual NOT LIKE '%tarpaulin_printing%'
          AND with_check NOT LIKE '%photo_print%'
          AND with_check NOT LIKE '%tarpaulin_printing%'
   FROM pg_catalog.pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'order_submissions'
     AND policyname =
       'order_submissions_file_analysis_owner_completion_lock'),
  'AFA completion lock remains restricted to its original AFA service set'
);
SELECT ok(
  pg_catalog.pg_get_functiondef(
    'public.is_registered_customer_analysis_cancellation_requested(uuid)'::regprocedure
  ) LIKE '%''bw_print''%''colored_print''%''book_binding''%'
  AND pg_catalog.pg_get_functiondef(
    'public.is_registered_customer_analysis_cancellation_requested(uuid)'::regprocedure
  ) NOT LIKE '%photo_print%'
  AND pg_catalog.pg_get_functiondef(
    'public.is_registered_customer_analysis_cancellation_requested(uuid)'::regprocedure
  ) NOT LIKE '%tarpaulin_printing%'
  AND pg_catalog.pg_get_functiondef(
    'public.retire_registered_customer_canceled_analysis(uuid)'::regprocedure
  ) NOT LIKE '%photo_print%'
  AND pg_catalog.pg_get_functiondef(
    'public.retire_registered_customer_canceled_analysis(uuid)'::regprocedure
  ) NOT LIKE '%tarpaulin_printing%'
  AND pg_catalog.pg_get_functiondef(
    'public.guard_file_analysis_completion_against_cancellation()'::regprocedure
  ) NOT LIKE '%photo_print%'
  AND pg_catalog.pg_get_functiondef(
    'public.guard_file_analysis_completion_against_cancellation()'::regprocedure
  ) NOT LIKE '%tarpaulin_printing%',
  'analyzer cancellation signal, retirement, and completion guard were not broadened'
);

INSERT INTO public.branches (id, name, address, is_active)
VALUES (
  '00000000-0000-0000-0000-000000180001',
  'Cancellation Branch 180',
  'Cancellation Address 180',
  true
);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000180011',
    'authenticated', 'authenticated', 'cancel-owner-180@example.invalid', '',
    pg_catalog.now(), '{}'::jsonb, '{}'::jsonb,
    pg_catalog.now(), pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000180012',
    'authenticated', 'authenticated', 'cancel-other-180@example.invalid', '',
    pg_catalog.now(), '{}'::jsonb, '{}'::jsonb,
    pg_catalog.now(), pg_catalog.now()
  );

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES
  (
    '00000000-0000-0000-0000-000000180011',
    'Cancellation Owner 180', 'customer', NULL, true
  ),
  (
    '00000000-0000-0000-0000-000000180012',
    'Cancellation Other 180', 'customer', NULL, true
  );

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status, quantity,
  branch_locked_at, configuration_locked_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000180101',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180011',
    'photo_print', 'registered', 'draft', 1, pg_catalog.now(), NULL
  ),
  (
    '00000000-0000-0000-0000-000000180102',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180011',
    'tarpaulin_printing', 'registered', 'draft', 1, pg_catalog.now(), NULL
  ),
  (
    '00000000-0000-0000-0000-000000180103',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180011',
    'photo_print', 'registered', 'payment_pending', 1,
    pg_catalog.now(), pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000180104',
    '00000000-0000-0000-0000-000000180001',
    '00000000-0000-0000-0000-000000180011',
    'tarpaulin_printing', 'registered', 'payment_pending', 1,
    pg_catalog.now(), pg_catalog.now()
  );

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name,
  mime_type, extension, size_bytes, sha256_hex, original_bucket,
  original_object_path, validation_status, page_count, preview_bucket,
  preview_object_path, preview_generated_at
)
VALUES
  (
    '00000000-0000-0000-0000-000000180201',
    '00000000-0000-0000-0000-000000180101',
    1, 'registered', 'Photo 180.jpg', 'image/jpeg', 'jpg', 4096,
    repeat('a', 64), 'order-files',
    'registered/cancel-180/photo-original.jpg', 'valid', 1,
    NULL, NULL, NULL
  ),
  (
    '00000000-0000-0000-0000-000000180202',
    '00000000-0000-0000-0000-000000180102',
    1, 'registered', 'Tarpaulin 180.docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'docx', 4096, repeat('b', 64), 'order-files',
    'registered/cancel-180/tarpaulin-original.docx', 'valid', 1,
    'order-files', 'registered/cancel-180/tarpaulin-preview.pdf',
    pg_catalog.now()
  ),
  (
    '00000000-0000-0000-0000-000000180203',
    '00000000-0000-0000-0000-000000180103',
    1, 'registered', 'Locked Photo 180.png', 'image/png', 'png', 4096,
    repeat('c', 64), 'order-files',
    'registered/cancel-180/locked-photo.png', 'valid', 1,
    NULL, NULL, NULL
  ),
  (
    '00000000-0000-0000-0000-000000180204',
    '00000000-0000-0000-0000-000000180104',
    1, 'registered', 'Locked Tarpaulin 180.pdf', 'application/pdf', 'pdf',
    4096, repeat('d', 64), 'order-files',
    'registered/cancel-180/locked-tarpaulin.pdf', 'valid', 1,
    NULL, NULL, NULL
  );

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000180012","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )$$,
  'P0002',
  'SwiftPress active order is unavailable',
  'another customer cannot enumerate the mutable Photo submission'
);
SELECT throws_ok(
  $$SELECT public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180102'
  )$$,
  'P0002',
  'SwiftPress active order is unavailable',
  'another customer cannot enumerate the mutable Tarpaulin submission'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000180011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )->>'status',
  'accepted',
  'owner can cancel a mutable Photo draft'
);
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )->>'status',
  'already_canceled',
  'repeated Photo cancellation is idempotent'
);
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180102'
  )->>'status',
  'accepted',
  'owner can cancel a mutable Tarpaulin draft'
);
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180102'
  )->>'status',
  'already_canceled',
  'repeated Tarpaulin cancellation is idempotent'
);
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180103'
  )->>'status',
  'protected',
  'locked payment-pending Photo submission is protected'
);
SELECT is(
  public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180104'
  )->>'status',
  'protected',
  'locked payment-pending Tarpaulin submission is protected'
);
RESET ROLE;

SELECT is(
  (SELECT status::text FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000180101'),
  'expired',
  'accepted Photo cancellation durably uses expired status'
);
SELECT is(
  (SELECT status::text FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000180102'),
  'expired',
  'accepted Tarpaulin cancellation durably uses expired status'
);
SELECT ok(
  (SELECT status = 'payment_pending'::public.submission_status
          AND configuration_locked_at IS NOT NULL
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000180103'),
  'protected Photo submission remains unchanged'
);
SELECT ok(
  (SELECT status = 'payment_pending'::public.submission_status
          AND configuration_locked_at IS NOT NULL
   FROM public.order_submissions
   WHERE id = '00000000-0000-0000-0000-000000180104'),
  'protected Tarpaulin submission remains unchanged'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims', '{"role":"service_role"}', true
);
SET LOCAL ROLE service_role;
SELECT is(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )->>'cleanup_ready',
  'true',
  'service role finalizes canceled Photo without an AFA row'
);
SELECT ok(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )->'objects' @> '[{"bucket":"order-files","path":"registered/cancel-180/photo-original.jpg"}]'::jsonb,
  'Photo cleanup returns its private original object identity'
);
SELECT is(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180102'
  )->>'cleanup_ready',
  'true',
  'service role finalizes canceled Tarpaulin without an AFA row'
);
SELECT ok(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180102'
  )->'objects' @>
    '[{"bucket":"order-files","path":"registered/cancel-180/tarpaulin-original.docx"},
      {"bucket":"order-files","path":"registered/cancel-180/tarpaulin-preview.pdf"}]'::jsonb,
  'Tarpaulin cleanup returns its private original and preview identities'
);
SELECT is(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180103'
  )->>'cleanup_ready',
  'false',
  'privileged cleanup refuses the submitted and locked Photo artifact'
);
SELECT is(
  public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180104'
  )->>'cleanup_ready',
  'false',
  'privileged cleanup refuses the submitted and locked Tarpaulin artifact'
);
RESET ROLE;

SELECT is(
  (SELECT count(*) FROM public.order_files
   WHERE submission_id IN (
     '00000000-0000-0000-0000-000000180101',
     '00000000-0000-0000-0000-000000180102'
   )
     AND deleted_at IS NOT NULL
     AND deletion_reason = 'active_order_canceled'
     AND retention_delete_at IS NULL),
  2::bigint,
  'cleanup tombstones both transient non-AFA files under the established reason'
);
SELECT is(
  (SELECT count(*) FROM public.order_files
   WHERE submission_id IN (
     '00000000-0000-0000-0000-000000180103',
     '00000000-0000-0000-0000-000000180104'
   )
     AND deleted_at IS NULL
     AND deletion_reason IS NULL),
  2::bigint,
  'submitted and locked non-AFA artifacts remain outside cleanup'
);
SELECT is(
  (SELECT count(*)
   FROM public.file_analyses AS analysis_record
   JOIN public.order_files AS file_record
     ON file_record.id = analysis_record.file_id
   WHERE file_record.submission_id IN (
     '00000000-0000-0000-0000-000000180101',
     '00000000-0000-0000-0000-000000180102',
     '00000000-0000-0000-0000-000000180103',
     '00000000-0000-0000-0000-000000180104'
   )),
  0::bigint,
  'Photo and Tarpaulin cancellation creates no fake file analyses'
);
SELECT is(
  (SELECT count(*)
   FROM public.file_page_analyses AS page_record
   JOIN public.file_analyses AS analysis_record
     ON analysis_record.id = page_record.file_analysis_id
   JOIN public.order_files AS file_record
     ON file_record.id = analysis_record.file_id
   WHERE file_record.submission_id IN (
     '00000000-0000-0000-0000-000000180101',
     '00000000-0000-0000-0000-000000180102',
     '00000000-0000-0000-0000-000000180103',
     '00000000-0000-0000-0000-000000180104'
   )),
  0::bigint,
  'Photo and Tarpaulin cancellation creates no fake page analyses'
);

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-0000-0000-000000180011","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.finalize_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )$$,
  '42501',
  NULL,
  'authenticated cannot directly execute the privileged finalizer'
);
RESET ROLE;

SELECT pg_catalog.set_config(
  'request.jwt.claims', '{"role":"anon"}', true
);
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.request_registered_customer_active_order_cancellation(
    '00000000-0000-0000-0000-000000180101'
  )$$,
  '42501',
  NULL,
  'anon cannot invoke customer cancellation'
);
RESET ROLE;

SELECT ok(
  NOT pg_catalog.has_schema_privilege(
    'swiftpress_registered_order_owner', 'public', 'CREATE'
  )
  AND NOT pg_catalog.has_schema_privilege(
    'swiftpress_file_analysis_owner', 'public', 'CREATE'
  )
  AND NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_registered_order_owner', 'SET'
  )
  AND NOT pg_catalog.pg_has_role(
    'postgres', 'swiftpress_file_analysis_owner', 'SET'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_auth_members AS membership
    WHERE membership.member = 'postgres'::regrole
      AND membership.roleid IN (
        'swiftpress_registered_order_owner'::regrole,
        'swiftpress_file_analysis_owner'::regrole
      )
      AND (membership.inherit_option OR membership.set_option)
  ),
  'migration leaves no owner-role schema CREATE or usable postgres membership'
);

SELECT * FROM finish();
ROLLBACK;
