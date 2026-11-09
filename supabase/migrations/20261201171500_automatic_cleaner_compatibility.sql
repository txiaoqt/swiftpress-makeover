-- Local correction only. Requires the accepted post-170000 predecessor.
-- No cleanup activation, Storage mutation, payment mutation or scheduler change.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cleaner_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE cleaner_schema ON COMMIT DROP AS
 SELECT oid,nspacl FROM pg_namespace WHERE nspname IN ('public','swiftpress_file_retention','swiftpress_abandoned_draft_discovery');
CREATE TEMP TABLE cleaner_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p;
CREATE TEMP TABLE cleaner_controls ON COMMIT DROP AS
 SELECT 'retention' kind,to_jsonb(c) value FROM swiftpress_file_retention.control c
 UNION ALL SELECT 'abandoned',to_jsonb(c) FROM swiftpress_abandoned_drafts.coordinator c;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR to_regprocedure('swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()') IS NULL
 OR to_regprocedure('public.claim_file_retention_cleanup()') IS NULL
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
  AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolinherit) THEN
  RAISE EXCEPTION 'Automatic cleaner predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

ALTER TABLE swiftpress_file_retention.control
 ADD COLUMN next_category text NOT NULL DEFAULT 'eventual' CHECK(next_category IN ('eventual','retention')),
 ADD COLUMN receipt_cursor uuid;

-- Reuse only the existing protected noncollectible-resolution metadata. Pending,
-- successful and exceptional receipts remain conservative review work here.
-- Completed-order settlement continues through the existing order authority.
CREATE FUNCTION swiftpress_file_retention.noncollectible_payment(p_status text,p_provider text,p_exceptional boolean,p_metadata jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $f$
 SELECT coalesce(p_provider='paymongo' AND NOT p_exceptional
  AND p_status IN ('failed','cancelled','expired')
  AND jsonb_typeof(p_metadata->'noncollectible_resolution_reference')='string'
  AND length(btrim(p_metadata->>'noncollectible_resolution_reference')) BETWEEN 1 AND 500
  AND jsonb_typeof(p_metadata->'noncollectible_resolved_by')='string'
  AND (p_metadata->>'noncollectible_resolved_by') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  AND jsonb_typeof(p_metadata->'noncollectible_resolved_at')='string'
  AND (p_metadata->>'noncollectible_resolved_at') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'
  AND pg_input_is_valid(p_metadata->>'noncollectible_resolved_at','timestamp with time zone'),false)
$f$;
REVOKE ALL ON FUNCTION swiftpress_file_retention.noncollectible_payment(text,text,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- A dispatched permit is consumed forever for this lineage, including a lost
-- HTTP response or process crash. Rediscovery/backoff cannot issue another DELETE.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.delete_was_dispatched(p_attempt uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
  WHERE attempt_id=p_attempt AND dispatched_at IS NOT NULL)
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.operational_results WHERE attempt_id=p_attempt)
$f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.delete_was_dispatched(uuid) FROM PUBLIC,anon,authenticated,service_role;

DO $retry$
DECLARE d text; anchor text;
BEGIN
 d:=replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),'');
 anchor:='  due:=swiftpress_abandoned_draft_discovery.retry_path_due(qr.file_id);';
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Retry claim predecessor mismatch' USING ERRCODE='55000'; END IF;
 d:=replace(d,anchor,$insert$
  IF swiftpress_abandoned_draft_discovery.delete_was_dispatched(qr.file_id) THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='delete_dispatch_requires_review'
    WHERE file_id=qr.file_id;
   CONTINUE;
  END IF;
$insert$||anchor);
 EXECUTE d;
 d:=replace(pg_get_functiondef('public.dispatch_abandoned_operational_retry(uuid,uuid,boolean)'::regprocedure),chr(13),'');
 anchor:=' IF p_deleting THEN';
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Retry dispatch predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,$insert$
 IF p_deleting AND swiftpress_abandoned_draft_discovery.delete_was_dispatched(ar.attempt_id) THEN RETURN false; END IF;
$insert$||anchor);
END $retry$;

-- Replace only the established blanket payment predicates. No payment RPC,
-- admission restriction, payment row, or historical-QA authority is changed.
DO $payments$
DECLARE r record; d text; anchor text;
BEGIN
 FOR r IN SELECT * FROM (VALUES
 ('swiftpress_abandoned_drafts.cleanup_file_due(uuid)','v.submission_id'),
 ('swiftpress_abandoned_drafts.orphan_due(uuid)','s.id'),
 ('swiftpress_abandoned_draft_discovery.operational_due(uuid)','s.id'),
 ('swiftpress_abandoned_draft_discovery.legacy_path_due(text)','v_sub'),
 ('swiftpress_abandoned_draft_discovery.legacy_file_proven_due(uuid,text)','s.id'),
 ('public.coordinate_abandoned_draft_cleanup(integer,integer)','s.id')
 ) x(signature,submission) LOOP
  d:=replace(pg_get_functiondef(r.signature::regprocedure),chr(13),'');
  anchor:='EXISTS(SELECT 1 FROM public.payments WHERE submission_id='||r.submission||')';
  IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
   RAISE EXCEPTION 'Payment predicate predecessor mismatch: %',r.signature USING ERRCODE='55000'; END IF;
  EXECUTE replace(d,anchor,'EXISTS(SELECT 1 FROM public.payments WHERE submission_id='||r.submission||
   ' AND NOT swiftpress_file_retention.noncollectible_payment(status::text,provider::text,exceptional_receipt,metadata))');
 END LOOP;
END $payments$;

DO $guest_payment$
DECLARE d text; anchor text:='EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)';
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_abandoned_drafts.guest_due(uuid)'::regprocedure),chr(13),'');
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Guest retention payment predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,'EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id'
  ||' AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata))');
END $guest_payment$;

DO $retention_payment$
DECLARE d text; old text;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_file_retention.classify(text)'::regprocedure),chr(13),'');
 old:=$old$IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid AND
   (p.status='successful' OR p.status='pending' OR (p.provider='paymongo' AND NOT
    (p.metadata ? 'noncollectible_resolution_reference' AND p.metadata ? 'noncollectible_resolved_by' AND p.metadata ? 'noncollectible_resolved_at')))) THEN$old$;
 IF position(old IN d)=0 THEN RAISE EXCEPTION 'Retention payment predecessor mismatch' USING ERRCODE='55000'; END IF;
 d:=replace(d,old,$new$IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)) THEN$new$);
 old:=' IF kind IN (''completed_due'',''expired_draft'') THEN';
 IF position(old IN d)=0 THEN RAISE EXCEPTION 'Retention lifecycle predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,old,$new$
 IF kind IN ('completed_due','expired_draft') AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
  WHERE submission_id=sid AND expires_at>statement_timestamp()) THEN
  kind:='review'; reason:='active_participant';
 END IF;
 IF kind='completed_due' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND (p.status='pending' OR p.exceptional_receipt OR (p.status<>'successful'
   AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)))) THEN
  kind:='payment_review'; reason:='payment_finality_or_recovery';
 END IF;
$new$||old);
END $retention_payment$;

-- Feed future orphan admissions directly from the existing bounded coordinator
-- receipt loop, so its legacy enqueue cannot occupy the same immutable key first.
-- Already queued legacy orphans are preserved; they require a separate handoff.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.admit_receipt_orphan(p_attempt uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE obj record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT swiftpress_abandoned_drafts.managed_model_current(p_attempt) THEN RETURN false; END IF;
 SELECT o.id,o.version,(o.metadata->>'size')::bigint bytes INTO obj
 FROM swiftpress_abandoned_drafts.writes w JOIN storage.objects o
  ON o.bucket_id=w.bucket AND o.name=w.object_path AND o.id=w.storage_object_id AND o.version=w.storage_version
 WHERE w.attempt_id=p_attempt AND w.managed AND w.bucket='order-files'
  AND o.metadata->>'size' ~ '^[0-9]+$';
 IF NOT FOUND THEN RETURN false; END IF;
 RETURN swiftpress_abandoned_draft_discovery.queue_retry(p_attempt,obj.id,obj.version,obj.bytes);
END $f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.admit_receipt_orphan(uuid) FROM PUBLIC,anon,authenticated,service_role;
DO $orphan_admission$
DECLARE d text; anchor text:='PERFORM public.enqueue_abandoned_draft_orphan_cleanup(v.attempt_id);';
BEGIN
 d:=replace(pg_get_functiondef('public.coordinate_abandoned_draft_cleanup(integer,integer)'::regprocedure),chr(13),'');
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Coordinator orphan admission predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,'PERFORM swiftpress_abandoned_draft_discovery.admit_receipt_orphan(v.attempt_id);');
END $orphan_admission$;

-- Ingest ONE existing managed receipt per maintenance invocation by primary-key
-- cursor. No bucket listing, download, provider call, new scanner or timer.
-- The receipt only identifies a candidate: classification and dispatch still
-- require independent current protection, writer-model and exact-version checks.
CREATE FUNCTION public.prepare_automatic_file_cleanup() RETURNS text
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE ctl record; w record; o record; c jsonb; preferred text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO ctl FROM swiftpress_file_retention.control WHERE singleton FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Cleaner control unavailable' USING ERRCODE='55000'; END IF;
 preferred:=ctl.next_category;
 IF NOT ctl.maintenance_enabled AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled) THEN RETURN preferred; END IF;
 SELECT attempt_id,submission_id,bucket,object_path,managed,writer_phase,admission_closed_at,
  capability_resolved_at,storage_accepted_at,writer_closed_at,storage_object_id,storage_version
 INTO w FROM swiftpress_abandoned_drafts.writes
 WHERE ctl.receipt_cursor IS NULL OR attempt_id>ctl.receipt_cursor ORDER BY attempt_id LIMIT 1;
 UPDATE swiftpress_file_retention.control SET receipt_cursor=w.attempt_id,
  next_category=CASE preferred WHEN 'eventual' THEN 'retention' ELSE 'eventual' END WHERE singleton;
 IF w.attempt_id IS NULL OR NOT w.managed OR w.bucket IS DISTINCT FROM 'order-files'
  OR w.writer_phase IS DISTINCT FROM 'storage_accepted' OR w.admission_closed_at IS NULL
  OR w.capability_resolved_at IS NULL OR w.storage_accepted_at IS NULL
  OR w.writer_closed_at IS NULL OR w.writer_closed_at<w.storage_accepted_at
  OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id) THEN RETURN preferred; END IF;
 SELECT id,version,metadata INTO o FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path
  AND id=w.storage_object_id AND version=w.storage_version AND metadata->>'size' ~ '^[0-9]+$';
 IF NOT FOUND THEN RETURN preferred; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=w.submission_id) THEN RETURN preferred; END IF;
 IF ctl.maintenance_enabled THEN
  c:=swiftpress_file_retention.classify(w.object_path);
  IF c->>'submission_id'=w.submission_id::text AND (c->>'due_at' IS NOT NULL OR c->>'classification'='protected_order') THEN
   INSERT INTO swiftpress_file_retention.objects(path,submission_id,order_id,due_at,object_id,storage_version,bytes,state,reason)
   VALUES(w.object_path,w.submission_id,(c->>'order_id')::uuid,coalesce((c->>'due_at')::timestamptz,'infinity'),
    o.id,o.version,(o.metadata->>'size')::bigint,
    CASE WHEN c->'deletion_ready'='true'::jsonb THEN 'ready'
     WHEN c->>'classification' IN ('active_draft','completed_retained','protected_order') THEN 'scheduled' ELSE 'review' END,
    coalesce(c->>'reason',c->>'classification'))
   ON CONFLICT(path) DO UPDATE SET order_id=excluded.order_id,due_at=excluded.due_at,
    state=excluded.state,reason=excluded.reason
    WHERE objects.claim_id IS NULL AND objects.state IN ('scheduled','ready')
     AND objects.submission_id=excluded.submission_id AND objects.object_id=excluded.object_id
     AND objects.storage_version=excluded.storage_version AND objects.bytes=excluded.bytes;
  END IF;
 END IF;
 -- Existing abandoned queue authority remains exclusive. Its bridge handles
 -- linked files; unregistered managed attempts use the existing orphan contract.
 IF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=w.submission_id
  AND ((original_bucket=w.bucket AND original_object_path=w.object_path)
   OR (preview_bucket=w.bucket AND preview_object_path=w.object_path))) THEN
  PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(w.object_path,o.id,o.version,(o.metadata->>'size')::bigint);
 ELSE
  PERFORM swiftpress_abandoned_draft_discovery.admit_receipt_orphan(w.attempt_id);
 END IF;
 RETURN preferred;
END $f$;
REVOKE ALL ON FUNCTION public.prepare_automatic_file_cleanup() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.prepare_automatic_file_cleanup() TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM cleaner_members)
  UNION ALL (SELECT * FROM cleaner_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM cleaner_schema s JOIN pg_namespace n USING(oid) WHERE n.nspacl IS DISTINCT FROM s.nspacl)
 OR EXISTS(SELECT 1 FROM cleaner_metadata b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
  RAISE EXCEPTION 'Cleaner correction changed protected authority metadata' USING ERRCODE='55000'; END IF;
 IF (SELECT value FROM cleaner_controls WHERE kind='retention') IS DISTINCT FROM
  (SELECT to_jsonb(c)-'next_category'-'receipt_cursor' FROM swiftpress_file_retention.control c)
 OR (SELECT value FROM cleaner_controls WHERE kind='abandoned') IS DISTINCT FROM
  (SELECT to_jsonb(c) FROM swiftpress_abandoned_drafts.coordinator c) THEN
  RAISE EXCEPTION 'Cleaner correction changed operational controls' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
