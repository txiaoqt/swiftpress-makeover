BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

-- CP-PM-01 / CP-02: data/default correction only. Applied hours helpers,
-- owners, grants, RLS, guards and historical transaction snapshots stay intact.
DO $preflight$
DECLARE
  hours_column smallint;
  signature text;
BEGIN
  IF pg_catalog.to_regclass('public.branches') IS NULL THEN
    RAISE EXCEPTION 'CP-02 requires public.branches' USING ERRCODE='55000';
  END IF;
  -- ALTER DEFAULT requires this lock too. Hold it through contract checks and
  -- the bounded update so concurrent DDL cannot change the checked triggers.
  LOCK TABLE public.branches IN ACCESS EXCLUSIVE MODE;
  SELECT attnum INTO hours_column FROM pg_catalog.pg_attribute
  WHERE attrelid='public.branches'::regclass AND attname='operating_hours'
    AND NOT attisdropped AND atttypid='jsonb'::regtype AND attnotnull AND atthasdef;
  IF hours_column IS NULL THEN
    RAISE EXCEPTION 'CP-02 requires the non-null JSON branch hours contract with a default'
      USING ERRCODE='55000';
  END IF;
  FOREACH signature IN ARRAY ARRAY[
    'public.swiftpress_valid_branch_operating_hours(jsonb)',
    'public.swiftpress_branch_is_open(uuid,timestamptz)',
    'public.swiftpress_branch_next_opening(uuid,timestamptz)',
    'public.swiftpress_branch_advance_productive_seconds(uuid,timestamptz,integer)',
    'public.swiftpress_guard_new_walk_in_during_hours()',
    'public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'
  ] LOOP
    IF pg_catalog.to_regprocedure(signature) IS NULL THEN
      RAISE EXCEPTION 'CP-02 required function is missing: %',signature USING ERRCODE='55000';
    END IF;
  END LOOP;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_constraint c
    JOIN pg_catalog.pg_depend d ON d.classid='pg_catalog.pg_constraint'::regclass
      AND d.objid=c.oid AND d.refclassid='pg_catalog.pg_proc'::regclass
      AND d.refobjid='public.swiftpress_valid_branch_operating_hours(jsonb)'::regprocedure
    WHERE c.conrelid='public.branches'::regclass
      AND c.conname='branches_operating_hours_valid_check' AND c.contype='c'
      AND c.convalidated AND c.conkey=ARRAY[hours_column]
  ) THEN
    RAISE EXCEPTION 'CP-02 canonical validated hours CHECK is missing' USING ERRCODE='55000';
  END IF;
  -- Current capacity/pause refresh triggers have UPDATE OF column filters.
  -- Only set_updated_at handles this hours-only update. Reject a later broad
  -- trigger contract rather than silently invoking unreviewed scheduling work.
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_trigger t
    WHERE t.tgrelid='public.branches'::regclass AND NOT t.tgisinternal
      AND t.tgenabled<>'D' AND (t.tgtype::integer & 16)<>0
      AND (t.tgattr=''::int2vector OR hours_column=ANY(t.tgattr::smallint[]))
      AND NOT (t.tgname='set_branches_updated_at'
        AND t.tgfoid='public.set_updated_at()'::regprocedure)
  ) THEN
    RAISE EXCEPTION 'CP-02 encountered an unreviewed branch hours UPDATE trigger'
      USING ERRCODE='55000';
  END IF;
END;
$preflight$;

ALTER TABLE public.branches ALTER COLUMN operating_hours SET DEFAULT
  '{"1":{"open":"06:00","close":"19:00"},"2":{"open":"06:00","close":"19:00"},"3":{"open":"06:00","close":"19:00"},"4":{"open":"06:00","close":"19:00"},"5":{"open":"06:00","close":"19:00"},"6":{"open":"06:00","close":"19:00"},"7":null}'::jsonb;

UPDATE public.branches SET operating_hours=
  '{"1":{"open":"06:00","close":"19:00"},"2":{"open":"06:00","close":"19:00"},"3":{"open":"06:00","close":"19:00"},"4":{"open":"06:00","close":"19:00"},"5":{"open":"06:00","close":"19:00"},"6":{"open":"06:00","close":"19:00"},"7":null}'::jsonb
WHERE operating_hours IS DISTINCT FROM
  '{"1":{"open":"06:00","close":"19:00"},"2":{"open":"06:00","close":"19:00"},"3":{"open":"06:00","close":"19:00"},"4":{"open":"06:00","close":"19:00"},"5":{"open":"06:00","close":"19:00"},"6":{"open":"06:00","close":"19:00"},"7":null}'::jsonb;

DO $postflight$
BEGIN
  IF EXISTS (SELECT 1 FROM public.branches
    WHERE NOT public.swiftpress_valid_branch_operating_hours(operating_hours)) THEN
    RAISE EXCEPTION 'CP-02 produced an invalid branch schedule' USING ERRCODE='55000';
  END IF;
END;
$postflight$;
COMMIT;
