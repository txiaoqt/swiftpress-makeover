BEGIN;

-- Public-safe singleton branding. Base configuration access stays locked down.
CREATE VIEW public.public_shop_branding
AS
SELECT
  shop_record.shop_name,
  shop_record.tagline,
  shop_record.logo_bucket,
  shop_record.logo_object_path,
  shop_record.show_pricing,
  shop_record.currency_code
FROM public.shop_settings AS shop_record
WHERE shop_record.id = 1;

REVOKE ALL PRIVILEGES
ON TABLE public.public_shop_branding
FROM PUBLIC, anon, authenticated;

GRANT SELECT
ON TABLE public.public_shop_branding
TO anon, authenticated;

COMMIT;
