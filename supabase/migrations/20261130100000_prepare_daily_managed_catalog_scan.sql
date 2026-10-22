BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Observation only; no Storage scans or deletion authority.
-- Orphans remain protected until positively resolved by the accepted writer
-- model. No timeout, registration absence or Storage absence resolves a writer.
CREATE TEMP TABLE cp03a_daily_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF NOT has_column_privilege('swiftpress_function_owner','storage.objects','metadata','SELECT') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Existing restricted Storage metadata privilege required'; END IF;
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_daily_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE SCHEMA swiftpress_abandoned_draft_discovery AUTHORIZATION swiftpress_function_owner;
REVOKE ALL ON SCHEMA swiftpress_abandoned_draft_discovery FROM PUBLIC,anon,authenticated,service_role;
SET LOCAL ROLE swiftpress_function_owner;
-- Daily catalog discovery only. No Storage DELETE or finality authority.
CREATE TABLE swiftpress_abandoned_draft_discovery.daily_scan (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 run_id uuid, started_at timestamptz, next_start_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 phase text NOT NULL DEFAULT 'idle' CHECK(phase IN ('idle','inventory','history','review')),
 cursor text, upper_path text, pages integer NOT NULL DEFAULT 0 CHECK(pages BETWEEN 0 AND 10000),
 observed bigint NOT NULL DEFAULT 0, eligible bigint NOT NULL DEFAULT 0,
 retained_bytes numeric NOT NULL DEFAULT 0, unknown_sizes bigint NOT NULL DEFAULT 0, completed_at timestamptz,
 errors integer NOT NULL DEFAULT 0 CHECK(errors BETWEEN 0 AND 5),
 retry_at timestamptz NOT NULL DEFAULT statement_timestamp(), last_error text
);
INSERT INTO swiftpress_abandoned_draft_discovery.daily_scan(singleton) VALUES(true);
CREATE TABLE swiftpress_abandoned_draft_discovery.discovered_objects (
 path text PRIMARY KEY, object_id uuid NOT NULL, storage_version text,
 attempt_id uuid, file_id uuid, slot_generation uuid, writer_generation uuid,
 writer_phase text, writer_state text,
 bytes bigint NOT NULL CHECK(bytes>=0), first_seen_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 last_seen_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 last_run uuid NOT NULL, last_present boolean NOT NULL DEFAULT true,
 classification text NOT NULL CHECK(classification IN ('registered','eligible_candidate','protected_or_uncertain','unknown','identity_mismatch','catalog_absent')),
 eligible_at timestamptz, reappearances integer NOT NULL DEFAULT 0 CHECK(reappearances>=0)
);
CREATE INDEX cp03a_daily_eligible ON swiftpress_abandoned_draft_discovery.discovered_objects(eligible_at,path)
 WHERE classification='eligible_candidate';
CREATE INDEX cp03a_daily_write_path ON swiftpress_abandoned_drafts.writes(bucket,object_path) WHERE managed;
CREATE FUNCTION swiftpress_abandoned_draft_discovery.guard_first_identity() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Discovery identity history cannot be removed'; END IF;
 IF NEW.path IS DISTINCT FROM OLD.path OR NEW.object_id IS DISTINCT FROM OLD.object_id
  OR NEW.storage_version IS DISTINCT FROM OLD.storage_version OR NEW.first_seen_at IS DISTINCT FROM OLD.first_seen_at THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='First discovery identity is immutable'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER cp03a_discovery_identity BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.discovered_objects
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_draft_discovery.guard_first_identity();
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.guard_first_identity() FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swiftpress_abandoned_draft_discovery.discovery_history (
 run_id uuid NOT NULL, path text NOT NULL, observed_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 object_id uuid, storage_version text, classification text NOT NULL,
 reappeared boolean NOT NULL, physical_absence text NOT NULL DEFAULT 'unverified' CHECK(physical_absence='unverified'),
 PRIMARY KEY(run_id,path)
);
CREATE TRIGGER cp03a_discovery_history BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.discovery_history
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history();
ALTER TABLE swiftpress_abandoned_draft_discovery.daily_scan ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.daily_scan FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.daily_scan TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_draft_discovery.discovered_objects ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.discovered_objects FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.discovered_objects TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_draft_discovery.discovery_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.discovery_history FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.discovery_history TO swiftpress_function_owner USING(true) WITH CHECK(true);

CREATE FUNCTION public.scan_abandoned_draft_catalog(p_limit integer DEFAULT 100) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE s record; o record; d record; w record; v_class text; v_due timestamptz;
 v_seen integer:=0; v_reappeared boolean; v_path text; v_file uuid; v_has_write boolean;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Daily page limit must be 1..100'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN
  RETURN jsonb_build_object('protocol',1,'state','disabled','observed',0,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog'); END IF;
 SELECT * INTO s FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'state','busy','observed',0,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog'); END IF;
 IF s.phase='review' OR s.retry_at>statement_timestamp() OR (s.phase='idle' AND s.next_start_at>statement_timestamp()) THEN
  RETURN jsonb_build_object('protocol',1,'state',s.phase,'observed',0,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog'); END IF;
 IF s.phase='idle' THEN
  s.run_id:=gen_random_uuid(); s.phase:='inventory'; s.cursor:=NULL; s.pages:=0;
  -- Existing unique (bucket_id,name) index bounds inventory by exact immutable path.
  SELECT name INTO s.upper_path FROM storage.objects WHERE bucket_id='order-files' ORDER BY name DESC LIMIT 1;
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET run_id=s.run_id,phase=s.phase,cursor=NULL,
   upper_path=s.upper_path,pages=0,observed=0,eligible=0,retained_bytes=0,unknown_sizes=0,
   started_at=statement_timestamp(),next_start_at=statement_timestamp()+interval '24 hours' WHERE singleton;
 END IF;
 IF s.pages>=10000 THEN
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET phase='review' WHERE singleton;
  RETURN jsonb_build_object('protocol',1,'state','review','observed',0,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog'); END IF;
 FOR v_path IN
  SELECT name FROM storage.objects WHERE s.phase='inventory' AND bucket_id='order-files'
   AND (s.cursor IS NULL OR name>s.cursor) AND name<=s.upper_path ORDER BY name LIMIT p_limit
 LOOP
  v_seen:=v_seen+1; s.cursor:=v_path;
  -- Unknown bucket namespaces are inventoried as unknown, never presumed
  -- abandoned. Only authoritative file/attempt lookup can classify further.
  SELECT id,version,metadata INTO o FROM storage.objects WHERE bucket_id='order-files' AND name=v_path;
  IF NOT FOUND THEN CONTINUE; END IF;
  SELECT * INTO d FROM swiftpress_abandoned_draft_discovery.discovered_objects WHERE path=v_path FOR UPDATE;
  v_reappeared:=FOUND AND NOT d.last_present; v_due:=NULL; v_class:='unknown';
  SELECT id INTO v_file FROM public.order_files WHERE
   (original_bucket='order-files' AND original_object_path=v_path) OR (preview_bucket='order-files' AND preview_object_path=v_path)
   ORDER BY id LIMIT 1;
  SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE managed AND bucket='order-files' AND object_path=v_path;
  v_has_write:=FOUND;
  IF d.path IS NOT NULL AND (d.object_id IS DISTINCT FROM o.id OR d.storage_version IS DISTINCT FROM o.version) THEN
   v_class:='identity_mismatch';
  ELSIF v_file IS NOT NULL THEN
   -- Includes original/preview, completed/paid/processing/analysis references. Never adopt/delete here.
   v_class:='registered';
  ELSE
   IF v_has_write THEN
    v_class:='protected_or_uncertain';
    IF w.storage_object_id IS DISTINCT FROM o.id OR w.storage_version IS DISTINCT FROM o.version OR o.version IS NULL THEN
     v_class:='identity_mismatch';
    ELSE
     -- Existing authoritative predicate includes exact receipt, terminal writer,
     -- active session/grace, order, payment, analysis and original/preview checks.
     v_due:=swiftpress_abandoned_drafts.orphan_due(w.attempt_id);
     IF v_due IS NOT NULL AND v_due<=statement_timestamp() THEN
      v_class:='eligible_candidate';
      -- Existing queue RPC still independently requires eligibility authorization.
      PERFORM public.enqueue_abandoned_draft_orphan_cleanup(w.attempt_id);
     END IF;
    END IF;
   END IF;
  END IF;
  INSERT INTO swiftpress_abandoned_draft_discovery.discovered_objects(path,object_id,storage_version,attempt_id,file_id,slot_generation,writer_generation,writer_phase,writer_state,bytes,last_run,classification,eligible_at)
   VALUES(v_path,o.id,o.version,w.attempt_id,coalesce(v_file,w.logical_file_id),w.slot_generation,w.writer_generation,w.writer_phase::text,w.state::text,CASE WHEN o.metadata->>'size' ~ '^[0-9]{1,15}$' THEN (o.metadata->>'size')::bigint ELSE 0 END,s.run_id,v_class,v_due)
   ON CONFLICT(path) DO UPDATE SET last_run=EXCLUDED.last_run,last_seen_at=statement_timestamp(),last_present=true,
    attempt_id=EXCLUDED.attempt_id,file_id=EXCLUDED.file_id,slot_generation=EXCLUDED.slot_generation,
    writer_generation=EXCLUDED.writer_generation,writer_phase=EXCLUDED.writer_phase,writer_state=EXCLUDED.writer_state,
    classification=EXCLUDED.classification,eligible_at=EXCLUDED.eligible_at,
    reappearances=swiftpress_abandoned_draft_discovery.discovered_objects.reappearances+CASE WHEN v_reappeared THEN 1 ELSE 0 END;
  -- Frozen first identity/version is never overwritten after a replacement.
  INSERT INTO swiftpress_abandoned_draft_discovery.discovery_history(run_id,path,object_id,storage_version,classification,reappeared)
   VALUES(s.run_id,v_path,o.id,o.version,v_class,v_reappeared) ON CONFLICT DO NOTHING;
  UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET observed=observed+1,
   eligible=eligible+CASE WHEN v_class='eligible_candidate' THEN 1 ELSE 0 END,
   retained_bytes=retained_bytes+CASE WHEN o.metadata->>'size' ~ '^[0-9]{1,15}$' THEN (o.metadata->>'size')::bigint ELSE 0 END,
   unknown_sizes=unknown_sizes+CASE WHEN coalesce(o.metadata->>'size','') ~ '^[0-9]{1,15}$' THEN 0 ELSE 1 END WHERE singleton;
 END LOOP;
 IF s.phase='history' THEN
  -- Bounded second pass rediscovers paths absent from the current catalog.
  FOR d IN SELECT * FROM swiftpress_abandoned_draft_discovery.discovered_objects
   WHERE (s.cursor IS NULL OR path>s.cursor) ORDER BY path LIMIT p_limit LOOP
   v_seen:=v_seen+1; s.cursor:=d.path;
   IF d.last_run=s.run_id THEN CONTINUE; END IF;
   IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=d.path) THEN
    UPDATE swiftpress_abandoned_draft_discovery.discovered_objects SET last_present=false,classification='catalog_absent',eligible_at=NULL WHERE path=d.path;
    INSERT INTO swiftpress_abandoned_draft_discovery.discovery_history(run_id,path,classification,reappeared)
     VALUES(s.run_id,d.path,'catalog_absent',false) ON CONFLICT DO NOTHING;
   END IF;
  END LOOP;
 END IF;
 IF v_seen<p_limit THEN
  s.cursor:=NULL;
  IF s.phase='inventory' THEN s.phase:='history'; ELSE s.phase:='idle'; END IF;
 END IF;
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET phase=s.phase,cursor=s.cursor,pages=pages+1,
  errors=0,last_error=NULL,
  completed_at=CASE WHEN s.phase='idle' THEN statement_timestamp() ELSE completed_at END WHERE singleton;
 RETURN jsonb_build_object('protocol',1,'state',s.phase,'observed',v_seen,'authorizes_deletion',false,'catalog_scope','restricted_owner_catalog');
END $f$;
CREATE FUNCTION public.record_abandoned_draft_scan_error(p_code text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_code NOT IN ('rpc_unavailable','response_invalid') OR p_code IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid scan error category'; END IF;
 UPDATE swiftpress_abandoned_draft_discovery.daily_scan SET errors=least(errors+1,5),last_error=p_code,
  retry_at=statement_timestamp()+make_interval(mins=>least(1440,15*(1<<errors))),
  phase=CASE WHEN errors>=4 THEN 'review' ELSE phase END
  WHERE singleton AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled);
 RETURN FOUND;
END $f$;
CREATE FUNCTION public.abandoned_draft_scan_status() RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 RETURN
  (SELECT to_jsonb(s)||jsonb_build_object('authorizes_deletion',false,'catalog_scope','restricted_owner_catalog','physical_absence','unverified',
   'oldest_eligible_at',(SELECT eligible_at FROM swiftpress_abandoned_draft_discovery.discovered_objects
     WHERE classification='eligible_candidate' ORDER BY eligible_at,path LIMIT 1))
   FROM swiftpress_abandoned_draft_discovery.daily_scan s WHERE singleton)
;
END $f$;
REVOKE ALL ON swiftpress_abandoned_draft_discovery.daily_scan,swiftpress_abandoned_draft_discovery.discovered_objects,
 swiftpress_abandoned_draft_discovery.discovery_history FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.scan_abandoned_draft_catalog(integer) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.record_abandoned_draft_scan_error(text),public.abandoned_draft_scan_status() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.scan_abandoned_draft_catalog(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_abandoned_draft_scan_error(text),public.abandoned_draft_scan_status() TO service_role;

CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='open' AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='anchored' AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp())
   OR (c.eligibility_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'))
   OR (c.writer_model_accepted AND c.identity_mapping_ready AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain')
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.reconciliation
    WHERE review_reason IS NULL AND next_check_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE retry_at<=statement_timestamp() AND (phase IN ('inventory','history') OR (phase='idle' AND next_start_at<=statement_timestamp())))
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;

DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Daily discovery must install disabled'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_daily_members)
 UNION ALL (SELECT * FROM cp03a_daily_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role')
  AND pg_catalog.has_schema_privilege(r.oid,'swiftpress_abandoned_drafts','USAGE')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation security postcondition failed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='swiftpress_abandoned_drafts' OR (n.nspname='public' AND p.proname IN
   ('observe_abandoned_draft_reconciliation','enqueue_abandoned_draft_orphan_cleanup','coordinate_abandoned_draft_cleanup','abandoned_draft_schedule_ready',
    'claim_abandoned_draft_file_cleanup','recheck_abandoned_draft_file_cleanup',
    'finalize_abandoned_draft_file_cleanup','retry_abandoned_draft_file_cleanup')))
   AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
    OR NOT('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
    OR pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation function security failed'; END IF;
END $post$;
COMMIT;
