BEGIN;

ALTER TYPE public.coverage_trigger
ADD VALUE IF NOT EXISTS 'blank_content';

COMMIT;
