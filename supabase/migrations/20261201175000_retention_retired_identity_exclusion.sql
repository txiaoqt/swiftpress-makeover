-- Forward-only compatibility fix for trusted retention and retired CP03A drafts.
-- All protective triggers, Storage controls, queue rows and cleanup flags retained.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';
DO $preflight$
BEGIN
  IF current_user <> 'postgres'
    OR to_regprocedure('public.coordinate_file_retention(integer)') IS NULL
    OR to_regclass('swiftpress_abandoned_drafts.cleanup_queue') IS NULL
    OR NOT EXISTS (
      SELECT 1 FROM pg_proc WHERE oid='public.coordinate_file_retention(integer)'::regprocedure
        AND proowner='swiftpress_function_owner'::regrole AND prosecdef
        AND md5(replace(prosrc,E'\r\n',E'\n'))='578b730a12916091c73ef8ff50fb9eaf'
    )
    OR NOT EXISTS (
      SELECT 1 FROM pg_trigger
      WHERE tgfoid='public.cp03a_guard_cleanup_tombstone()'::regprocedure
        AND NOT tgisinternal AND tgenabled='O'
    )
  THEN RAISE EXCEPTION 'Retention/tombstone baseline differs: architecture review required' USING ERRCODE='55000';
  END IF;
END $preflight$;

-- Preserve the original function authority, signatures and business logic.
-- The only change is an anti-join in the expiration candidate selector.
CREATE OR REPLACE FUNCTION public.coordinate_file_retention(p_limit integer DEFAULT 10)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE s record; d record; c jsonb; cursor_value text; terminal jsonb; n integer:=0; expired integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid retention bound' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM swiftpress_file_retention.control WHERE singleton AND maintenance_enabled FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'state','disabled','expired',0,'observed',0); END IF;
 FOR s IN SELECT x.id,x.created_at,x.origin FROM public.order_submissions x WHERE x.status NOT IN ('expired','converted')
  AND x.created_at<=statement_timestamp()-interval '24 hours'
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files h WHERE h.submission_id=x.id)
  -- Tombstoned submissions are already logically retired, never expire again.
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=x.id)
  AND (x.origin<>'staff_initiated' OR NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.expirations e
   WHERE e.submission_id=x.id AND (e.observations>=4 OR e.next_check_at>statement_timestamp())))
  ORDER BY x.created_at,x.id LIMIT p_limit LOOP
  -- The new dedicated authority locks Manual rows; the old restrictive policy remains.
  IF s.origin='staff_initiated' THEN
   terminal:=public.expire_manual_submission_at_deadline(s.id,gen_random_uuid());
   INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
    VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN terminal->>'state'='expired'
     THEN CASE WHEN (terminal->>'payment_review_required')::boolean THEN 'payment_finality_or_recovery'
      ELSE 'writer_and_identity_review' END ELSE terminal->>'state' END)
    ON CONFLICT(submission_id) DO UPDATE SET review_reason=excluded.review_reason;
   IF terminal->>'state'='expired' THEN expired:=expired+1; END IF;
   CONTINUE;
  END IF;
  PERFORM 1 FROM public.order_submissions WHERE id=s.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id) THEN CONTINUE; END IF;
  UPDATE public.order_submissions SET status='expired' WHERE id=s.id;
  INSERT INTO swiftpress_file_retention.expirations(submission_id,deadline,review_reason)
   VALUES(s.id,s.created_at+interval '24 hours',CASE WHEN EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
    THEN 'payment_finality_or_recovery' ELSE 'writer_and_identity_review' END) ON CONFLICT DO NOTHING;
  expired:=expired+1;
 END LOOP;
 -- Bounded retries become a durable review/alert after four observations.
 UPDATE swiftpress_file_retention.expirations e SET observations=e.observations+1,
  next_check_at=clock_timestamp()+interval '1 hour' WHERE e.submission_id IN (
   SELECT submission_id FROM swiftpress_file_retention.expirations WHERE observations<4 AND next_check_at<=statement_timestamp()
   ORDER BY next_check_at,submission_id LIMIT p_limit);
 SELECT cursor_path INTO cursor_value FROM swiftpress_file_retention.control WHERE singleton;
 FOR d IN SELECT path,object_id,storage_version,bytes FROM swiftpress_abandoned_draft_discovery.discovered_objects
  WHERE cursor_value IS NULL OR path>cursor_value ORDER BY path LIMIT p_limit LOOP
  c:=swiftpress_file_retention.classify(d.path);
  IF (c->>'due_at' IS NOT NULL OR c->>'classification'='protected_order') AND c->>'submission_id' IS NOT NULL AND d.storage_version IS NOT NULL THEN
   INSERT INTO swiftpress_file_retention.objects(path,submission_id,order_id,due_at,object_id,storage_version,bytes,state,reason)
    VALUES(d.path,(c->>'submission_id')::uuid,(c->>'order_id')::uuid,coalesce((c->>'due_at')::timestamptz,'infinity'::timestamptz),d.object_id,d.storage_version,d.bytes,
     CASE WHEN (c->>'deletion_ready')::boolean THEN 'ready' WHEN c->>'classification' IN ('active_draft','completed_retained','protected_order') THEN 'scheduled' ELSE 'review' END,
     coalesce(c->>'reason',c->>'classification')) ON CONFLICT(path) DO UPDATE SET
      order_id=excluded.order_id,due_at=excluded.due_at,state=excluded.state,reason=excluded.reason
     WHERE objects.claim_id IS NULL
      AND (objects.state IN ('scheduled','ready')
        OR (objects.state='review'
          AND objects.reason IN ('revision_writer_finality_unavailable','revision_upload_window_or_approval_unproven')
          AND objects.object_id=excluded.object_id
          AND objects.storage_version=excluded.storage_version
          AND objects.bytes=excluded.bytes))
      AND objects.submission_id=excluded.submission_id;
  END IF;
  UPDATE swiftpress_file_retention.control SET cursor_path=d.path WHERE singleton; n:=n+1;
 END LOOP;
 IF n=0 THEN UPDATE swiftpress_file_retention.control SET cursor_path=NULL WHERE singleton; END IF;
 -- Recover no destructive request. A lost claim/dispatch stays in review.
 UPDATE swiftpress_file_retention.objects SET state='review',reason='dispatch_or_worker_uncertain'
  WHERE state IN ('claimed','dispatched') AND dispatch_before<=clock_timestamp();
 UPDATE swiftpress_file_retention.control SET last_tick=clock_timestamp() WHERE singleton;
 RETURN jsonb_build_object('protocol',1,'state','observed','expired',expired,'observed',n);
END $function$

COMMIT;
