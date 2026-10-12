-- MR-08: developer-controlled Standard capacity, preserving protected Start and ETC engines.
BEGIN;
-- Take the branch DDL lock before the orders lock so an in-flight Start can finish first.
LOCK TABLE public.branches IN ACCESS EXCLUSIVE MODE;
LOCK TABLE public.orders IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$
BEGIN
  IF EXISTS (SELECT 1 FROM public.orders WHERE queue_lane = 'standard' AND status = 'processing'
    GROUP BY branch_id HAVING count(*) > 10) THEN
    RAISE EXCEPTION 'MR-08 requires operational resolution of branches already exceeding ten Standard jobs'
      USING ERRCODE = 'PT409';
  END IF;
END $preflight$;
ALTER TABLE public.branches ALTER COLUMN standard_processing_capacity SET DEFAULT 10;
UPDATE public.branches SET standard_processing_capacity = 10 WHERE standard_processing_capacity <> 10;
ALTER TABLE public.branches DROP CONSTRAINT branches_standard_processing_capacity_check;
ALTER TABLE public.branches ADD CONSTRAINT branches_standard_processing_capacity_check
  CHECK (standard_processing_capacity = 10);
COMMENT ON COLUMN public.branches.standard_processing_capacity IS
  'Developer-controlled MR-08 rule: exactly ten simultaneous Standard Processing orders per branch. Changes require an approved additive migration.';
COMMIT;
