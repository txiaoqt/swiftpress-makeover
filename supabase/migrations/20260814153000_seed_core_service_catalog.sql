BEGIN;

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
  'colored_print',
  'Colored Print',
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
  'book_binding',
  'Book Binding',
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

COMMIT;
