BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(24);

SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace = 'public'::regnamespace
  AND relname = 'public_shop_branding' AND relkind = 'v'), 1::bigint,
  'public_shop_branding exists exactly once as a normal view');
SELECT is((SELECT array_agg(column_name::text ORDER BY ordinal_position)
  FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'public_shop_branding'),
  ARRAY['shop_name','tagline','logo_bucket','logo_object_path','show_pricing','currency_code']::text[],
  'exact public columns in approved order');
SELECT is((SELECT count(*) FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'public_shop_branding'), 6::bigint,
  'exactly six columns, with no private fields');
SELECT is((SELECT array_agg(udt_name::text ORDER BY ordinal_position)
  FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'public_shop_branding'),
  ARRAY['text','text','text','text','bool','text']::text[], 'approved PostgreSQL types');
SELECT is((SELECT count(*) FROM information_schema.table_privileges
  WHERE table_schema = 'public' AND table_name = 'public_shop_branding' AND grantee = 'PUBLIC'),
  0::bigint, 'PUBLIC has zero privileges');
SELECT ok(has_table_privilege('anon','public.public_shop_branding','SELECT'), 'anon can SELECT the view');
SELECT ok(has_table_privilege('authenticated','public.public_shop_branding','SELECT'), 'authenticated can SELECT the view');
SELECT ok(NOT EXISTS (SELECT 1 FROM unnest(ARRAY['INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) p
  WHERE has_table_privilege('anon','public.public_shop_branding',p)), 'anon has no mutation or admin privilege');
SELECT ok(NOT EXISTS (SELECT 1 FROM unnest(ARRAY['INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) p
  WHERE has_table_privilege('authenticated','public.public_shop_branding',p)), 'authenticated has no mutation or admin privilege');
SELECT is((SELECT count(*) FROM information_schema.table_privileges WHERE table_schema = 'public'
  AND table_name = 'public_shop_branding' AND grantee IN ('anon','authenticated')
  AND privilege_type = 'SELECT' AND is_grantable = 'NO'), 2::bigint, 'both SELECT grants are non-grantable');
SELECT ok(NOT EXISTS (SELECT 1 FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) p
  WHERE has_table_privilege('anon','public.shop_settings',p)), 'anon has no direct base-table privileges');
SELECT ok(NOT EXISTS (SELECT 1 FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) p
  WHERE has_table_privilege('authenticated','public.shop_settings',p)), 'authenticated has no direct base-table privileges');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = 'public.shop_settings'::regclass
  AND attnum > 0 AND NOT attisdropped AND (has_column_privilege('anon','public.shop_settings',attname,'SELECT')
  OR has_column_privilege('authenticated','public.shop_settings',attname,'SELECT'))), 'no browser-facing base-column SELECT');

-- Deterministic singleton, restored with all pre-existing QA data by ROLLBACK.
INSERT INTO public.shop_settings (id,shop_name,tagline,logo_bucket,logo_object_path,show_pricing,currency_code)
VALUES (1,'Branding Test Shop 198','Configured tagline 198','branding-test','shop-198.png',false,'PHP')
ON CONFLICT (id) DO UPDATE SET shop_name = EXCLUDED.shop_name, tagline = EXCLUDED.tagline,
  logo_bucket = EXCLUDED.logo_bucket, logo_object_path = EXCLUDED.logo_object_path,
  show_pricing = EXCLUDED.show_pricing, currency_code = EXCLUDED.currency_code;

SELECT is((SELECT count(*) FROM public.public_shop_branding), 1::bigint, 'only singleton row is projected');
SELECT is((SELECT shop_name FROM public.public_shop_branding), 'Branding Test Shop 198', 'live non-default shop name');
SELECT is((SELECT tagline FROM public.public_shop_branding), 'Configured tagline 198', 'live non-default tagline');
SELECT is((SELECT logo_bucket FROM public.public_shop_branding), 'branding-test', 'configured logo bucket');
SELECT is((SELECT logo_object_path FROM public.public_shop_branding), 'shop-198.png', 'configured logo path');
SELECT is((SELECT show_pricing FROM public.public_shop_branding), false, 'false pricing flag is projected unchanged');
SELECT is((SELECT currency_code FROM public.public_shop_branding), 'PHP', 'configured currency');

SET LOCAL ROLE anon;
SELECT is((SELECT shop_name || '|' || tagline || '|' || logo_bucket || '|' || logo_object_path || '|' || show_pricing::text || '|' || currency_code
  FROM public.public_shop_branding), 'Branding Test Shop 198|Configured tagline 198|branding-test|shop-198.png|false|PHP',
  'anon reads the live six-field projection without base access');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT is((SELECT shop_name || '|' || tagline || '|' || logo_bucket || '|' || logo_object_path || '|' || show_pricing::text || '|' || currency_code
  FROM public.public_shop_branding), 'Branding Test Shop 198|Configured tagline 198|branding-test|shop-198.png|false|PHP',
  'authenticated reads the live six-field projection without base access');
RESET ROLE;

UPDATE public.shop_settings SET tagline = NULL, logo_bucket = NULL, logo_object_path = NULL WHERE id = 1;
SELECT ok((SELECT tagline IS NULL AND logo_bucket IS NULL AND logo_object_path IS NULL FROM public.public_shop_branding),
  'nullable branding fields remain NULL');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace = 'public'::regnamespace AND relkind IN ('r','p')),
  40::bigint, 'exactly forty public application base tables preserved');

SELECT * FROM finish();
ROLLBACK;
