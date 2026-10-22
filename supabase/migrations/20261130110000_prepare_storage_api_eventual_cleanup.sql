BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Service-only Storage API observations and explicit operational
-- retirement for acknowledged closed, abandoned, unregistered managed writes.
-- No activation, physical deletion, finality producer or legacy writer rewrite.
CREATE TEMP TABLE cp03a_api_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF NOT has_column_privilege('swiftpress_function_owner','storage.objects','metadata','SELECT') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Existing restricted Storage metadata privilege required'; END IF;
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_api_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
-- Requires the unapplied 20261019120000 discovery preparation.
REVOKE ALL ON SCHEMA swiftpress_abandoned_draft_discovery FROM PUBLIC,anon,authenticated,service_role;
SET LOCAL ROLE swiftpress_function_owner;
DO $idle$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE singleton AND phase='idle') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Finish restricted scan before installing API discovery'; END IF;
END $idle$;

-- Operational retirement is not provider finality. Legacy writer state and
-- finality receipts are never changed. Unknown/replaced paths stay protected.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.operational_due(p_attempt_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record; s record; v_due timestamptz; v_legacy text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed
  AND writer_phase='storage_accepted' AND storage_object_id IS NOT NULL AND nullif(btrim(storage_version),'') IS NOT NULL
  AND writer_generation IS NOT NULL AND slot_generation IS NOT NULL AND storage_model_digest IS NOT NULL
  AND storage_accepted_at>=admission_closed_at AND writer_closed_at>=storage_accepted_at
  AND capability_resolved_at IS NOT NULL AND admission_closed_at IS NOT NULL;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.order_files WHERE id=w.logical_file_id OR id=p_attempt_id)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes other_write WHERE other_write.submission_id=w.submission_id
   AND ((NOT other_write.managed AND other_write.state NOT IN ('resolved','retired'))
    OR (other_write.managed AND (other_write.writer_phase NOT IN ('storage_accepted','no_write')
     OR other_write.writer_closed_at IS NULL OR other_write.capability_resolved_at IS NULL
     OR other_write.admission_closed_at IS NULL
     OR (other_write.writer_phase='storage_accepted' AND (other_write.storage_object_id IS NULL
      OR nullif(btrim(other_write.storage_version),'') IS NULL OR other_write.storage_accepted_at IS NULL
      OR other_write.writer_generation IS NULL OR other_write.storage_model_digest IS NULL
      OR other_write.writer_closed_at<other_write.storage_accepted_at))
     OR (other_write.writer_phase='no_write' AND other_write.storage_object_id IS NOT NULL))))) THEN RETURN NULL; END IF;
 SELECT id,customer_id,guest_session_id,order_type,status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=w.submission_id;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=s.id AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id
   WHERE f.submission_id=s.id AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE (original_bucket=w.bucket AND original_object_path=w.object_path)
   OR (preview_bucket=w.bucket AND preview_object_path=w.object_path))
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=w.logical_file_id AND status IN ('queued','processing')) THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL THEN
  SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=s.id AND abandoned_at IS NOT NULL AND customer_id=s.customer_id;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL THEN
  SELECT greatest(g.sanitized_at+interval '24 hours',coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours')) INTO v_due
   FROM public.guest_sessions g LEFT JOIN public.order_files f ON f.id=w.logical_file_id AND f.submission_id=s.id
   WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
  v_legacy:='validation-previews/registered/'||s.id::text||'/'||w.logical_file_id::text||'.pdf';
 ELSIF w.writer='registered_direct' AND s.order_type='registered' THEN
  v_legacy:='registered/'||s.customer_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSIF w.writer='guest_signed' AND s.order_type='walk_in' THEN
  v_legacy:='walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSE RETURN NULL; END IF;
 IF w.object_path= v_legacy OR NOT public.cp03a_file_path_matches(w.object_path,v_legacy)
  OR (w.writer='validator' AND w.object_path IS DISTINCT FROM left(v_legacy,length(v_legacy)-4)||'/'||w.attempt_id::text||'.pdf')
  OR (w.writer<>'validator' AND w.object_path IS DISTINCT FROM v_legacy||'/'||w.attempt_id::text) OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

ALTER TABLE swiftpress_abandoned_draft_discovery.daily_scan
 ADD COLUMN api_cursor text, ADD COLUMN api_lease uuid, ADD COLUMN api_lease_until timestamptz,
 ADD COLUMN api_mode boolean NOT NULL DEFAULT false,
 ADD COLUMN cleanup_errors bigint NOT NULL DEFAULT 0 CHECK(cleanup_errors>=0);
ALTER TABLE swiftpress_abandoned_drafts.cleanup_queue
 ADD COLUMN eventual_policy boolean NOT NULL DEFAULT false,
 ADD COLUMN eventual_failures integer NOT NULL DEFAULT 0 CHECK(eventual_failures>=0),
 ADD COLUMN provider_observed_at timestamptz, ADD COLUMN provider_outcome text
 CHECK(provider_outcome IN ('acknowledged','rejected','uncertain','identity_mismatch'));
CREATE INDEX cp03a_eventual_retry ON swiftpress_abandoned_drafts.cleanup_queue(next_attempt_at,file_id)
 WHERE eventual_policy AND state='review' AND blocked_reason='eventual_pending';
-- Existing immutable manifest and tombstone triggers remain authoritative.
-- An eventual queue row is held in review, outside the legacy ready/retry
-- executor, and never reaches done or the permanent-finality finalizer.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.guard_policy() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.eventual_policy IS DISTINCT FROM OLD.eventual_policy
  OR (OLD.eventual_policy AND NEW.state='done') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational policy cannot become permanent finality'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER cp03a_eventual_policy BEFORE UPDATE ON swiftpress_abandoned_drafts.cleanup_queue
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_draft_discovery.guard_policy();

CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_operational(p_attempt uuid,p_id uuid,p_version text,p_bytes bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record; s record; due timestamptz; m jsonb; kind text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND eligibility_enabled) THEN RETURN false; END IF;
 SELECT submission_id INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt AND managed;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=w.submission_id FOR UPDATE;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[w.object_path]);
 due:=swiftpress_abandoned_draft_discovery.operational_due(p_attempt);
 IF due IS NULL OR p_bytes<0 OR p_id IS DISTINCT FROM w.storage_object_id OR p_version IS DISTINCT FROM w.storage_version
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path
   AND id=p_id AND version::text=p_version) THEN RETURN false; END IF;
 -- Close legitimate adoption under the same submission/path locks BEFORE
 -- recording the permanent queue tombstone. No writer finality is fabricated.
 UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=coalesce(registration_blocked_at,clock_timestamp())
  WHERE attempt_id=p_attempt;
 -- Existing manifests, including legacy claims, cannot be replaced or upgraded.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt) THEN
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_pending',next_attempt_at=statement_timestamp()
   WHERE file_id=p_attempt AND eventual_policy AND state='review'
    AND blocked_reason='eventual_identity_or_protection_review'
    AND manifest->>'object_id'=p_id::text AND manifest->>'storage_version'=p_version;
  RETURN false;
 END IF;
 SELECT customer_id,guest_session_id INTO s FROM public.order_submissions WHERE id=w.submission_id;
 kind:=CASE WHEN w.writer='validator' THEN 'orphan_preview' ELSE 'orphan_original' END;
 m:=jsonb_build_object('policy','eventual_observation','bucket',w.bucket,'path',w.object_path,
  'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,'attempt_id',p_attempt,
  'submission_id',w.submission_id,'file_sequence',w.logical_file_sequence,'resource_kind',kind,
  'slot_generation',w.slot_generation,'writer_generation',w.writer_generation,
  'customer_id',s.customer_id,'guest_session_id',s.guest_session_id,
  'objects',jsonb_build_array(jsonb_build_object('bucket',w.bucket,'path',w.object_path,
   'object_id',p_id,'storage_version',p_version,'evidence_id',p_attempt)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,
  resource_kind,eventual_policy,state,blocked_reason)
 VALUES(p_attempt,w.submission_id,due,m,encode(sha256(convert_to(m::text,'UTF8')),'hex'),kind,true,'review','eventual_pending');
 -- Existing queue triggers now permanently prohibit order/payment/reference/
 -- analysis adoption for this retired submission and immutable physical path.
 RETURN true;
END $f$;

CREATE FUNCTION public.claim_abandoned_storage_scan() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE s record; d record; n integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN
  RETURN jsonb_build_object('state','disabled'); END IF;
 SELECT * INTO s FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','busy'); END IF;
 IF s.phase='review' THEN RETURN jsonb_build_object('state','review'); END IF;
 IF s.retry_at>statement_timestamp() OR s.api_lease_until>statement_timestamp() THEN RETURN jsonb_build_object('state','busy'); END IF;
 IF s.phase='idle' THEN
  IF s.next_start_at>statement_timestamp() THEN RETURN jsonb_build_object('state','idle'); END IF;
  s.run_id:=gen_random_uuid(); s.phase:='inventory'; s.api_cursor:=NULL; s.upper_path:=NULL;
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET run_id=s.run_id,phase='inventory',api_mode=true,
   started_at=statement_timestamp(),next_start_at=statement_timestamp()+interval '24 hours',
   cursor=NULL,api_cursor=NULL,upper_path=NULL,pages=0,observed=0,eligible=0,retained_bytes=0,unknown_sizes=0,
   errors=0,last_error=NULL WHERE singleton;
 ELSIF NOT s.api_mode THEN
  -- Never silently resume a different, restricted SQL inventory as an API scan.
  RETURN jsonb_build_object('state','review');
 END IF;
 IF s.phase='history' THEN
  FOR d IN SELECT * FROM swiftpress_abandoned_draft_discovery.discovered_objects
   WHERE (s.cursor IS NULL OR path>s.cursor) ORDER BY path LIMIT 100 LOOP
   s.cursor:=d.path; n:=n+1;
   IF d.last_run=s.run_id THEN CONTINUE; END IF;
   -- Absence from a completed API catalogue sweep is observation, not a
   -- physical backend assertion or a resolved-writer transition.
   UPDATE swiftpress_abandoned_draft_discovery.discovered_objects SET last_present=false,
    classification='catalog_absent',eligible_at=NULL WHERE path=d.path;
   INSERT INTO swiftpress_abandoned_draft_discovery.discovery_history(run_id,path,classification,reappeared)
    VALUES(s.run_id,d.path,'catalog_absent',false) ON CONFLICT DO NOTHING;
  END LOOP;
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET cursor=s.cursor,
   phase=CASE WHEN n<100 THEN 'idle' ELSE 'history' END,
   completed_at=CASE WHEN n<100 THEN statement_timestamp() ELSE completed_at END WHERE singleton;
  RETURN jsonb_build_object('state',CASE WHEN n<100 THEN 'idle' ELSE 'busy' END);
 END IF;
 IF s.pages>=10000 THEN
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET phase='review',last_error='page_ceiling' WHERE singleton;
  RETURN jsonb_build_object('state','review'); END IF;
 s.api_lease:=gen_random_uuid();
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET api_lease=s.api_lease,api_lease_until=statement_timestamp()+interval '2 minutes' WHERE singleton;
 RETURN jsonb_build_object('state','inventory','run_id',s.run_id,'lease_id',s.api_lease,'cursor',s.api_cursor,'upper_path',s.upper_path);
END $f$;

CREATE FUNCTION public.commit_abandoned_storage_page(p_run uuid,p_lease uuid,p_cursor text,p_next text,p_upper text,p_objects jsonb)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE s record; o record; d record; w record; c text; due timestamptz; fid uuid; again boolean;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN RETURN false; END IF;
 IF p_run IS NULL OR p_lease IS NULL OR jsonb_typeof(p_objects) IS DISTINCT FROM 'array' OR jsonb_array_length(p_objects)>5
  OR length(p_cursor)>8192 OR length(p_next)>8192 OR p_next=''
  OR (p_upper IS NOT NULL AND length(p_upper) NOT BETWEEN 1 AND 1024)
  OR (p_next IS NOT NULL AND p_next IS NOT DISTINCT FROM p_cursor)
  OR (p_next IS NOT NULL AND jsonb_array_length(p_objects)=0) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid Storage observation page'; END IF;
 SELECT * INTO s FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE singleton FOR UPDATE;
 IF s.phase<>'inventory' OR NOT s.api_mode OR s.run_id IS DISTINCT FROM p_run OR s.api_lease IS DISTINCT FROM p_lease
  OR s.api_cursor IS DISTINCT FROM p_cursor OR s.api_lease_until IS NULL OR s.api_lease_until<=statement_timestamp()
  OR (s.upper_path IS NOT NULL AND s.upper_path IS DISTINCT FROM p_upper) THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_objects) AS x(path text) GROUP BY path HAVING count(*)>1) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Duplicate page identities'; END IF;
 FOR o IN SELECT * FROM jsonb_to_recordset(p_objects) AS x(path text,object_id uuid,storage_version text,bytes bigint) LOOP
  IF o.path IS NULL OR length(o.path) NOT BETWEEN 1 AND 1024 OR o.path~'[[:cntrl:]\\]'
   OR o.path~'(^|/)(\.?\.?)(/|$)' OR o.object_id IS NULL OR nullif(btrim(o.storage_version),'') IS NULL
   OR length(o.storage_version)>128 OR o.bytes IS NULL OR o.bytes<0 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid observed Storage identity'; END IF;
  SELECT * INTO d FROM swiftpress_abandoned_draft_discovery.discovered_objects WHERE path=o.path;
  -- A duplicate observation in one sweep cannot alter its immutable history.
  IF FOUND AND d.last_run=p_run THEN
   IF d.object_id IS DISTINCT FROM o.object_id OR d.storage_version IS DISTINCT FROM o.storage_version THEN
    RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Object changed within scan'; END IF;
   CONTINUE;
  END IF;
  again:=coalesce(NOT d.last_present,false); due:=NULL;
  SELECT id INTO fid FROM public.order_files WHERE
   (original_bucket='order-files' AND original_object_path=o.path) OR
   (preview_bucket='order-files' AND preview_object_path=o.path) ORDER BY id LIMIT 1;
  SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE managed AND bucket='order-files' AND object_path=o.path ORDER BY attempt_id LIMIT 1;
  c:=CASE WHEN fid IS NOT NULL THEN 'registered' WHEN w.attempt_id IS NOT NULL THEN 'protected_or_uncertain' ELSE 'unknown' END;
  IF d.object_id IS NOT NULL AND (d.object_id IS DISTINCT FROM o.object_id OR d.storage_version IS DISTINCT FROM o.storage_version) THEN
   c:='identity_mismatch';
  ELSIF w.attempt_id IS NOT NULL THEN
   IF w.storage_object_id IS DISTINCT FROM o.object_id OR w.storage_version IS DISTINCT FROM o.storage_version THEN c:='identity_mismatch';
   ELSIF fid IS NULL THEN
    due:=swiftpress_abandoned_draft_discovery.operational_due(w.attempt_id);
    IF due IS NOT NULL THEN
     c:='eligible_candidate';
     PERFORM swiftpress_abandoned_draft_discovery.queue_operational(w.attempt_id,o.object_id,o.storage_version,o.bytes);
    END IF;
   END IF;
  END IF;
  INSERT INTO swiftpress_abandoned_draft_discovery.discovered_objects(path,object_id,storage_version,attempt_id,file_id,
   slot_generation,writer_generation,writer_phase,writer_state,bytes,last_run,classification,eligible_at)
  VALUES(o.path,o.object_id,o.storage_version,w.attempt_id,fid,w.slot_generation,w.writer_generation,w.writer_phase,w.state,o.bytes,p_run,c,due)
  ON CONFLICT(path) DO UPDATE SET last_seen_at=statement_timestamp(),last_run=p_run,last_present=true,
   classification=c,eligible_at=due,bytes=o.bytes,reappearances=discovered_objects.reappearances+CASE WHEN again THEN 1 ELSE 0 END;
  INSERT INTO swiftpress_abandoned_draft_discovery.discovery_history(run_id,path,object_id,storage_version,classification,reappeared)
   VALUES(p_run,o.path,o.object_id,o.storage_version,c,again);
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET observed=observed+1,eligible=eligible+CASE WHEN c='eligible_candidate' THEN 1 ELSE 0 END,
   retained_bytes=retained_bytes+CASE WHEN c='eligible_candidate' THEN o.bytes ELSE 0 END WHERE singleton;
 END LOOP;
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET api_cursor=p_next,upper_path=p_upper,pages=pages+1,
  phase=CASE WHEN p_next IS NULL THEN 'history' ELSE 'inventory' END,cursor=NULL,
  api_lease=NULL,api_lease_until=NULL,errors=0,last_error=NULL WHERE singleton;
 RETURN true;
END $f$;

CREATE FUNCTION public.fail_abandoned_storage_page(p_run uuid,p_lease uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET api_lease=NULL,api_lease_until=NULL,errors=least(errors+1,5),
  retry_at=statement_timestamp()+make_interval(mins=>least(1440,15*(1<<errors))),last_error='storage_api_unavailable',
  phase=phase
  WHERE singleton AND run_id=p_run AND api_lease=p_lease;
 RETURN FOUND;
END $f$;

CREATE TABLE swiftpress_abandoned_draft_discovery.cleanup_observations (
 execution_id uuid PRIMARY KEY REFERENCES swiftpress_abandoned_drafts.executions(id),
 attempt_id uuid NOT NULL, claim_id uuid NOT NULL, observed_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 outcome text NOT NULL CHECK(outcome IN ('acknowledged','rejected','uncertain','identity_mismatch')),
 physical_finality boolean NOT NULL DEFAULT false CHECK(NOT physical_finality)
);
ALTER TABLE swiftpress_abandoned_draft_discovery.cleanup_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.cleanup_observations FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.cleanup_observations TO swiftpress_function_owner USING(true) WITH CHECK(true);
CREATE TRIGGER cp03a_eventual_history BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.cleanup_observations
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history();
REVOKE ALL ON swiftpress_abandoned_draft_discovery.cleanup_observations FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.claim_abandoned_eventual_cleanup() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; e uuid:=gen_random_uuid(); claim uuid:=gen_random_uuid(); due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled
  AND eligibility_enabled AND deletion_enabled AND identity_mapping_ready AND writer_boundary_enabled) THEN RETURN NULL; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN NULL; END IF;
 -- Share the legacy exclusion. Never steal an expired ambiguous DELETE lease.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN RETURN NULL; END IF;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state='review'
  AND blocked_reason='eventual_pending' AND next_attempt_at<=statement_timestamp()
  ORDER BY next_attempt_at,file_id LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=q.file_id FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[q.manifest->>'path']);
 due:=swiftpress_abandoned_draft_discovery.operational_due(q.file_id);
 IF due IS DISTINCT FROM q.due_at OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
  WHERE attempt_id=q.file_id AND registration_blocked_at IS NOT NULL)
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=q.manifest->>'path' AND id=(q.manifest->>'object_id')::uuid AND version::text=q.manifest->>'storage_version') THEN
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_identity_or_protection_review' WHERE file_id=q.file_id;
  RETURN NULL; END IF;
 INSERT INTO swiftpress_abandoned_drafts.executions(id,state,lease_until) VALUES(e,'active',clock_timestamp()+interval '5 minutes');
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='leased',execution_id=e,claim_id=claim WHERE file_id=q.file_id;
 RETURN q.manifest||jsonb_build_object('execution_id',e,'claim_id',claim);
END $f$;

CREATE FUNCTION public.recheck_abandoned_eventual_cleanup(p_execution uuid,p_claim uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled
  AND eligibility_enabled AND deletion_enabled AND identity_mapping_ready AND writer_boundary_enabled) THEN RETURN false; END IF;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE execution_id=p_execution AND claim_id=p_claim AND eventual_policy AND state='leased';
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[q.manifest->>'path']);
 RETURN EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution AND state='active'
  AND lease_until>clock_timestamp()+interval '1 minute')
  AND swiftpress_abandoned_draft_discovery.operational_due(q.file_id) IS NOT DISTINCT FROM q.due_at
  AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=q.file_id AND registration_blocked_at IS NOT NULL)
  AND EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=q.manifest->>'path'
   AND id=(q.manifest->>'object_id')::uuid AND version::text=q.manifest->>'storage_version');
END $f$;

CREATE FUNCTION public.observe_abandoned_eventual_cleanup(p_execution uuid,p_claim uuid,p_outcome text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_outcome IS NULL OR p_outcome NOT IN ('acknowledged','rejected','uncertain','identity_mismatch') THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid operational cleanup observation'; END IF;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE execution_id=p_execution AND claim_id=p_claim
  AND eventual_policy AND state='leased' FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 INSERT INTO swiftpress_abandoned_draft_discovery.cleanup_observations(execution_id,attempt_id,claim_id,outcome)
  VALUES(p_execution,q.file_id,p_claim,p_outcome);
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',provider_outcome=p_outcome,
  provider_observed_at=statement_timestamp(),eventual_failures=least(eventual_failures+1,1000000),
  blocked_reason=CASE WHEN p_outcome='identity_mismatch' THEN 'eventual_identity_or_protection_review'
   WHEN p_outcome='uncertain' THEN 'executor_finality_unknown' ELSE 'eventual_pending' END,
  next_attempt_at=statement_timestamp()+make_interval(mins=>least(1440,15*(1<<least(eventual_failures,7)))) WHERE file_id=q.file_id;
 UPDATE swiftpress_abandoned_drafts.executions SET state=CASE WHEN p_outcome='uncertain' THEN 'review' ELSE 'done' END,
  ended_at=clock_timestamp() WHERE id=p_execution AND state='active';
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET cleanup_errors=cleanup_errors+CASE WHEN p_outcome='acknowledged' THEN 0 ELSE 1 END WHERE singleton;
 -- The execution ended, not the object's lifetime. No finalization, deleted_at,
 -- writer finality receipt, or removal of a tombstone is performed.
 RETURN FOUND;
END $f$;

CREATE OR REPLACE FUNCTION public.abandoned_draft_scan_status() RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 RETURN (SELECT to_jsonb(s)||jsonb_build_object('authorizes_deletion',false,
  'catalog_scope',CASE WHEN s.api_mode THEN 'storage_api_catalog' ELSE 'restricted_owner_catalog' END,
  'physical_absence','unverified','oldest_eligible_at',
   (SELECT eligible_at FROM swiftpress_abandoned_draft_discovery.discovered_objects
    WHERE classification='eligible_candidate' ORDER BY eligible_at,path LIMIT 1))
  FROM swiftpress_abandoned_draft_discovery.daily_scan s WHERE singleton);
END $f$;

-- Keep the old restricted observation contract for old callers, but never let
-- it advance an API scan's cursor or infer absence through restricted RLS.
ALTER FUNCTION public.scan_abandoned_draft_catalog(integer) SET SCHEMA swiftpress_abandoned_draft_discovery;
ALTER FUNCTION swiftpress_abandoned_draft_discovery.scan_abandoned_draft_catalog(integer) RENAME TO restricted_catalog_page;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.restricted_catalog_page(integer) FROM service_role;
CREATE FUNCTION public.scan_abandoned_draft_catalog(p_limit integer DEFAULT 100) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE api_mode) THEN
  RETURN jsonb_build_object('protocol',1,'state','review','observed',0,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog'); END IF;
 RETURN swiftpress_abandoned_draft_discovery.restricted_catalog_page(p_limit);
END $f$;
ALTER FUNCTION public.abandoned_draft_schedule_ready() SET SCHEMA swiftpress_abandoned_draft_discovery;
ALTER FUNCTION swiftpress_abandoned_draft_discovery.abandoned_draft_schedule_ready() RENAME TO legacy_schedule_ready;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_schedule_ready() FROM service_role;
CREATE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.legacy_schedule_ready() OR EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND schedule_enabled
   AND eligibility_enabled AND deletion_enabled AND identity_mapping_ready AND writer_boundary_enabled
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review'))
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state='review'
    AND blocked_reason='eventual_pending' AND next_attempt_at<=statement_timestamp()))
$f$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_abandoned_draft_discovery FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.claim_abandoned_storage_scan(),public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb),
 public.fail_abandoned_storage_page(uuid,uuid),public.claim_abandoned_eventual_cleanup(),
 public.recheck_abandoned_eventual_cleanup(uuid,uuid),public.observe_abandoned_eventual_cleanup(uuid,uuid,text),
 public.scan_abandoned_draft_catalog(integer),public.abandoned_draft_schedule_ready(),public.abandoned_draft_scan_status() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_abandoned_storage_scan(),public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb),
 public.fail_abandoned_storage_page(uuid,uuid),public.claim_abandoned_eventual_cleanup(),
 public.recheck_abandoned_eventual_cleanup(uuid,uuid),public.observe_abandoned_eventual_cleanup(uuid,uuid,text),
 public.scan_abandoned_draft_catalog(integer),public.abandoned_draft_schedule_ready(),public.abandoned_draft_scan_status() TO service_role;

DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
  OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery and eventual cleanup must install disabled'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_api_members)
 UNION ALL (SELECT * FROM cp03a_api_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery installer authority not restored'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='swiftpress_abandoned_draft_discovery' AND
   (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
    OR NOT ('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
    OR has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery function authority mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname IN ('claim_abandoned_storage_scan','commit_abandoned_storage_page',
   'fail_abandoned_storage_page','claim_abandoned_eventual_cleanup','recheck_abandoned_eventual_cleanup',
   'observe_abandoned_eventual_cleanup','abandoned_draft_scan_status','abandoned_draft_schedule_ready','scan_abandoned_draft_catalog')
  AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
   OR NOT ('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
   OR has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE')
   OR NOT has_function_privilege('service_role',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery RPC authority mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='swiftpress_abandoned_draft_discovery' AND c.relkind='r' AND
   (c.relowner<>'swiftpress_function_owner'::regrole OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity
    OR has_table_privilege('anon',c.oid,'SELECT') OR has_table_privilege('authenticated',c.oid,'SELECT')
    OR has_table_privilege('service_role',c.oid,'SELECT'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery table authority mismatch'; END IF;
END $post$;
COMMIT;

