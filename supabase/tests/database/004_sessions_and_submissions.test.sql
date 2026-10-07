BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SET LOCAL search_path = extensions, public, pg_catalog;

SELECT * FROM no_plan();

-- ============================================================
-- OBJECT EXISTENCE
-- ============================================================

SELECT ok(
  to_regclass('public.guest_sessions') IS NOT NULL,
  'guest_sessions table exists'
);

SELECT ok(
  to_regclass('public.order_submissions') IS NOT NULL,
  'order_submissions table exists'
);

SELECT ok(
  to_regprocedure('public.set_updated_at()') IS NOT NULL,
  'set_updated_at function exists'
);

-- ============================================================
-- COLUMN CONTRACTS
-- ============================================================

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'guest_sessions'
), 12::bigint, 'guest_sessions has 12 columns');

SELECT is((
  SELECT count(*)
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'order_submissions'
), 26::bigint, 'order_submissions has 26 cumulative columns');

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_submissions'
      AND column_name = 'calculation_snapshot'
      AND data_type = 'jsonb'
      AND is_nullable = 'NO'
  ),
  'calculation_snapshot is required jsonb'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_submissions'
      AND column_name = 'uses_provisional_configuration'
      AND data_type = 'boolean'
      AND is_nullable = 'NO'
  ),
  'uses_provisional_configuration exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_submissions'
      AND column_name = 'branch_locked_at'
      AND data_type = 'timestamp with time zone'
  ),
  'branch_locked_at exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_submissions'
      AND column_name = 'configuration_locked_at'
      AND data_type = 'timestamp with time zone'
  ),
  'configuration_locked_at exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'order_submissions'
      AND column_name = 'expires_at'
      AND data_type = 'timestamp with time zone'
  ),
  'submission expires_at exists'
);

-- ============================================================
-- CHECK-CONSTRAINT CONTRACTS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_access_token_hash_not_blank_check'
      AND contype = 'c'
  ),
  'guest token-hash nonblank constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_submission_expiry_check'
      AND contype = 'c'
  ),
  'guest initial-expiration constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_anchoring_history_check'
      AND contype = 'c'
  ),
  'guest anchoring-history constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_termination_timestamp_check'
      AND contype = 'c'
  ),
  'guest termination-timestamp constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_termination_after_anchor_check'
      AND contype = 'c'
  ),
  'guest termination-after-anchor constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_status_state_check'
      AND contype = 'c'
  ),
  'guest status-state constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.guest_sessions'::regclass
      AND conname =
        'guest_sessions_sanitized_state_check'
      AND contype = 'c'
  ),
  'guest sanitization-state constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.order_submissions'::regclass
      AND conname =
        'order_submissions_ownership_check'
      AND contype = 'c'
  ),
  'submission ownership constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.order_submissions'::regclass
      AND conname =
        'order_submissions_walk_in_service_check'
      AND contype = 'c'
  ),
  'walk-in service constraint exists'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid =
      'public.order_submissions'::regclass
      AND conname =
        'order_submissions_total_calculation_check'
      AND contype = 'c'
  ),
  'submission total-calculation constraint exists'
);

-- ============================================================
-- SIX EXACT ON DELETE RESTRICT FOREIGN KEYS
--
-- confdeltype = 'r' means ON DELETE RESTRICT.
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'guest_sessions_branch_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.guest_sessions'::regclass
      AND confrelid =
        'public.branches'::regclass
      AND confdeltype = 'r'
  ),
  'guest_sessions.branch_id references branches with ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'order_submissions_branch_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_submissions'::regclass
      AND confrelid =
        'public.branches'::regclass
      AND confdeltype = 'r'
  ),
  'order_submissions.branch_id references branches with ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'order_submissions_customer_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_submissions'::regclass
      AND confrelid =
        'public.profiles'::regclass
      AND confdeltype = 'r'
  ),
  'order_submissions.customer_id references profiles with ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname =
      'order_submissions_guest_session_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_submissions'::regclass
      AND confrelid =
        'public.guest_sessions'::regclass
      AND confdeltype = 'r'
  ),
  'order_submissions.guest_session_id references guest_sessions with ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'order_submissions_service_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_submissions'::regclass
      AND confrelid =
        'public.services'::regclass
      AND confdeltype = 'r'
  ),
  'order_submissions.service_code references services with ON DELETE RESTRICT'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname =
      'order_submissions_photo_option_fkey'
      AND contype = 'f'
      AND conrelid =
        'public.order_submissions'::regclass
      AND confrelid =
        'public.photo_print_options'::regclass
      AND confdeltype = 'r'
  ),
  'order_submissions.photo_option_id references photo_print_options with ON DELETE RESTRICT'
);

-- ============================================================
-- INDEXES AND TRIGGERS
-- ============================================================

SELECT ok(
  EXISTS (
    SELECT 1
    FROM pg_index
    WHERE indexrelid =
      to_regclass('public.guest_sessions_token_hash_uidx')
      AND indisunique = true
  ),
  'named unique guest token-hash index exists'
);

SELECT ok(
  to_regclass(
    'public.guest_sessions_submission_expiry_idx'
  ) IS NOT NULL,
  'guest initial-expiry index exists'
);

SELECT ok(
  to_regclass(
    'public.guest_sessions_fallback_expiry_idx'
  ) IS NOT NULL,
  'guest fallback-expiry index exists'
);

SELECT ok(
  to_regclass(
    'public.guest_sessions_branch_status_idx'
  ) IS NOT NULL,
  'guest branch-status index exists'
);

SELECT ok(
  to_regclass(
    'public.submissions_customer_status_idx'
  ) IS NOT NULL,
  'customer submission-history index exists'
);

SELECT ok(
  to_regclass(
    'public.submissions_guest_session_idx'
  ) IS NOT NULL,
  'guest-session submission index exists'
);

SELECT ok(
  to_regclass(
    'public.submissions_branch_status_idx'
  ) IS NOT NULL,
  'branch submission-workload index exists'
);

SELECT ok(
  to_regclass(
    'public.submissions_service_idx'
  ) IS NOT NULL,
  'service submission-history index exists'
);

SELECT is((
  SELECT count(*)
  FROM pg_trigger
  WHERE tgname IN (
    'set_guest_sessions_updated_at',
    'set_order_submissions_updated_at'
  )
    AND NOT tgisinternal
), 2::bigint, 'both updated_at triggers exist');

-- ============================================================
-- SEED-COMPATIBLE FIXED SERVICE SETUP
-- ============================================================

INSERT INTO public.services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
)
VALUES
(
  'bw_print',
  'B&W Print',
  true,
  true,
  true,
  10,
  ARRAY['pdf', 'docx'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ],
  'standard',
  'queue_based'
),
(
  'photo_print',
  'Photo Print',
  true,
  true,
  false,
  10,
  ARRAY['jpg', 'jpeg', 'png'],
  ARRAY['image/jpeg', 'image/png'],
  'standard',
  'queue_based'
),
(
  'tarpaulin_printing',
  'Tarpaulin Printing',
  true,
  false,
  false,
  1,
  ARRAY['pdf', 'docx', 'png', 'jpg', 'jpeg'],
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'image/png',
    'image/jpeg'
  ],
  'tarpaulin',
  'production_window'
)
ON CONFLICT (code) DO NOTHING;

WITH expected_services (
  code,
  display_name,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode
) AS (
  VALUES
  (
    'bw_print',
    'B&W Print',
    true,
    true,
    true,
    10,
    ARRAY['pdf', 'docx']::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    ]::text[],
    'standard',
    'queue_based'
  ),
  (
    'photo_print',
    'Photo Print',
    true,
    true,
    false,
    10,
    ARRAY['jpg', 'jpeg', 'png']::text[],
    ARRAY['image/jpeg', 'image/png']::text[],
    'standard',
    'queue_based'
  ),
  (
    'tarpaulin_printing',
    'Tarpaulin Printing',
    true,
    false,
    false,
    1,
    ARRAY[
      'pdf',
      'docx',
      'png',
      'jpg',
      'jpeg'
    ]::text[],
    ARRAY[
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'image/png',
      'image/jpeg'
    ]::text[],
    'tarpaulin',
    'production_window'
  )
)
SELECT is((
  SELECT count(*)
  FROM expected_services AS expected
  JOIN public.services AS actual
    ON actual.code = expected.code
  WHERE actual.display_name = expected.display_name
    AND actual.is_active = true
    AND actual.allows_registered_orders =
      expected.allows_registered_orders
    AND actual.allows_walk_in_orders =
      expected.allows_walk_in_orders
    AND actual.requires_afa =
      expected.requires_afa
    AND actual.maximum_files =
      expected.maximum_files
    AND actual.allowed_extensions @>
      expected.allowed_extensions
    AND actual.allowed_extensions <@
      expected.allowed_extensions
    AND actual.allowed_mime_types @>
      expected.allowed_mime_types
    AND actual.allowed_mime_types <@
      expected.allowed_mime_types
    AND actual.queue_lane::text =
      expected.queue_lane
    AND actual.estimate_mode::text =
      expected.estimate_mode
), 3::bigint, 'fixed services match their approved contracts');

-- ============================================================
-- TEST-SPECIFIC PHOTO PRINT OPTION
-- ============================================================

INSERT INTO public.photo_print_options (
  code,
  category,
  display_name
)
VALUES (
  'test_loose_4r_004',
  'loose_print',
  'Test Loose 4R 004'
)
ON CONFLICT (code) DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.photo_print_options
  WHERE code = 'test_loose_4r_004'
    AND category = 'loose_print'
    AND display_name = 'Test Loose 4R 004'
    AND included_quantity IS NULL
    AND is_orderable = true
    AND is_active = true
), 1::bigint, 'test Photo Print option matches its contract');

-- ============================================================
-- TEST-SPECIFIC BRANCH
-- ============================================================

INSERT INTO public.branches (
  id,
  name,
  address
)
VALUES (
  '00000000-0000-0000-0000-000000040001',
  'Sessions Regression Branch 004',
  'Sessions Regression Address 004'
)
ON CONFLICT DO NOTHING;
UPDATE public.branches SET is_active=true, operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-0000-0000-000000040001';

SELECT is((
  SELECT count(*)
  FROM public.branches
  WHERE id =
    '00000000-0000-0000-0000-000000040001'
    AND name = 'Sessions Regression Branch 004'
    AND address = 'Sessions Regression Address 004'
), 1::bigint, 'test branch matches its contract');

-- ============================================================
-- TEST-SPECIFIC REGISTERED CUSTOMER
-- ============================================================

INSERT INTO auth.users (
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000040002',
  'authenticated',
  'authenticated',
  'swiftpress-submission-test-004@example.invalid',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM auth.users
  WHERE id =
    '00000000-0000-0000-0000-000000040002'
    AND email =
      'swiftpress-submission-test-004@example.invalid'
    AND aud = 'authenticated'
    AND role = 'authenticated'
), 1::bigint, 'test auth user matches its contract');

INSERT INTO public.profiles (
  id,
  full_name,
  role
)
VALUES (
  '00000000-0000-0000-0000-000000040002',
  'Submission Test Customer 004',
  'customer'
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.profiles
  WHERE id =
    '00000000-0000-0000-0000-000000040002'
    AND full_name = 'Submission Test Customer 004'
    AND role = 'customer'
    AND branch_id IS NULL
    AND is_active = true
), 1::bigint, 'test customer matches its contract');

-- ============================================================
-- TOKEN-HASH FIELD STRUCTURE
--
-- The following strings are structural test placeholders.
-- They are not cryptographically generated hashes.
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '   '
    )
  $$,
  '23514',
  NULL::text,
  'blank access-token hashes are rejected'
);

-- ============================================================
-- VALID OPEN SESSION AND DEFAULT INITIAL EXPIRATION
-- ============================================================

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash
)
VALUES (
  '00000000-0000-0000-0000-000000040101',
  '00000000-0000-0000-0000-000000040001',
  'test_guest_token_hash_open_004'
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.guest_sessions
  WHERE id =
    '00000000-0000-0000-0000-000000040101'
    AND branch_id =
      '00000000-0000-0000-0000-000000040001'
    AND access_token_hash =
      'test_guest_token_hash_open_004'
    AND status = 'open'
    AND anchored_at IS NULL
    AND fallback_expires_at IS NULL
    AND terminated_at IS NULL
    AND termination_reason IS NULL
    AND sanitized_at IS NULL
), 1::bigint, 'valid Open session matches its contract');

SELECT ok(
  (
    SELECT submission_expires_at =
      created_at + interval '30 minutes'
    FROM public.guest_sessions
    WHERE id =
      '00000000-0000-0000-0000-000000040101'
  ),
  'Open session receives the default 30-minute initial expiration'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_guest_token_hash_open_004'
    )
  $$,
  '23505',
  NULL::text,
  'duplicate access-token hashes are rejected'
);

-- ============================================================
-- INITIAL-EXPIRATION TEMPORAL REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      submission_expires_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_expiry_equal_created_004',
      '2026-01-01 00:00:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'initial expiration cannot equal creation time'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      submission_expires_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_expiry_before_created_004',
      '2025-12-31 23:59:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'initial expiration cannot precede creation time'
);

-- ============================================================
-- GENERAL ANCHORING-HISTORY REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      terminated_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchor_before_created_004',
      'terminated',
      '2026-01-01 01:30:00+00',
      '2026-01-01 00:00:00+00',
      '2026-01-04 00:00:00+00',
      '2026-01-01 02:00:00+00',
      'order_completed',
      '2026-01-01 01:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'anchoring cannot precede session creation'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      terminated_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_terminated_anchor_only_004',
      'terminated',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-01 01:00:00+00',
      'order_completed',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Terminated sessions reject anchored_at without fallback_expires_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      fallback_expires_at,
      terminated_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_terminated_fallback_only_004',
      'terminated',
      '2026-01-01 00:30:00+00',
      '2026-01-04 00:15:00+00',
      '2026-01-01 01:00:00+00',
      'order_completed',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Terminated sessions reject fallback_expires_at without anchored_at'
);

-- ============================================================
-- TERMINATION AND SANITIZATION TEMPORAL REJECTIONS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      terminated_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_termination_before_created_004',
      'terminated',
      '2026-01-01 01:30:00+00',
      '2026-01-01 00:59:00+00',
      'submission_timeout',
      '2026-01-01 01:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'termination cannot precede session creation'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      terminated_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_termination_before_anchor_004',
      'terminated',
      '2026-01-01 00:30:00+00',
      '2026-01-01 01:00:00+00',
      '2026-01-04 01:00:00+00',
      '2026-01-01 00:59:00+00',
      'order_completed',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'termination cannot precede anchoring'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      terminated_at,
      termination_reason,
      sanitized_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_sanitized_before_termination_004',
      'terminated',
      '2026-01-01 00:30:00+00',
      '2026-01-01 01:00:00+00',
      'submission_timeout',
      '2026-01-01 00:59:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'sanitization cannot precede termination'
);

-- ============================================================
-- INVALID OPEN STATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      anchored_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_open_with_anchor_004',
      'open',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'Open sessions cannot have anchored_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      fallback_expires_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_open_with_fallback_004',
      'open',
      now() + interval '72 hours'
    )
  $$,
  '23514',
  NULL::text,
  'Open sessions cannot have fallback_expires_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      terminated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_open_with_terminated_at_004',
      'open',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'Open sessions cannot have terminated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      termination_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_open_with_reason_004',
      'open',
      'submission_timeout'
    )
  $$,
  '23514',
  NULL::text,
  'Open sessions cannot have termination_reason'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      sanitized_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_open_with_sanitized_at_004',
      'open',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'Open sessions cannot have sanitized_at'
);

-- ============================================================
-- INVALID ANCHORED STATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      fallback_expires_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_without_anchor_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-04 00:15:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored sessions require anchored_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_without_fallback_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored sessions require fallback_expires_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_equal_fallback_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored fallback expiration must be later than anchoring'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_earlier_fallback_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-01 00:14:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored fallback expiration cannot precede anchoring'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      terminated_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_with_termination_time_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-04 00:15:00+00',
      '2026-01-01 01:00:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored sessions cannot have terminated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      termination_reason,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_with_reason_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-04 00:15:00+00',
      'fallback_timeout',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored sessions cannot have termination_reason'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      submission_expires_at,
      anchored_at,
      fallback_expires_at,
      sanitized_at,
      created_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_anchored_with_sanitized_at_004',
      'anchored',
      '2026-01-01 00:30:00+00',
      '2026-01-01 00:15:00+00',
      '2026-01-04 00:15:00+00',
      '2026-01-01 01:00:00+00',
      '2026-01-01 00:00:00+00'
    )
  $$,
  '23514',
  NULL::text,
  'Anchored sessions cannot have sanitized_at'
);

-- ============================================================
-- VALID ANCHORED SESSION WITH APPROVED 72-HOUR FALLBACK
-- ============================================================

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash,
  status,
  submission_expires_at,
  anchored_at,
  fallback_expires_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000040102',
  '00000000-0000-0000-0000-000000040001',
  'test_guest_token_hash_anchored_004',
  'anchored',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:15:00+00',
  '2026-01-01 00:15:00+00'::timestamptz
    + interval '72 hours',
  '2026-01-01 00:00:00+00',
  '2026-01-01 00:00:00+00'
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.guest_sessions
  WHERE id =
    '00000000-0000-0000-0000-000000040102'
    AND access_token_hash =
      'test_guest_token_hash_anchored_004'
    AND status = 'anchored'
    AND anchored_at =
      '2026-01-01 00:15:00+00'::timestamptz
    AND fallback_expires_at =
      anchored_at + interval '72 hours'
    AND terminated_at IS NULL
    AND termination_reason IS NULL
    AND sanitized_at IS NULL
), 1::bigint,
  'valid Anchored session uses the approved 72-hour fallback fixture'
);

-- ============================================================
-- INVALID TERMINATED STATES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      termination_reason
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_terminated_without_time_004',
      'terminated',
      'submission_timeout'
    )
  $$,
  '23514',
  NULL::text,
  'Terminated sessions require terminated_at'
);

SELECT throws_ok(
  $$
    INSERT INTO public.guest_sessions (
      branch_id,
      access_token_hash,
      status,
      terminated_at
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'test_terminated_without_reason_004',
      'terminated',
      now()
    )
  $$,
  '23514',
  NULL::text,
  'Terminated sessions require termination_reason'
);

-- ============================================================
-- VALID UNANCHORED TERMINATED SESSION
--
-- The reason is a fixture only. This does not establish a
-- reason-to-history mapping.
-- ============================================================

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash,
  status,
  submission_expires_at,
  terminated_at,
  termination_reason,
  sanitized_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000040103',
  '00000000-0000-0000-0000-000000040001',
  'test_guest_token_hash_unanchored_terminated_004',
  'terminated',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:30:00+00',
  'submission_timeout',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:00:00+00',
  '2026-01-01 00:00:00+00'
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.guest_sessions
  WHERE id =
    '00000000-0000-0000-0000-000000040103'
    AND status = 'terminated'
    AND anchored_at IS NULL
    AND fallback_expires_at IS NULL
    AND terminated_at IS NOT NULL
    AND termination_reason IS NOT NULL
    AND sanitized_at = terminated_at
), 1::bigint,
  'valid unanchored Terminated session permits sanitization at termination'
);

-- ============================================================
-- VALID PREVIOUSLY ANCHORED TERMINATED SESSION
--
-- The reason is a fixture only. This does not establish a
-- reason-to-history mapping.
-- ============================================================

INSERT INTO public.guest_sessions (
  id,
  branch_id,
  access_token_hash,
  status,
  submission_expires_at,
  anchored_at,
  fallback_expires_at,
  terminated_at,
  termination_reason,
  sanitized_at,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000040104',
  '00000000-0000-0000-0000-000000040001',
  'test_guest_token_hash_anchored_terminated_004',
  'terminated',
  '2026-01-01 00:30:00+00',
  '2026-01-01 00:15:00+00',
  '2026-01-01 00:15:00+00'::timestamptz
    + interval '72 hours',
  '2026-01-01 01:00:00+00',
  'order_completed',
  '2026-01-01 01:05:00+00',
  '2026-01-01 00:00:00+00',
  '2026-01-01 00:00:00+00'
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.guest_sessions
  WHERE id =
    '00000000-0000-0000-0000-000000040104'
    AND status = 'terminated'
    AND anchored_at =
      '2026-01-01 00:15:00+00'::timestamptz
    AND fallback_expires_at =
      anchored_at + interval '72 hours'
    AND terminated_at >= anchored_at
    AND termination_reason IS NOT NULL
    AND sanitized_at > terminated_at
), 1::bigint,
  'valid previously Anchored Terminated session preserves chronological history'
);

-- ============================================================
-- REGISTERED OWNERSHIP: INVALID CASES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'bw_print',
      'registered'
    )
  $$,
  '23514',
  NULL::text,
  'Registered submissions reject a missing customer'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040101',
      'bw_print',
      'registered'
    )
  $$,
  '23514',
  NULL::text,
  'Registered submissions reject a populated guest session'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      '00000000-0000-0000-0000-000000040101',
      'bw_print',
      'registered'
    )
  $$,
  '23514',
  NULL::text,
  'Registered submissions reject both owner fields'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      NULL,
      NULL,
      'bw_print',
      'registered'
    )
  $$,
  '23514',
  NULL::text,
  'Registered submissions reject neither owner'
);

-- ============================================================
-- WALK-IN OWNERSHIP: INVALID CASES
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      'photo_print',
      'walk_in'
    )
  $$,
  '23514',
  NULL::text,
  'Walk-in submissions reject a missing guest session'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'photo_print',
      'walk_in'
    )
  $$,
  '23514',
  NULL::text,
  'Walk-in submissions reject a populated customer'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      '00000000-0000-0000-0000-000000040101',
      'photo_print',
      'walk_in'
    )
  $$,
  '23514',
  NULL::text,
  'Walk-in submissions reject both owner fields'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      NULL,
      NULL,
      'photo_print',
      'walk_in'
    )
  $$,
  '23514',
  NULL::text,
  'Walk-in submissions reject neither owner'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      guest_session_id,
      service_code,
      order_type
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040101',
      'tarpaulin_printing',
      'walk_in'
    )
  $$,
  '23514',
  NULL::text,
  'Walk-in submissions reject Tarpaulin Printing'
);

-- ============================================================
-- VALID REGISTERED SUBMISSION
-- ============================================================

INSERT INTO public.order_submissions (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type,
  paper_size,
  quantity,
  total_pages,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount
)
VALUES (
  '00000000-0000-0000-0000-000000040201',
  '00000000-0000-0000-0000-000000040001',
  '00000000-0000-0000-0000-000000040002',
  'bw_print',
  'registered',
  'short',
  2,
  10,
  20.00,
  5.00,
  0.00,
  25.00
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.order_submissions
  WHERE id =
    '00000000-0000-0000-0000-000000040201'
    AND branch_id =
      '00000000-0000-0000-0000-000000040001'
    AND order_type = 'registered'
    AND customer_id =
      '00000000-0000-0000-0000-000000040002'
    AND guest_session_id IS NULL
    AND service_code = 'bw_print'
    AND status = 'draft'
    AND subtotal_amount = 20.00
    AND finishing_amount = 5.00
    AND addon_amount = 0.00
    AND total_amount = 25.00
), 1::bigint, 'valid Registered submission matches its contract');

-- ============================================================
-- VALID WALK-IN SUBMISSION
-- ============================================================

INSERT INTO public.order_submissions (
  id,
  branch_id,
  guest_session_id,
  service_code,
  order_type,
  photo_option_id,
  photo_material,
  quantity,
  subtotal_amount,
  finishing_amount,
  addon_amount,
  total_amount
)
VALUES (
  '00000000-0000-0000-0000-000000040202',
  '00000000-0000-0000-0000-000000040001',
  '00000000-0000-0000-0000-000000040101',
  'photo_print',
  'walk_in',
  (
    SELECT id
    FROM public.photo_print_options
    WHERE code = 'test_loose_4r_004'
  ),
  'glossy',
  4,
  40.00,
  0.00,
  0.00,
  40.00
)
ON CONFLICT DO NOTHING;

SELECT is((
  SELECT count(*)
  FROM public.order_submissions
  WHERE id =
    '00000000-0000-0000-0000-000000040202'
    AND branch_id =
      '00000000-0000-0000-0000-000000040001'
    AND order_type = 'walk_in'
    AND guest_session_id =
      '00000000-0000-0000-0000-000000040101'
    AND customer_id IS NULL
    AND service_code = 'photo_print'
    AND photo_option_id = (
      SELECT id
      FROM public.photo_print_options
      WHERE code = 'test_loose_4r_004'
    )
    AND quantity = 4
    AND total_amount = 40.00
), 1::bigint, 'valid Walk-in submission matches its contract');

-- ============================================================
-- QUANTITY AND BOOK-METADATA CONSTRAINTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      0
    )
  $$,
  '23514',
  NULL::text,
  'submission quantity rejects zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      quantity
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'submission quantity rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      book_title_line_count
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'book title-line count rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      book_name_count
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'book name count rejects negative values'
);

-- ============================================================
-- TOTAL-PAGE CONSTRAINTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      total_pages
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      0
    )
  $$,
  '23514',
  NULL::text,
  'nonnull total pages reject zero'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      total_pages
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      -1
    )
  $$,
  '23514',
  NULL::text,
  'nonnull total pages reject negative values'
);

-- ============================================================
-- SEPARATE MONETARY CONSTRAINT TESTS
-- ============================================================

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      subtotal_amount,
      finishing_amount,
      addon_amount,
      total_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      -1.00,
      1.00,
      0.00,
      0.00
    )
  $$,
  '23514',
  NULL::text,
  'subtotal rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      subtotal_amount,
      finishing_amount,
      addon_amount,
      total_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      1.00,
      -1.00,
      0.00,
      0.00
    )
  $$,
  '23514',
  NULL::text,
  'finishing amount rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      subtotal_amount,
      finishing_amount,
      addon_amount,
      total_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      1.00,
      0.00,
      -1.00,
      0.00
    )
  $$,
  '23514',
  NULL::text,
  'add-on amount rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      subtotal_amount,
      finishing_amount,
      addon_amount,
      total_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      0.00,
      0.00,
      0.00,
      -1.00
    )
  $$,
  '23514',
  NULL::text,
  'total amount rejects negative values'
);

SELECT throws_ok(
  $$
    INSERT INTO public.order_submissions (
      branch_id,
      customer_id,
      service_code,
      order_type,
      subtotal_amount,
      finishing_amount,
      addon_amount,
      total_amount
    )
    VALUES (
      '00000000-0000-0000-0000-000000040001',
      '00000000-0000-0000-0000-000000040002',
      'bw_print',
      'registered',
      10.00,
      2.00,
      3.00,
      99.00
    )
  $$,
  '23514',
  NULL::text,
  'total amount must equal all cost components'
);

-- ============================================================
-- BEHAVIORAL DELETE RESTRICTIONS
--
-- Explicit catalog tests above identify each relationship.
-- These tests additionally verify operational deletion failure.
-- ============================================================

SELECT throws_ok(
  $$
    DELETE FROM public.guest_sessions
    WHERE id =
      '00000000-0000-0000-0000-000000040101'
  $$,
  '23503',
  NULL::text,
  'referenced guest sessions cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.services
    WHERE code = 'bw_print'
  $$,
  '23503',
  NULL::text,
  'referenced services cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.branches
    WHERE id =
      '00000000-0000-0000-0000-000000040001'
  $$,
  '23503',
  NULL::text,
  'referenced branches cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.profiles
    WHERE id =
      '00000000-0000-0000-0000-000000040002'
  $$,
  '23503',
  NULL::text,
  'referenced customer profiles cannot be deleted'
);

SELECT throws_ok(
  $$
    DELETE FROM public.photo_print_options
    WHERE code = 'test_loose_4r_004'
  $$,
  '23503',
  NULL::text,
  'referenced Photo Print options cannot be deleted'
);

-- ============================================================
-- DATABASE-CONTROLLED TIMESTAMPS
-- ============================================================

UPDATE public.guest_sessions
SET
  submission_expires_at =
    submission_expires_at + interval '1 minute',
  updated_at = '2000-01-01 00:00:00+00'
WHERE id =
  '00000000-0000-0000-0000-000000040101';

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.guest_sessions
    WHERE id =
      '00000000-0000-0000-0000-000000040101'
  ),
  'guest-session updated_at is database-controlled'
);

UPDATE public.order_submissions
SET
  calculation_snapshot =
    '{"verified_by":"test_004"}'::jsonb,
  updated_at = '2000-01-01 00:00:00+00'
WHERE id =
  '00000000-0000-0000-0000-000000040201';

SELECT ok(
  (
    SELECT updated_at <>
      '2000-01-01 00:00:00+00'::timestamptz
    FROM public.order_submissions
    WHERE id =
      '00000000-0000-0000-0000-000000040201'
  ),
  'submission updated_at is database-controlled'
);

SELECT * FROM finish();

ROLLBACK;
