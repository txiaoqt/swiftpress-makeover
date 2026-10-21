-- UNVERSIONED / NON-EXECUTABLE FORWARD-ONLY SUCCESSOR CANDIDATE — MR05-B.
-- Preserves approved SQL body from 20261012121000_mr05_broadcast_emitter_insert_authority.sql; final version allocation is pending.

-- Permit only the dedicated trigger owner to write private invalidation messages.
-- The previously applied Package A migration remains unchanged.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
BEGIN
  IF to_regclass('realtime.messages') IS NULL
     OR to_regprocedure('public.swiftpress_mr05_emit(text,text,text)') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_proc
       WHERE oid = 'public.swiftpress_mr05_emit(text,text,text)'::regprocedure
         AND proowner = 'swiftpress_mr05_broadcast_owner'::regrole
         AND prosecdef
     ) THEN
    RAISE EXCEPTION 'MR-05 private Broadcast emitter contract unavailable'
      USING ERRCODE = '55000';
  END IF;
END $preflight$;

DO $successor_preflight$
BEGIN
  IF EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='realtime'
      AND tablename='messages' AND policyname='swiftpress_mr05_emitter_insert') THEN
    RAISE EXCEPTION 'MR-05 emitter authority already or partially installed; reconcile authoritative history'
      USING ERRCODE='55000';
  END IF;
END $successor_preflight$;

GRANT INSERT (id, payload, event, topic, private, extension)
  ON realtime.messages TO swiftpress_mr05_broadcast_owner;

CREATE POLICY swiftpress_mr05_emitter_insert ON realtime.messages
  FOR INSERT TO swiftpress_mr05_broadcast_owner
  WITH CHECK (
    private IS TRUE
    AND extension = 'broadcast'
    AND event = 'invalidate'
    AND jsonb_typeof(payload) = 'object'
    AND payload ?& ARRAY['id', 'feature', 'event_id']
    AND payload - 'id' - 'feature' - 'event_id' = '{}'::jsonb
    AND (payload->>'id') = id::text
    AND (payload->>'event_id') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND (
      (topic ~ '^swiftpress:branch:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' IN ('inventory', 'transfer', 'orders'))
      OR (topic = 'swiftpress:super'
        AND payload->>'feature' IN ('inventory', 'transfer'))
      OR (topic = 'swiftpress:configuration'
        AND payload->>'feature' = 'configuration')
    )
  );
COMMIT;
