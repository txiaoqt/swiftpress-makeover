BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SELECT plan(17);

-- ============================================================
-- VIEW IDENTITY
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM pg_class AS relation_record
    JOIN pg_namespace AS namespace_record
      ON namespace_record.oid =
        relation_record.relnamespace
    WHERE namespace_record.nspname = 'public'
      AND relation_record.relname =
        'public_service_catalog'
      AND relation_record.relkind = 'v'
  ),
  1::bigint,
  'public_service_catalog exists exactly once as a normal view'
);

-- ============================================================
-- EXACT PUBLIC-SAFE COLUMN CONTRACT
-- ============================================================

SELECT is(
  (
    SELECT array_agg(
      column_record.column_name::text
      ORDER BY column_record.ordinal_position
    )
    FROM information_schema.columns AS column_record
    WHERE column_record.table_schema = 'public'
      AND column_record.table_name =
        'public_service_catalog'
  ),
  ARRAY[
    'code',
    'display_name',
    'allows_registered_orders',
    'allows_walk_in_orders',
    'maximum_files',
    'maximum_file_size_bytes',
    'allowed_extensions',
    'allowed_mime_types',
    'sort_order'
  ]::text[],
  'public_service_catalog exposes exactly the approved nine columns'
);

SELECT is(
  (
    SELECT array_agg(
      column_record.udt_name::text
      ORDER BY column_record.ordinal_position
    )
    FROM information_schema.columns AS column_record
    WHERE column_record.table_schema = 'public'
      AND column_record.table_name =
        'public_service_catalog'
  ),
  ARRAY[
    'text',
    'text',
    'bool',
    'bool',
    'int2',
    'int8',
    '_text',
    '_text',
    'int2'
  ]::text[],
  'public_service_catalog exposes the approved PostgreSQL types'
);

-- ============================================================
-- PUBLIC / APPLICATION ROLE PRIVILEGES
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.table_privileges AS privilege_record
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.table_name =
        'public_service_catalog'
      AND privilege_record.grantee = 'PUBLIC'
  ),
  0::bigint,
  'PUBLIC has no privilege on public_service_catalog'
);

SELECT ok(
  has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'SELECT'
  ),
  'anon has SELECT on the approved public-safe service view'
);

SELECT ok(
  has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'SELECT'
  ),
  'authenticated has SELECT on the approved public-safe service view'
);

SELECT ok(
  NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.public_service_catalog',
    'TRIGGER'
  ),
  'anon has no mutation or administrative privilege on the view'
);

SELECT ok(
  NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'TRIGGER'
  ),
  'authenticated has no mutation or administrative privilege on the view'
);

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.table_privileges AS privilege_record
    WHERE privilege_record.table_schema = 'public'
      AND privilege_record.table_name =
        'public_service_catalog'
      AND privilege_record.grantee IN (
        'anon',
        'authenticated'
      )
      AND privilege_record.privilege_type = 'SELECT'
      AND privilege_record.is_grantable = 'NO'
  ),
  2::bigint,
  'anon and authenticated receive exactly non-grantable SELECT access'
);

-- ============================================================
-- MIGRATION 37 BASE-TABLE LOCKDOWN PRESERVATION
-- ============================================================

SELECT ok(
  NOT has_table_privilege(
    'anon',
    'public.services',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'anon',
    'public.services',
    'TRIGGER'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'SELECT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'INSERT'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'UPDATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'DELETE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'TRUNCATE'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'REFERENCES'
  )
  AND NOT has_table_privilege(
    'authenticated',
    'public.services',
    'TRIGGER'
  ),
  'view access does not restore direct services-table privileges'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM pg_attribute AS attribute_record
    WHERE attribute_record.attrelid =
        'public.services'::regclass
      AND attribute_record.attnum > 0
      AND NOT attribute_record.attisdropped
      AND (
        has_column_privilege(
          'anon',
          'public.services',
          attribute_record.attname,
          'SELECT'
        )
        OR has_column_privilege(
          'authenticated',
          'public.services',
          attribute_record.attname,
          'SELECT'
        )
      )
  ),
  'view access does not restore direct services-column SELECT'
);

-- ============================================================
-- SCHEMA / RLS BOUNDARY
-- ============================================================

SELECT ok(
  has_schema_privilege(
    'anon',
    'public',
    'USAGE'
  )
  AND has_schema_privilege(
    'authenticated',
    'public',
    'USAGE'
  ),
  'browser-facing roles retain schema usage needed for the safe view'
);

SELECT is(
  (
    SELECT relation_record.relrowsecurity
    FROM pg_class AS relation_record
    WHERE relation_record.oid =
      'public.services'::regclass
  ),
  false,
  'this package does not enable RLS on public.services'
);

-- ============================================================
-- DURABLE ACTIVE / INACTIVE SERVICE FIXTURES
--
-- This test isolates the public-safe view contract from current
-- and future USER triggers on public.services.
--
-- Internal PostgreSQL constraint triggers remain enabled.
-- All fixture changes are removed by the final ROLLBACK.
-- ============================================================

ALTER TABLE public.services
  DISABLE TRIGGER USER;

INSERT INTO public.services (
  code,
  display_name,
  is_active,
  allows_registered_orders,
  allows_walk_in_orders,
  requires_afa,
  maximum_files,
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types,
  queue_lane,
  estimate_mode,
  is_provisional,
  provisional_note,
  sort_order
)
VALUES
  (
    'bw_print',
    'DBSEC 3 Active B&W 037',
    true,
    true,
    true,
    true,
    10,
    104857600,
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'standard',
    'queue_based',
    false,
    NULL,
    11
  ),
  (
    'photo_print',
    'DBSEC 3 Inactive Photo 037',
    false,
    true,
    true,
    false,
    10,
    104857600,
    ARRAY['jpg'],
    ARRAY['image/jpeg'],
    'standard',
    'queue_based',
    false,
    NULL,
    22
  ),
  (
    'tarpaulin_printing',
    'DBSEC 3 Active Tarpaulin 037',
    true,
    true,
    false,
    false,
    1,
    104857600,
    ARRAY['pdf'],
    ARRAY['application/pdf'],
    'tarpaulin',
    'production_window',
    false,
    NULL,
    33
  )
ON CONFLICT (code)
DO UPDATE SET
  display_name =
    EXCLUDED.display_name,
  is_active =
    EXCLUDED.is_active,
  allows_registered_orders =
    EXCLUDED.allows_registered_orders,
  allows_walk_in_orders =
    EXCLUDED.allows_walk_in_orders,
  requires_afa =
    EXCLUDED.requires_afa,
  maximum_files =
    EXCLUDED.maximum_files,
  maximum_file_size_bytes =
    EXCLUDED.maximum_file_size_bytes,
  allowed_extensions =
    EXCLUDED.allowed_extensions,
  allowed_mime_types =
    EXCLUDED.allowed_mime_types,
  queue_lane =
    EXCLUDED.queue_lane,
  estimate_mode =
    EXCLUDED.estimate_mode,
  is_provisional =
    EXCLUDED.is_provisional,
  provisional_note =
    EXCLUDED.provisional_note,
  sort_order =
    EXCLUDED.sort_order;

-- ============================================================
-- ACTIVE / INACTIVE VIEW BEHAVIOR
-- ============================================================

SELECT is(
  (
    SELECT
      service_record.code
      || '|'
      || service_record.display_name
      || '|'
      || service_record.allows_registered_orders::text
      || '|'
      || service_record.allows_walk_in_orders::text
      || '|'
      || service_record.maximum_files::text
      || '|'
      || service_record.maximum_file_size_bytes::text
      || '|'
      || array_to_string(
        service_record.allowed_extensions,
        ','
      )
      || '|'
      || array_to_string(
        service_record.allowed_mime_types,
        ','
      )
      || '|'
      || service_record.sort_order::text
    FROM public.public_service_catalog AS service_record
    WHERE service_record.code = 'bw_print'
  ),
  'bw_print|DBSEC 3 Active B&W 037|true|true|10|104857600|pdf|application/pdf|11',
  'an active service is exposed with exactly the approved safe values'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.public_service_catalog AS service_record
    WHERE service_record.code = 'photo_print'
  ),
  0::bigint,
  'an inactive service is excluded from public_service_catalog'
);

SELECT is(
  (
    SELECT
      service_record.allows_registered_orders::text
      || '|'
      || service_record.allows_walk_in_orders::text
      || '|'
      || service_record.maximum_files::text
    FROM public.public_service_catalog AS service_record
    WHERE service_record.code =
      'tarpaulin_printing'
  ),
  'true|false|1',
  'tarpaulin public eligibility and maximum-file contract are preserved'
);

-- ============================================================
-- INTERNAL CONFIGURATION NON-EXPOSURE
-- ============================================================

SELECT is(
  (
    SELECT count(*)
    FROM information_schema.columns AS column_record
    WHERE column_record.table_schema = 'public'
      AND column_record.table_name =
        'public_service_catalog'
      AND column_record.column_name IN (
        'is_active',
        'requires_afa',
        'queue_lane',
        'estimate_mode',
        'is_provisional',
        'provisional_note',
        'created_at',
        'updated_at'
      )
  ),
  0::bigint,
  'internal service configuration fields are not exposed by the public-safe view'
);

SELECT * FROM finish();

ROLLBACK;