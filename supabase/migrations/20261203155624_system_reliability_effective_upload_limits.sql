-- Current advertised limits must fit the deployed private bucket.
-- Preserve historical file/quote records, prices, RLS and grants. NULL means no bucket cap.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='order-files')
 OR EXISTS(SELECT 1 FROM storage.buckets WHERE id='order-files' AND file_size_limit IS NOT NULL AND file_size_limit<1)
 THEN RAISE EXCEPTION 'Private upload bucket configuration requires review' USING ERRCODE='55000'; END IF;
END $guard$;
UPDATE public.services s SET maximum_file_size_bytes=b.file_size_limit
FROM storage.buckets b WHERE b.id='order-files' AND b.file_size_limit IS NOT NULL
 AND s.maximum_file_size_bytes>b.file_size_limit;
COMMIT;
