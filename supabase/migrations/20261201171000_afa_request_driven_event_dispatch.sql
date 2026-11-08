-- Request-driven AFA dispatch only. No scheduler, public business table,
-- existing function replacement, or existing policy/grant modification.
-- Amendment: all dispatched work uses General; source size ceiling is exactly
-- 50,000,000 bytes. Canonical PDF size is a separate protected contract.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE afa_dispatch_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE afa_dispatch_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE afa_dispatch_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR
    (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)<>'eb12200cf0813b2f18726db76c2b7ce4' OR
    (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)<>'365d63b85f9965d8d4fd17b33be653d2' OR
    has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE') OR
    EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'AFA dispatch predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
CREATE SCHEMA swiftpress_afa_dispatch;
REVOKE ALL ON SCHEMA swiftpress_afa_dispatch FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swiftpress_afa_dispatch.events(
 analysis_id uuid PRIMARY KEY REFERENCES public.file_analyses(id) ON DELETE CASCADE,
 event_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 engine_version text NOT NULL CHECK(length(engine_version) BETWEEN 1 AND 255 AND engine_version !~ '[[:cntrl:]]'),
 claimed_worker_id text,
 claimed_attempt integer CHECK(claimed_attempt BETWEEN 1 AND 10),
 interactive_max_pages integer NOT NULL CHECK(interactive_max_pages BETWEEN 1 AND 100),
 interactive_max_bytes integer NOT NULL CHECK(interactive_max_bytes BETWEEN 1 AND 104857600)
);
ALTER SCHEMA swiftpress_afa_dispatch OWNER TO swiftpress_file_analysis_owner;
ALTER TABLE swiftpress_afa_dispatch.events OWNER TO swiftpress_file_analysis_owner;
SET LOCAL ROLE swiftpress_file_analysis_owner;
ALTER TABLE swiftpress_afa_dispatch.events ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_afa_dispatch.events FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_afa_dispatch.events TO swiftpress_file_analysis_owner USING(true) WITH CHECK(true);
REVOKE ALL ON swiftpress_afa_dispatch.events FROM PUBLIC,anon,authenticated,service_role;

-- Derive new exact-ID helpers from the guarded authoritative lane functions.
-- Preserve their Manual/Guest predicates, parent SKIP LOCKED serialization,
-- eligibility, coverage projection, attempt count, lease and result format.
-- Neither original function nor its grants are changed.
DO $exact$
DECLARE src text; original_name text; audience text; needle text;
BEGIN
 FOREACH audience IN ARRAY ARRAY['registered_customer','guest'] LOOP
  original_name:='public.claim_next_'||audience||'_file_analysis_lane';
  src:=pg_get_functiondef((original_name||'(text,text,text,integer,integer,integer,integer)')::regprocedure);
  src:=replace(src,'CREATE OR REPLACE FUNCTION '||original_name||'(',
    'CREATE FUNCTION swiftpress_afa_dispatch.claim_'||audience||'(p_analysis_id uuid, ');
  needle:='WHERE analysis_record.status = ''queued''::public.analysis_status';
  IF strpos(src,needle)=0 THEN RAISE EXCEPTION 'Exact claim predicate missing' USING ERRCODE='55000'; END IF;
  src:=replace(src,needle,'WHERE analysis_record.id = p_analysis_id AND file_record.size_bytes <= 50000000 AND analysis_record.status = ''queued''::public.analysis_status');
  EXECUTE src;
  EXECUTE 'REVOKE ALL ON FUNCTION swiftpress_afa_dispatch.claim_'||audience||'(uuid,text,text,text,integer,integer,integer,integer) FROM PUBLIC,anon,authenticated,service_role';
 END LOOP;
 -- Exact stale recovery retains the current recovery body, including
 -- cancellation, maximum attempts and parent locking. Only the selected ID
 -- can be inspected/mutated, and only prepare_file_analysis_dispatch calls it.
 src:=pg_get_functiondef('public.recover_stale_registered_customer_file_analyses(integer,integer)'::regprocedure);
 src:=replace(src,'CREATE OR REPLACE FUNCTION public.recover_stale_registered_customer_file_analyses(',
   'CREATE FUNCTION swiftpress_afa_dispatch.recover_exact(p_analysis_id uuid, ');
 needle:='WHERE analysis_record.status = ''processing''::public.analysis_status';
 IF strpos(src,needle)=0 THEN RAISE EXCEPTION 'Exact recovery predicate missing' USING ERRCODE='55000'; END IF;
 src:=replace(src,needle,'WHERE analysis_record.id = p_analysis_id AND analysis_record.status = ''processing''::public.analysis_status');
 EXECUTE src;
 REVOKE ALL ON FUNCTION swiftpress_afa_dispatch.recover_exact(uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
END $exact$;

-- Read-only General eligibility is mechanically derived from the same hash-
-- guarded predecessors. It adds a submission predicate and removes only the
-- claim mutation/row-lock tail; no frozen service predicate is reinterpreted.
DO $eligibility$
DECLARE src text; query text; audience text; first_pos integer; end_pos integer; order_pos integer;
BEGIN
 FOREACH audience IN ARRAY ARRAY['registered_customer','guest'] LOOP
  src:=pg_get_functiondef(('public.claim_next_'||audience||'_file_analysis_lane(text,text,text,integer,integer,integer,integer)')::regprocedure);
  first_pos:=strpos(src,'SELECT analysis_record.id');
  end_pos:=strpos(src,'  IF v_analysis_id IS NULL THEN');
  IF first_pos=0 OR end_pos<=first_pos THEN RAISE EXCEPTION 'Eligibility source boundary missing' USING ERRCODE='55000'; END IF;
  query:=substr(src,first_pos,end_pos-first_pos);
  order_pos:=strpos(query,'  ORDER BY analysis_record.created_at');
  IF order_pos=0 OR strpos(query,'FOR UPDATE OF analysis_record, submission_record SKIP LOCKED')=0 THEN RAISE EXCEPTION 'Eligibility source tail missing' USING ERRCODE='55000'; END IF;
  query:=substr(query,1,order_pos-1)||' AND file_record.submission_id = p_submission_id';
  query:=replace(replace(replace(replace(query,'INTO v_analysis_id',''),'p_workload_class',quote_literal('general')),'p_interactive_max_pages','10'),'p_interactive_max_bytes','10485760');
  EXECUTE format('CREATE FUNCTION swiftpress_afa_dispatch.eligible_%s(p_submission_id uuid,p_max_attempts integer) RETURNS SETOF uuid LANGUAGE sql STABLE SET search_path=pg_catalog AS %L',audience,query);
  EXECUTE 'REVOKE ALL ON FUNCTION swiftpress_afa_dispatch.eligible_'||audience||'(uuid,integer) FROM PUBLIC,anon,authenticated,service_role';
 END LOOP;
END $eligibility$;

-- Callers lock the affected parent first. Every lookup is submission-specific;
-- only already-admitted analyses with durable events may become the next wakeup.
CREATE FUNCTION swiftpress_afa_dispatch.ready_analysis(p_submission_id uuid,p_engine_version text,p_max_attempts integer)
RETURNS uuid LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $f$
DECLARE aid uuid;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=p_submission_id
   AND s.status='draft' AND s.configuration_locked_at IS NULL)
 OR EXISTS(SELECT 1 FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id
   WHERE f.submission_id=p_submission_id AND (a.status='processing'
    OR (f.deleted_at IS NULL AND (a.status='failed'
     OR (a.status='queued' AND a.attempt_count>=p_max_attempts))))) THEN RETURN NULL; END IF;
 SELECT a.id INTO aid FROM public.order_files f
 JOIN public.file_analyses a ON a.file_id=f.id
 JOIN swiftpress_afa_dispatch.events e ON e.analysis_id=a.id
 WHERE f.submission_id=p_submission_id AND f.order_id IS NULL
 AND f.validation_status='valid' AND f.page_count>0 AND f.size_bytes<=50000000
 AND a.status='queued' AND a.attempt_count<p_max_attempts AND e.engine_version=p_engine_version
 AND a.id IN (SELECT * FROM swiftpress_afa_dispatch.eligible_registered_customer(p_submission_id,p_max_attempts)
  UNION ALL SELECT * FROM swiftpress_afa_dispatch.eligible_guest(p_submission_id,p_max_attempts))
 ORDER BY f.file_sequence,a.created_at,a.id LIMIT 1;
 RETURN aid;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_afa_dispatch.ready_analysis(uuid,text,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.prepare_file_analysis_dispatch(
 p_file_id uuid,p_engine_version text,p_max_attempts integer,
 p_interactive_max_pages integer,p_interactive_max_bytes integer
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE aid uuid; a record; e swiftpress_afa_dispatch.events%ROWTYPE; routes jsonb;
BEGIN
 IF p_file_id IS NULL OR p_engine_version IS NULL OR btrim(p_engine_version)=''
  OR length(p_engine_version)>255 OR p_engine_version ~ '[[:cntrl:]]'
  OR p_max_attempts IS NULL OR p_max_attempts NOT BETWEEN 1 AND 10
  OR p_interactive_max_pages IS NULL OR p_interactive_max_pages NOT BETWEEN 1 AND 100
  OR p_interactive_max_bytes IS NULL OR p_interactive_max_bytes NOT BETWEEN 1 AND 104857600
 THEN RAISE EXCEPTION 'Invalid dispatch configuration' USING ERRCODE='22023'; END IF;
 -- Preserve idempotent admission and audience fallback only for definitive
 -- P0002, never a timeout/ambiguous response. Both registration and dispatch
 -- identity commit in this single transaction.
 BEGIN
  aid:=public.queue_registered_customer_file_analysis(p_file_id);
 EXCEPTION WHEN SQLSTATE 'P0002' THEN
  aid:=public.queue_guest_file_analysis(p_file_id);
 END;
 PERFORM swiftpress_afa_dispatch.recover_exact(aid,p_max_attempts,1);
 SELECT ar.id,ar.status,ar.attempt_count,f.submission_id,f.size_bytes AS source_size_bytes INTO a
 FROM public.file_analyses ar JOIN public.order_files f ON f.id=ar.file_id
 JOIN public.order_submissions s ON s.id=f.submission_id
 WHERE ar.id=aid AND f.id=p_file_id FOR UPDATE OF ar,s;
 IF NOT FOUND THEN RAISE EXCEPTION 'Analysis unavailable' USING ERRCODE='P0002'; END IF;
 IF a.source_size_bytes>50000000 THEN
  RAISE EXCEPTION 'Uploaded source exceeds the 50000000-byte analyzer limit' USING ERRCODE='P0002'; END IF;
 IF a.status='queued' AND a.attempt_count>=p_max_attempts THEN
  -- Existing queue admission never resets failed/attempt-exhausted work.
  RAISE EXCEPTION 'Analysis attempts exhausted' USING ERRCODE='PT409';
 END IF;
 IF a.status<>'queued' THEN
  RETURN jsonb_build_object('analysis_id',aid,'file_id',p_file_id,'state',a.status,'event_id',NULL,'lanes','[]'::jsonb);
 END IF;
 INSERT INTO swiftpress_afa_dispatch.events(analysis_id,engine_version,interactive_max_pages,interactive_max_bytes)
 VALUES(aid,btrim(p_engine_version),p_interactive_max_pages,p_interactive_max_bytes)
 ON CONFLICT(analysis_id) DO NOTHING;
 SELECT * INTO STRICT e FROM swiftpress_afa_dispatch.events WHERE analysis_id=aid;
 IF e.engine_version<>btrim(p_engine_version) OR e.interactive_max_pages<>p_interactive_max_pages
  OR e.interactive_max_bytes<>p_interactive_max_bytes THEN
  RAISE EXCEPTION 'Dispatch configuration changed; reconcile deployment' USING ERRCODE='PT409'; END IF;
 -- Legacy Interactive parameters remain recorded for draft compatibility.
 -- They never restrict General claims and never route work to Interactive.
 routes:=CASE WHEN swiftpress_afa_dispatch.ready_analysis(a.submission_id,btrim(p_engine_version),p_max_attempts)=aid
  THEN '["general"]'::jsonb ELSE '[]'::jsonb END;
 RETURN jsonb_build_object('analysis_id',aid,'file_id',p_file_id,'state','queued','event_id',e.event_id,'lanes',routes);
END $f$;
REVOKE ALL ON FUNCTION public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer) TO service_role;

CREATE FUNCTION public.claim_file_analysis_event(
 p_analysis_id uuid,p_event_id uuid,p_worker_id text,p_engine_version text,
 p_workload_class text,p_lease_seconds integer,p_max_attempts integer
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE e swiftpress_afa_dispatch.events%ROWTYPE; c jsonb; audience text; state public.analysis_status; sid uuid; head uuid;
BEGIN
 IF p_analysis_id IS NULL OR p_event_id IS NULL OR p_worker_id IS NULL OR btrim(p_worker_id)=''
  OR length(btrim(p_worker_id))>128 OR p_worker_id ~ '[[:cntrl:]]'
  OR p_engine_version IS NULL OR btrim(p_engine_version)='' OR length(p_engine_version)>255
  OR p_engine_version ~ '[[:cntrl:]]' OR p_workload_class IS NULL OR p_workload_class <> 'general'
  OR p_lease_seconds IS NULL OR p_lease_seconds NOT BETWEEN 30 AND 3600
  OR p_max_attempts IS NULL OR p_max_attempts NOT BETWEEN 1 AND 10
 THEN RAISE EXCEPTION 'Invalid exact claim configuration' USING ERRCODE='22023'; END IF;
 SELECT * INTO e FROM swiftpress_afa_dispatch.events WHERE analysis_id=p_analysis_id AND event_id=p_event_id;
 IF NOT FOUND OR e.engine_version<>btrim(p_engine_version) THEN
  RETURN jsonb_build_object('state','invalid','audience',NULL,'claim',NULL); END IF;
 SELECT a.status,f.submission_id INTO state,sid FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id
 WHERE a.id=p_analysis_id AND f.size_bytes<=50000000;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','invalid','audience',NULL,'claim',NULL); END IF;
 IF state IN ('completed','failed') THEN
  RETURN jsonb_build_object('state','settled','audience',NULL,'claim',NULL); END IF;
 -- Parent locking serializes head selection with admission/other event claims.
 -- A busy parent is transient transaction contention, never a processing timer.
 PERFORM 1 FROM public.order_submissions s WHERE s.id=sid FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','busy','audience',NULL,'claim',NULL); END IF;
 -- Re-read after the parent lock: predecessor completion may have raced arrival.
 SELECT a.status INTO state FROM public.file_analyses a WHERE a.id=p_analysis_id;
 IF state IN ('completed','failed') THEN RETURN jsonb_build_object('state','settled','audience',NULL,'claim',NULL); END IF;
 head:=swiftpress_afa_dispatch.ready_analysis(sid,btrim(p_engine_version),p_max_attempts);
 IF state='processing' OR head IS DISTINCT FROM p_analysis_id THEN
  -- Durable event + parent continuation/authorized return is the future path.
  RETURN jsonb_build_object('state','parked','audience',NULL,'claim',NULL);
 END IF;
 -- Audience comes only from the protected claim that actually succeeded.
 c:=swiftpress_afa_dispatch.claim_registered_customer(p_analysis_id,p_worker_id,p_engine_version,p_workload_class,
  p_lease_seconds,p_max_attempts,e.interactive_max_pages,e.interactive_max_bytes);
 audience:='registered';
 IF c IS NULL THEN
  c:=swiftpress_afa_dispatch.claim_guest(p_analysis_id,p_worker_id,p_engine_version,p_workload_class,
   p_lease_seconds,p_max_attempts,e.interactive_max_pages,e.interactive_max_bytes);
  audience:='guest';
 END IF;
 IF c IS NULL THEN RETURN jsonb_build_object('state','busy','audience',NULL,'claim',NULL); END IF;
 UPDATE swiftpress_afa_dispatch.events SET claimed_worker_id=btrim(p_worker_id),claimed_attempt=(c->>'attempt_count')::integer WHERE analysis_id=p_analysis_id;
 RETURN jsonb_build_object('state','claimed','audience',audience,'claim',c);
END $f$;
REVOKE ALL ON FUNCTION public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer) TO service_role;
-- Completion/redelivery/release signals are exact-event capabilities, not a
-- submission/global scanner. Only a verified prior claim transition can wake work.
CREATE FUNCTION public.continue_file_analysis_dispatch(p_analysis_id uuid,p_event_id uuid,p_engine_version text,p_max_attempts integer)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE e swiftpress_afa_dispatch.events%ROWTYPE; a record; sid uuid; next_id uuid; result jsonb;
BEGIN
 IF p_analysis_id IS NULL OR p_event_id IS NULL OR p_engine_version IS NULL
 OR btrim(p_engine_version)='' OR length(p_engine_version)>255 OR p_engine_version ~ '[[:cntrl:]]'
 OR p_max_attempts IS NULL OR p_max_attempts NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION 'Invalid continuation configuration' USING ERRCODE='22023'; END IF;
 SELECT * INTO e FROM swiftpress_afa_dispatch.events WHERE analysis_id=p_analysis_id AND event_id=p_event_id;
 IF NOT FOUND OR e.engine_version<>btrim(p_engine_version) OR e.claimed_worker_id IS NULL OR e.claimed_attempt IS NULL THEN RETURN NULL; END IF;
 SELECT f.submission_id INTO sid FROM public.order_files f JOIN public.file_analyses ar ON ar.file_id=f.id WHERE ar.id=p_analysis_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 PERFORM 1 FROM public.order_submissions s WHERE s.id=sid FOR UPDATE;
 SELECT ar.status,ar.attempt_count,ar.engine_version,ar.worker_id INTO a FROM public.file_analyses ar WHERE ar.id=p_analysis_id;
 IF NOT FOUND OR NOT ((a.status='completed' AND a.attempt_count=e.claimed_attempt AND a.engine_version=e.engine_version)
 OR (a.status='queued' AND a.worker_id IS NULL AND a.engine_version IS NULL AND a.attempt_count=e.claimed_attempt-1)) THEN RETURN NULL; END IF;
 next_id:=swiftpress_afa_dispatch.ready_analysis(sid,btrim(p_engine_version),p_max_attempts);
 IF next_id IS NULL THEN RETURN NULL; END IF;
 -- Selection already used the original General eligibility predicate. Do not
 -- re-enter admission while holding the parent: that could invert its locks.
 SELECT jsonb_build_object('analysis_id',ar.id,'file_id',ar.file_id,'state','queued','event_id',ne.event_id,'lanes','["general"]'::jsonb)
 INTO result FROM public.file_analyses ar JOIN swiftpress_afa_dispatch.events ne ON ne.analysis_id=ar.id WHERE ar.id=next_id;
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.continue_file_analysis_dispatch(uuid,uuid,text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.continue_file_analysis_dispatch(uuid,uuid,text,integer) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM afa_dispatch_functions b JOIN pg_proc p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM afa_dispatch_members)
  UNION ALL (SELECT * FROM afa_dispatch_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM afa_dispatch_policies b JOIN pg_policy p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 THEN RAISE EXCEPTION 'AFA dispatch changed protected metadata' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
