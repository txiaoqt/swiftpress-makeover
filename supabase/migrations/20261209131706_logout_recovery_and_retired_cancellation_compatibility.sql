-- Recoverable logout and compatibility with previously retired cleanup identities.
-- Application first, database second. No table, payment, Storage or provider mutation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE logout316_metadata ON COMMIT DROP AS SELECT oid,prosrc,to_jsonb(p)-'prosrc' AS value FROM pg_proc p;
CREATE TEMP TABLE logout316_schema_metadata ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE logout316_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR
  md5(replace(pg_get_functiondef('public.cancel_registered_customer_drafts_for_logout(integer)'::regprocedure),chr(13),''))<>'12720cafa82ade139231867138c68b9a' OR
  md5(replace(pg_get_functiondef('public.customer_order_accepts_exit(uuid)'::regprocedure),chr(13),''))<>'4fb815ee1fc812e59a2166604d379b02' OR
  md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.cleanup_due(uuid)'::regprocedure),chr(13),''))<>'35b3389ed447e623cfa70c6541dfdc75' OR
  md5(replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),''))<>'9197c00f27739783429b1e07beeb4760' OR
  md5(replace(pg_get_functiondef('public.abandoned_draft_schedule_ready()'::regprocedure),chr(13),''))<>'5512ee843ea27afb572c4ceee0629288' OR
  md5(replace(pg_get_functiondef('public.cp03a_guard_cleanup_tombstone()'::regprocedure),chr(13),''))<>'f41ca47c099f33cc164b23071a4982e5' OR
  EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole)
   AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Logout correction predecessor or installer authority differs' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
-- CASE enforces the cheap terminal-state check before nested eligibility/RLS.
CREATE OR REPLACE FUNCTION public.customer_order_accepts_exit(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT CASE WHEN EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions
  WHERE submission_id=p_submission_id AND state<>'active') THEN false
  ELSE swiftpress_customer_exit.eligible(p_submission_id) END
$f$;
CREATE FUNCTION swiftpress_customer_exit.permits_retired_cancellation(p_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT public.swiftpress_is_service_role_request()
  AND EXISTS(SELECT 1 FROM swiftpress_customer_exit.sessions WHERE submission_id=p_id AND state='cancelled')
  AND NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_id AND status='successful')
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=p_id AND
   (o.order_type<>'walk_in' OR o.status<>'pending' OR o.confirmed_at IS NOT NULL
    OR o.closed_at IS NULL OR o.closure_approval_reference IS DISTINCT FROM 'customer-unsubmitted-cancellation'
    OR EXISTS(SELECT 1 FROM public.queue_entries q WHERE q.order_id=o.id)))
$f$;
REVOKE ALL ON FUNCTION swiftpress_customer_exit.permits_retired_cancellation(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_customer_exit.permits_retired_cancellation(uuid) TO swiftpress_function_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.cancel_registered_customer_drafts_for_logout(p_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE customer uuid:=swiftpress_abandoned_drafts.require_customer(); item record; accepted integer:=0; remaining boolean;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10 THEN RAISE EXCEPTION 'Invalid logout batch' USING ERRCODE='22023'; END IF;
 FOR item IN SELECT s.id FROM public.order_submissions s
  WHERE s.customer_id=customer AND s.order_type='registered' AND s.status IN ('draft','payment_pending')
  ORDER BY s.id FOR UPDATE OF s
 LOOP
  IF public.customer_order_accepts_exit(item.id) THEN
   IF public.request_customer_order_cancellation(item.id) IN ('accepted','already_canceled') THEN accepted:=accepted+1; END IF;
   EXIT WHEN accepted>=p_limit;
  END IF;
 END LOOP;
 WITH candidates AS MATERIALIZED (
  SELECT s.id FROM public.order_submissions s WHERE s.customer_id=customer AND s.order_type='registered'
   AND s.status IN ('draft','payment_pending')
 )
 SELECT EXISTS(SELECT 1 FROM candidates c WHERE public.customer_order_accepts_exit(c.id)) INTO remaining;
 RETURN jsonb_build_object('protocol',1,'accepted',accepted,'already_canceled',0,'protected',0,'remaining',remaining);
END $f$;
-- Keep every existing file/orphan eligibility check. Confirmed customer exit
-- does not wait for the legacy 24-hour draft horizon, and an existing manifest
-- retains its immutable due identity after cancellation is reconciled.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.cleanup_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE due timestamptz; queued_due timestamptz;
BEGIN
 IF EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=p_file_id AND s.created_at+interval '24 hours'>statement_timestamp()
   AND NOT public.customer_order_cancelled(s.id)) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM public.order_files WHERE id=p_file_id) THEN
  due:=swiftpress_abandoned_drafts.cleanup_file_due(p_file_id);
  IF due IS NOT NULL THEN
   SELECT q.due_at INTO queued_due FROM swiftpress_abandoned_drafts.cleanup_queue q
    JOIN public.order_files f ON f.id=q.file_id AND f.submission_id=q.submission_id
    WHERE q.file_id=p_file_id AND public.customer_order_cancelled(f.submission_id);
   IF FOUND THEN RETURN queued_due; END IF;
  END IF;
  RETURN due;
 END IF;
 RETURN swiftpress_abandoned_drafts.orphan_due(p_file_id);
END $f$;
-- Revisit only previously protected entries whose customer cancellation is
-- now confirmed. The existing claimant still rechecks every physical boundary.
-- Back off still-protected entries so a bounded batch cannot starve other work.
DO $patch$
DECLARE d text; anchor text; replacement text;
BEGIN
 anchor:='AND blocked_reason IN (''eventual_pending'',''eventual_retry_pending'',''operational_complete'',''operational_review'',''eventual_identity_or_protection_review'',''executor_finality_unknown'')';
 replacement:='AND (blocked_reason IN (''eventual_pending'',''eventual_retry_pending'',''operational_complete'',''operational_review'',''eventual_identity_or_protection_review'',''executor_finality_unknown'') OR (blocked_reason=''eventual_protected'' AND public.customer_order_cancelled(submission_id)))';
 d:=replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),'');
 IF position(anchor in d)=0 OR position('SET blocked_reason=''eventual_protected'' WHERE file_id=qr.file_id;' in d)=0 THEN
  RAISE EXCEPTION 'Cleanup retry selector differs' USING ERRCODE='55000'; END IF;
 d:=replace(d,anchor,replacement);
 d:=replace(d,'SET blocked_reason=''eventual_protected'' WHERE file_id=qr.file_id;',
  'SET blocked_reason=''eventual_protected'',next_attempt_at=CASE WHEN public.customer_order_cancelled(qr.submission_id) THEN clock_timestamp()+interval ''15 minutes'' ELSE next_attempt_at END WHERE file_id=qr.file_id;');
 EXECUTE d;
 anchor:=replace(anchor,'AND blocked_reason','AND q.blocked_reason');
 replacement:=replace(replacement,'blocked_reason','q.blocked_reason');
 replacement:=replace(replacement,'customer_order_cancelled(submission_id)','customer_order_cancelled(q.submission_id)');
 d:=replace(pg_get_functiondef('public.abandoned_draft_schedule_ready()'::regprocedure),chr(13),'');
 IF position(anchor in d)=0 THEN RAISE EXCEPTION 'Cleanup readiness selector differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,replacement);
END $patch$;
CREATE OR REPLACE FUNCTION public.cp03a_guard_cleanup_tombstone() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_id uuid; v_old uuid;
BEGIN
 IF TG_TABLE_NAME='file_analyses' THEN
  SELECT submission_id INTO v_id FROM public.order_files WHERE id=NEW.file_id;
  IF TG_OP='UPDATE' THEN SELECT submission_id INTO v_old FROM public.order_files WHERE id=OLD.file_id; END IF;
 ELSIF TG_TABLE_NAME='file_page_analyses' THEN
  SELECT f.submission_id INTO v_id FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=NEW.file_analysis_id;
  IF TG_OP='UPDATE' THEN SELECT f.submission_id INTO v_old FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=OLD.file_analysis_id; END IF;
 ELSIF TG_TABLE_NAME='order_submissions' THEN v_id:=NEW.id;
 ELSIF TG_OP='DELETE' THEN v_id:=OLD.submission_id;
 ELSE v_id:=NEW.submission_id; IF TG_OP='UPDATE' THEN v_old:=OLD.submission_id; END IF;
 END IF;
 PERFORM 1 FROM public.order_submissions WHERE id IN (v_id,v_old) ORDER BY id FOR UPDATE;
 -- Same ordering as enqueue: submission, then sorted physical identities.
 -- Serialize references in OTHER submissions too; a snapshot-only absence
 -- test could otherwise race a newly inserted cross-submission reference.
 IF TG_TABLE_NAME='order_files' THEN
  IF TG_OP='UPDATE' THEN
   PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[NEW.original_object_path,NEW.preview_object_path,OLD.original_object_path,OLD.preview_object_path]);
  ELSIF TG_OP='INSERT' THEN
   PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[NEW.original_object_path,NEW.preview_object_path]);
  ELSE PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[OLD.original_object_path,OLD.preview_object_path]); END IF;
  IF TG_OP<>'DELETE' THEN
   IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE
    (manifest->'objects') @> jsonb_build_array(jsonb_build_object('bucket',NEW.original_bucket,'path',NEW.original_object_path))
    OR (NEW.preview_object_path IS NOT NULL AND (manifest->'objects') @>
     jsonb_build_array(jsonb_build_object('bucket',NEW.preview_bucket,'path',NEW.preview_object_path)))) THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Retired physical identity cannot be referenced'; END IF;
  END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE submission_id IN (v_id,v_old)) THEN
  -- Only an authenticated worker's already-confirmed terminal cancellation may
  -- finish across an older immutable cleanup tombstone. Identity remains retired.
  IF TG_OP='UPDATE' AND swiftpress_customer_exit.permits_retired_cancellation(v_id) THEN
   IF TG_TABLE_NAME='order_submissions' AND to_jsonb(OLD)->>'status' IN ('draft','payment_pending','converted')
    AND to_jsonb(NEW)->>'status'='expired' AND to_jsonb(NEW)-ARRAY['status','updated_at']=to_jsonb(OLD)-ARRAY['status','updated_at'] THEN
    RETURN NEW;
   END IF;
   IF TG_TABLE_NAME='file_analyses' AND to_jsonb(OLD)->>'status' IN ('queued','processing')
    AND to_jsonb(NEW)->>'status'='failed' AND to_jsonb(NEW)->>'error_code'='canceled'
    AND to_jsonb(NEW)->>'total_pages' IS NULL AND to_jsonb(NEW)->'summary'='{}'::jsonb
    AND to_jsonb(NEW)->>'worker_id' IS NULL AND to_jsonb(NEW)->>'lease_expires_at' IS NULL
    AND to_jsonb(NEW)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at']
     =to_jsonb(OLD)-ARRAY['status','total_pages','summary','error_code','error_message','completed_at','updated_at','worker_id','lease_expires_at'] THEN
    RETURN NEW;
   END IF;
  END IF;
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Abandoned cleanup identity permanently retired'; END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM logout316_metadata old JOIN pg_proc p USING(oid) WHERE old.prosrc IS DISTINCT FROM p.prosrc
  AND p.oid NOT IN ('public.cancel_registered_customer_drafts_for_logout(integer)'::regprocedure,
   'public.customer_order_accepts_exit(uuid)'::regprocedure,'public.cp03a_guard_cleanup_tombstone()'::regprocedure,
   'swiftpress_abandoned_drafts.cleanup_due(uuid)'::regprocedure,
   'public.claim_abandoned_operational_retry()'::regprocedure,'public.abandoned_draft_schedule_ready()'::regprocedure)) THEN
  RAISE EXCEPTION 'Logout correction changed an unrelated routine' USING ERRCODE='55000';
 END IF;
 IF EXISTS(SELECT 1 FROM logout316_metadata old JOIN pg_proc p USING(oid) WHERE old.value IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
  RAISE EXCEPTION 'Logout correction changed existing function metadata' USING ERRCODE='55000';
 END IF;
 IF EXISTS(SELECT 1 FROM logout316_schema_metadata old JOIN pg_namespace n USING(oid) WHERE old.nspacl IS DISTINCT FROM n.nspacl) THEN
  RAISE EXCEPTION 'Logout correction changed existing schema grants' USING ERRCODE='55000';
 END IF;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM logout316_members)
  UNION ALL (SELECT * FROM logout316_members EXCEPT SELECT * FROM pg_auth_members)) THEN
  RAISE EXCEPTION 'Logout correction changed role membership' USING ERRCODE='55000';
 END IF;
END $verify$;
COMMIT;
