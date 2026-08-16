BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap
WITH SCHEMA extensions;

SET LOCAL search_path =
  extensions,
  public,
  pg_catalog;

SELECT plan(16);

SELECT is(
  (SELECT count(*) FROM public.services),
  5::bigint,
  'exactly five persistent services exist'
);

SELECT is(
  (
    SELECT array_agg(service_record.code ORDER BY service_record.code)
    FROM public.services AS service_record
  ),
  ARRAY[
    'book_binding',
    'bw_print',
    'colored_print',
    'photo_print',
    'tarpaulin_printing'
  ]::text[],
  'the persistent service catalog contains exactly the five approved codes'
);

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
      'colored_print',
      'Colored Print',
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
      'book_binding',
      'Book Binding',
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
      ARRAY['pdf', 'docx', 'png', 'jpg', 'jpeg']::text[],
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
SELECT is(
  (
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
      AND actual.requires_afa = expected.requires_afa
      AND actual.maximum_files = expected.maximum_files
      AND actual.allowed_extensions = expected.allowed_extensions
      AND actual.allowed_mime_types = expected.allowed_mime_types
      AND actual.queue_lane::text = expected.queue_lane
      AND actual.estimate_mode::text = expected.estimate_mode
  ),
  5::bigint,
  'all five services have the exact canonical initial operational configuration'
);

SELECT is(
  (
    SELECT count(*)
    FROM public.services AS service_record
    WHERE service_record.maximum_file_size_bytes = 104857600
  ),
  5::bigint,
  'all five services use the established 100 MB maximum-file-size default'
);

SELECT is(
  (SELECT count(*) FROM public.services WHERE code = 'scanned_document'),
  0::bigint,
  'Scanned Document is not a service'
);

SELECT is(
  (SELECT count(*) FROM public.services WHERE code = 'photo_studio'),
  0::bigint,
  'Photo Studio is not a service'
);

SELECT is(
  (
    SELECT array_agg(service_record.code ORDER BY service_record.code)
    FROM public.services AS service_record
    WHERE service_record.requires_afa
  ),
  ARRAY['book_binding', 'bw_print', 'colored_print']::text[],
  'the AFA service family is exact'
);

SELECT is(
  (
    SELECT array_agg(service_record.code ORDER BY service_record.code)
    FROM public.services AS service_record
    WHERE NOT service_record.requires_afa
  ),
  ARRAY['photo_print', 'tarpaulin_printing']::text[],
  'the non-AFA service family is exact'
);

SELECT ok(
  (
    SELECT service_record.allows_registered_orders
      AND NOT service_record.allows_walk_in_orders
      AND service_record.maximum_files = 1
      AND service_record.queue_lane = 'tarpaulin'
      AND service_record.estimate_mode = 'production_window'
    FROM public.services AS service_record
    WHERE service_record.code = 'tarpaulin_printing'
  ),
  'Tarpaulin Printing preserves its Registered-only operational contract'
);

SELECT is(
  (SELECT count(*) FROM public.public_service_catalog),
  5::bigint,
  'public_service_catalog exposes all five active services'
);

SELECT is(
  (
    SELECT array_agg(service_record.code ORDER BY service_record.code)
    FROM public.public_service_catalog AS service_record
  ),
  ARRAY[
    'book_binding',
    'bw_print',
    'colored_print',
    'photo_print',
    'tarpaulin_printing'
  ]::text[],
  'public_service_catalog exposes exactly the approved service-code set'
);

SELECT ok(
  NOT has_table_privilege('anon', 'public.services', 'SELECT'),
  'anon cannot directly SELECT public.services'
);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.services', 'SELECT'),
  'authenticated cannot directly SELECT public.services'
);

SELECT ok(
  has_table_privilege('anon', 'public.public_service_catalog', 'SELECT'),
  'anon retains SELECT on public_service_catalog'
);

SELECT ok(
  has_table_privilege(
    'authenticated',
    'public.public_service_catalog',
    'SELECT'
  ),
  'authenticated retains SELECT on public_service_catalog'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
    FROM (VALUES ('anon'), ('authenticated')) AS browser_role(role_name)
    CROSS JOIN (
      VALUES
        ('INSERT'),
        ('UPDATE'),
        ('DELETE'),
        ('TRUNCATE'),
        ('REFERENCES'),
        ('TRIGGER')
    ) AS mutation_privilege(privilege_name)
    WHERE has_table_privilege(
      browser_role.role_name,
      'public.public_service_catalog',
      mutation_privilege.privilege_name
    )
  ),
  'neither browser role gains catalog mutation authority'
);

SELECT * FROM finish();

ROLLBACK;
