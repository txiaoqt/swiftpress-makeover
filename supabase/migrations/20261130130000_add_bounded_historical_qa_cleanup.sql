BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED: Architecture review required. Operational API absence only.
-- Separate Human-reviewed bounded legacy QA authority; no physical-erasure receipt or activation.
CREATE TEMP TABLE cp03a_historical_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_historical_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
   OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational cleanup requires disabled, reviewed installation'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT SELECT(validation_status) ON public.order_files TO swiftpress_function_owner;
CREATE SCHEMA swiftpress_historical_qa AUTHORIZATION swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

-- Separate Human-risk-accepted disposable QA authority. Never writer finality.
CREATE TABLE swiftpress_historical_qa.checkpoints (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), reference text NOT NULL CHECK(length(btrim(reference)) BETWEEN 10 AND 500),
 controls jsonb NOT NULL CHECK(jsonb_typeof(controls)='object' AND octet_length(controls::text)<=8000),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(), expires_at timestamptz NOT NULL,
 provider_writer_closure boolean NOT NULL DEFAULT false CHECK(NOT provider_writer_closure),
 CHECK(expires_at>created_at AND expires_at<=created_at+interval '1 hour')
);
CREATE TABLE swiftpress_historical_qa.policy (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton), enabled boolean NOT NULL DEFAULT false,
 checkpoint_id uuid REFERENCES swiftpress_historical_qa.checkpoints(id), activation_reference text,
 CHECK(NOT enabled OR (checkpoint_id IS NOT NULL AND length(btrim(activation_reference)) BETWEEN 10 AND 500))
);
INSERT INTO swiftpress_historical_qa.policy(singleton) VALUES(true);
CREATE TABLE swiftpress_historical_qa.activation_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), checkpoint_id uuid REFERENCES swiftpress_historical_qa.checkpoints(id),
 enabled boolean NOT NULL, reference text NOT NULL CHECK(length(btrim(reference)) BETWEEN 10 AND 500),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE swiftpress_historical_qa.files (
 file_id uuid PRIMARY KEY, submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 paths jsonb NOT NULL CHECK(jsonb_typeof(paths)='array' AND jsonb_array_length(paths) BETWEEN 1 AND 2),
 approved_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX historical_qa_submission ON swiftpress_historical_qa.files(submission_id);
CREATE INDEX historical_qa_paths ON swiftpress_historical_qa.files USING gin(paths);
CREATE TABLE swiftpress_historical_qa.authorizations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), file_id uuid NOT NULL REFERENCES swiftpress_historical_qa.files(file_id),
 checkpoint_id uuid NOT NULL REFERENCES swiftpress_historical_qa.checkpoints(id),
 review_reference text NOT NULL CHECK(length(btrim(review_reference)) BETWEEN 10 AND 500),
 manifest_digest text NOT NULL CHECK(manifest_digest~'^[0-9a-f]{64}$'),
 manifest jsonb NOT NULL CHECK(jsonb_typeof(manifest)='object' AND octet_length(manifest::text)<=4000),
 path text NOT NULL CHECK(length(path) BETWEEN 1 AND 1024), object_id uuid NOT NULL,
 storage_version text NOT NULL CHECK(length(btrim(storage_version)) BETWEEN 1 AND 128), bytes bigint NOT NULL CHECK(bytes>=0),
 generation integer NOT NULL CHECK(generation BETWEEN 1 AND 2),
 state text NOT NULL DEFAULT 'authorized' CHECK(state IN ('authorized','claimed','dispatched','review','absent')),
 claim_id uuid, claimed_at timestamptz, dispatched_at timestamptz,
 UNIQUE(path,generation), UNIQUE(path,object_id,storage_version),
 CHECK((claim_id IS NULL)=(claimed_at IS NULL)), CHECK(state<>'dispatched' OR dispatched_at IS NOT NULL)
);
CREATE FUNCTION swiftpress_historical_qa.guard_authorization() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical authorizations are permanent'; END IF;
 IF (to_jsonb(NEW)-ARRAY['state','claim_id','claimed_at','dispatched_at']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['state','claim_id','claimed_at','dispatched_at'])
  OR (OLD.state<>'authorized' AND NEW.state='authorized')
  OR (OLD.claim_id IS NOT NULL AND (NEW.claim_id,NEW.claimed_at) IS DISTINCT FROM (OLD.claim_id,OLD.claimed_at))
  OR (OLD.dispatched_at IS NOT NULL AND NEW.dispatched_at IS DISTINCT FROM OLD.dispatched_at)
  OR (OLD.state IN ('review','absent') AND NEW IS DISTINCT FROM OLD) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical authorization cannot be rewritten or retried'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER historical_authorization_identity BEFORE UPDATE OR DELETE ON swiftpress_historical_qa.authorizations
 FOR EACH ROW EXECUTE FUNCTION swiftpress_historical_qa.guard_authorization();
CREATE INDEX historical_qa_ready ON swiftpress_historical_qa.authorizations(checkpoint_id,id) WHERE state='authorized';
CREATE TABLE swiftpress_historical_qa.results (
 authorization_id uuid PRIMARY KEY REFERENCES swiftpress_historical_qa.authorizations(id),
 claim_id uuid NOT NULL, outcome text NOT NULL CHECK(outcome IN ('acknowledged','rejected','uncertain','identity_mismatch')),
 evidence jsonb NOT NULL CHECK(jsonb_typeof(evidence)='object' AND octet_length(evidence::text)<=20000),
 accepted_absence boolean NOT NULL, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 physical_erasure boolean NOT NULL DEFAULT false CHECK(NOT physical_erasure)
);
CREATE TABLE swiftpress_historical_qa.reviews (
 authorization_id uuid PRIMARY KEY REFERENCES swiftpress_historical_qa.authorizations(id),
 reference text NOT NULL CHECK(length(btrim(reference)) BETWEEN 10 AND 500),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(), permits_retry boolean NOT NULL DEFAULT false CHECK(NOT permits_retry)
);
CREATE TABLE swiftpress_historical_qa.completions (
 file_id uuid NOT NULL REFERENCES swiftpress_historical_qa.files(file_id), checkpoint_id uuid NOT NULL REFERENCES swiftpress_historical_qa.checkpoints(id),
 authorization_ids uuid[] NOT NULL, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 physical_erasure boolean NOT NULL DEFAULT false CHECK(NOT physical_erasure), PRIMARY KEY(file_id,checkpoint_id)
);
CREATE TABLE swiftpress_historical_qa.observations (
 run_id uuid NOT NULL, path text NOT NULL, object_id uuid, storage_version text, observed_at timestamptz NOT NULL,
 decision text NOT NULL DEFAULT 'human_review_required' CHECK(decision='human_review_required'), PRIMARY KEY(run_id,path)
);
DO $tables$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['checkpoints','policy','activation_events','files','authorizations','results','reviews','completions','observations'] LOOP
  EXECUTE format('ALTER TABLE swiftpress_historical_qa.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE swiftpress_historical_qa.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_only ON swiftpress_historical_qa.%I TO swiftpress_function_owner USING(true) WITH CHECK(true)',t);
  EXECUTE format('REVOKE ALL ON swiftpress_historical_qa.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
 FOREACH t IN ARRAY ARRAY['checkpoints','activation_events','files','results','reviews','completions','observations'] LOOP
  EXECUTE format('CREATE TRIGGER immutable_history BEFORE UPDATE OR DELETE ON swiftpress_historical_qa.%I FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history()',t);
 END LOOP;
END $tables$;

CREATE FUNCTION swiftpress_historical_qa.require_operator() RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF session_user<>'postgres' OR coalesce(current_setting('request.jwt.claims',true),'') NOT IN ('','{}') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Direct Human postgres operation required'; END IF;
END $f$;

-- Identical financial/lifecycle protections, but explicit uncertainty acceptance
-- replaces NO permanent-finality predicate. Never calls or changes that contract.
CREATE FUNCTION swiftpress_historical_qa.eligible(p_file uuid) RETURNS boolean
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f record; due timestamptz;
BEGIN
 SELECT x.id,x.submission_id,x.file_sequence,x.original_bucket,x.original_object_path,x.preview_bucket,x.preview_object_path,
  x.deleted_at,x.cleanup_claimed_at,x.order_id,x.storage_scope,x.validation_status,s.status,s.order_type,s.customer_id,s.guest_session_id,s.configuration_locked_at
 INTO f FROM public.order_files x JOIN public.order_submissions s ON s.id=x.submission_id WHERE x.id=p_file;
 IF NOT FOUND OR f.deleted_at IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR f.order_id IS NOT NULL
  OR f.configuration_locked_at IS NOT NULL OR f.status NOT IN ('draft','expired') OR f.validation_status NOT IN ('valid','invalid')
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=f.submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=f.submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=f.submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
   WHERE x.submission_id=f.submission_id AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=f.submission_id
   AND (w.state='admitted' OR (w.managed AND w.state='uncertain')))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants p WHERE p.submission_id=f.submission_id AND p.expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE submission_id=f.submission_id)
  OR f.original_bucket IS DISTINCT FROM 'order-files' THEN RETURN false; END IF;
 IF f.order_type='walk_in' THEN due:=swiftpress_abandoned_drafts.guest_due(p_file);
 ELSIF f.order_type='registered' AND f.status='expired' AND f.guest_session_id IS NULL AND f.storage_scope='registered'
  AND public.cp03a_file_path_matches(f.original_object_path,'registered/'||f.customer_id::text||'/'||f.submission_id::text||'/'||f.file_sequence::text) THEN
  SELECT abandoned_at INTO due FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=f.submission_id AND customer_id=f.customer_id;
 ELSE RETURN false; END IF;
 IF due IS NULL OR due>statement_timestamp() THEN RETURN false; END IF;
 IF f.preview_object_path IS NOT NULL AND (f.preview_bucket IS DISTINCT FROM 'order-files'
  OR NOT public.cp03a_file_path_matches(f.preview_object_path,'validation-previews/registered/'||f.submission_id::text||'/'||f.id::text||'.pdf')) THEN RETURN false; END IF;
 RETURN NOT EXISTS(SELECT 1 FROM public.order_files x WHERE x.id<>p_file AND
  ((x.original_bucket='order-files' AND x.original_object_path IN (f.original_object_path,f.preview_object_path))
   OR (x.preview_bucket='order-files' AND x.preview_object_path IN (f.original_object_path,f.preview_object_path))))
  AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files q WHERE q.file_id=p_file AND q.paths IS DISTINCT FROM
   (SELECT jsonb_agg(path ORDER BY path) FROM unnest(ARRAY[f.original_object_path,f.preview_object_path]) path WHERE path IS NOT NULL));
END $f$;
CREATE FUNCTION public.prepare_historical_qa_checkpoint(p_reference text,p_controls jsonb,p_expires timestamptz) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE result uuid;
BEGIN
 PERFORM swiftpress_historical_qa.require_operator();
 IF p_controls->'qa_only' IS DISTINCT FROM 'true'::jsonb OR p_controls->'admissions_paused' IS DISTINCT FROM 'true'::jsonb
  OR p_controls->'known_operations_drained' IS DISTINCT FROM 'true'::jsonb
  OR p_controls->'unobservable_provider_writers_risk_accepted' IS DISTINCT FROM 'true'::jsonb
  OR length(btrim(coalesce(p_controls->>'maintenance_evidence','')))<10
  OR p_expires IS NULL OR p_expires<=clock_timestamp() OR p_expires>clock_timestamp()+interval '1 hour' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Human maintenance and residual-risk acceptance required'; END IF;
 INSERT INTO swiftpress_historical_qa.checkpoints(reference,controls,expires_at) VALUES(p_reference,p_controls,p_expires) RETURNING id INTO result;
 RETURN result;
END $f$;
CREATE FUNCTION public.authorize_historical_qa_cleanup(p_checkpoint uuid,p_file uuid,p_objects jsonb,p_review text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE f record; obj jsonb; ordinal integer; result jsonb:='[]'; auth uuid; v_paths jsonb;
BEGIN
 PERFORM swiftpress_historical_qa.require_operator();
 PERFORM 1 FROM swiftpress_historical_qa.checkpoints WHERE id=p_checkpoint AND expires_at>clock_timestamp() FOR UPDATE;
 IF NOT FOUND
  OR jsonb_typeof(p_objects) IS DISTINCT FROM 'array' OR jsonb_array_length(p_objects) NOT BETWEEN 1 AND 2
  OR length(btrim(coalesce(p_review,''))) NOT BETWEEN 10 AND 500 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Reviewed manifest and current checkpoint required'; END IF;
 SELECT s.id INTO f FROM public.order_submissions s JOIN public.order_files x ON x.submission_id=s.id WHERE x.id=p_file FOR UPDATE OF s;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical file missing'; END IF;
 SELECT id,submission_id,original_object_path,preview_object_path INTO f FROM public.order_files WHERE id=p_file;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[f.original_object_path,f.preview_object_path]);
 IF NOT swiftpress_historical_qa.eligible(p_file) THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical file protected or uncertain'; END IF;
 SELECT jsonb_agg(path ORDER BY path) INTO v_paths FROM unnest(ARRAY[f.original_object_path,f.preview_object_path]) path WHERE path IS NOT NULL;
 INSERT INTO swiftpress_historical_qa.files(file_id,submission_id,paths) VALUES(p_file,f.submission_id,v_paths) ON CONFLICT DO NOTHING;
 IF (SELECT count(DISTINCT o->>'path') FROM jsonb_array_elements(p_objects) o)<>jsonb_array_length(p_objects) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Duplicate manifest object'; END IF;
 -- Every required original/preview is either present in this reviewed manifest
 -- or already has accepted absence and remains absent now. Missing is not proof.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_paths) p WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_objects) o WHERE o->>'path'=p)
  AND (EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=p)
   OR NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.authorizations a JOIN swiftpress_historical_qa.results r ON r.authorization_id=a.id
    WHERE a.file_id=p_file AND a.path=p AND r.accepted_absence))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Every original and preview requires exact evidence'; END IF;
 IF (SELECT count(*) FROM swiftpress_historical_qa.authorizations WHERE checkpoint_id=p_checkpoint)+jsonb_array_length(p_objects)>40 THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Checkpoint forty-object authorization limit'; END IF;
 FOR obj IN SELECT * FROM jsonb_array_elements(p_objects) LOOP
  IF obj->>'kind' NOT IN ('original','preview') OR obj->>'kind' IS NULL
   OR (obj->>'kind'='original' AND obj->>'path' IS DISTINCT FROM f.original_object_path)
   OR (obj->>'kind'='preview' AND obj->>'path' IS DISTINCT FROM f.preview_object_path)
   OR obj->>'bucket' IS DISTINCT FROM 'order-files' OR NOT v_paths ? (obj->>'path')
   OR NOT EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id='order-files' AND o.name=obj->>'path'
    AND o.id::text=obj->>'object_id' AND o.version=obj->>'storage_version' AND o.metadata->'size'=obj->'bytes') THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical manifest identity mismatch'; END IF;
  SELECT coalesce(max(generation),0)+1 INTO ordinal FROM swiftpress_historical_qa.authorizations WHERE path=obj->>'path';
  IF ordinal>2 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Two generations exhausted; mandatory Human review'; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.authorizations WHERE path=obj->>'path' AND state IN ('authorized','claimed','dispatched')) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unresolved previous generation requires Human recovery review'; END IF;
  INSERT INTO swiftpress_historical_qa.authorizations(file_id,checkpoint_id,review_reference,manifest_digest,manifest,path,object_id,storage_version,bytes,generation)
   VALUES(p_file,p_checkpoint,p_review,encode(sha256(convert_to(obj::text,'UTF8')),'hex'),obj,obj->>'path',(obj->>'object_id')::uuid,obj->>'storage_version',(obj->>'bytes')::bigint,ordinal) RETURNING id INTO auth;
  result:=result||jsonb_build_array(jsonb_build_object('authorization_id',auth,'generation',ordinal));
 END LOOP;
 RETURN result;
END $f$;
CREATE FUNCTION public.activate_historical_qa_cleanup(p_checkpoint uuid,p_reference text,p_enabled boolean) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_historical_qa.require_operator();
 IF p_enabled IS NULL OR (p_enabled AND (length(btrim(coalesce(p_reference,''))) NOT BETWEEN 10 AND 500
  OR NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.checkpoints WHERE id=p_checkpoint AND expires_at>clock_timestamp()))) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Explicit current activation decision required'; END IF;
 PERFORM 1 FROM swiftpress_historical_qa.policy WHERE singleton FOR UPDATE;
 INSERT INTO swiftpress_historical_qa.activation_events(checkpoint_id,enabled,reference)
  SELECT CASE WHEN p_enabled THEN p_checkpoint ELSE checkpoint_id END,p_enabled,coalesce(nullif(btrim(p_reference),''),'Direct postgres disable request')
  FROM swiftpress_historical_qa.policy WHERE singleton;
 UPDATE swiftpress_historical_qa.policy SET enabled=p_enabled,checkpoint_id=CASE WHEN p_enabled THEN p_checkpoint END,
  activation_reference=CASE WHEN p_enabled THEN p_reference END WHERE singleton;
 RETURN true;
END $f$;
-- A crash never causes another DELETE. Human may close the unresolved slot
-- for review; a different observed generation still needs a new authorization.
CREATE FUNCTION public.review_historical_qa_claim(p_authorization uuid,p_reference text) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_historical_qa.require_operator();
 IF length(btrim(coalesce(p_reference,''))) NOT BETWEEN 10 AND 500 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Explicit recovery review required'; END IF;
 PERFORM 1 FROM swiftpress_historical_qa.policy WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy WHERE enabled) THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Disable historical policy before crash review'; END IF;
 UPDATE swiftpress_historical_qa.authorizations SET state='review' WHERE id=p_authorization AND state IN ('claimed','dispatched');
 IF NOT FOUND THEN RETURN false; END IF;
 INSERT INTO swiftpress_historical_qa.reviews(authorization_id,reference) VALUES(p_authorization,p_reference);
 RETURN true;
END $f$;
CREATE FUNCTION public.claim_historical_qa_cleanup() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE a record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 -- Serialize this separate executor; an unresolved claim is never lease-stolen.
 PERFORM 1 FROM swiftpress_historical_qa.policy WHERE singleton FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy p JOIN swiftpress_historical_qa.checkpoints c ON c.id=p.checkpoint_id
  WHERE p.enabled AND c.expires_at>clock_timestamp()) OR EXISTS(SELECT 1 FROM swiftpress_historical_qa.authorizations WHERE state IN ('claimed','dispatched')) THEN RETURN NULL; END IF;
 SELECT x.* INTO a FROM swiftpress_historical_qa.authorizations x JOIN swiftpress_historical_qa.policy p ON p.checkpoint_id=x.checkpoint_id
  WHERE x.state='authorized' ORDER BY x.id LIMIT 1 FOR UPDATE OF x;
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE swiftpress_historical_qa.authorizations SET state='claimed',claim_id=gen_random_uuid(),claimed_at=clock_timestamp() WHERE id=a.id RETURNING * INTO a;
 RETURN jsonb_build_object('protocol',1,'policy','historical_qa_risk_accepted','provider_writer_closure',false,'bucket','order-files',
  'authorization_id',a.id,'file_id',a.file_id,'claim_id',a.claim_id,'generation',a.generation,'path',a.path,'object_id',a.object_id,'storage_version',a.storage_version,'bytes',a.bytes);
END $f$;
CREATE FUNCTION public.dispatch_historical_qa_cleanup(p_authorization uuid,p_claim uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE a record; s uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT q.submission_id INTO s FROM swiftpress_historical_qa.authorizations x JOIN swiftpress_historical_qa.files q ON q.file_id=x.file_id WHERE x.id=p_authorization;
 PERFORM 1 FROM public.order_submissions WHERE id=s FOR UPDATE;
 SELECT * INTO a FROM swiftpress_historical_qa.authorizations WHERE id=p_authorization AND claim_id=p_claim FOR UPDATE;
 IF NOT FOUND OR a.state<>'claimed' OR a.claimed_at+interval '1 minute'<=clock_timestamp() THEN RETURN false; END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY(SELECT jsonb_array_elements_text(paths) FROM swiftpress_historical_qa.files WHERE file_id=a.file_id));
 IF NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy p JOIN swiftpress_historical_qa.checkpoints c ON c.id=p.checkpoint_id
   WHERE p.enabled AND p.checkpoint_id=a.checkpoint_id AND c.expires_at>clock_timestamp())
  OR NOT swiftpress_historical_qa.eligible(a.file_id)
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=a.path AND id=a.object_id AND version=a.storage_version AND metadata->'size'=to_jsonb(a.bytes)) THEN RETURN false; END IF;
 UPDATE swiftpress_historical_qa.authorizations SET state='dispatched',dispatched_at=clock_timestamp() WHERE id=a.id;
 RETURN true;
END $f$;
CREATE FUNCTION public.record_historical_qa_cleanup(p_authorization uuid,p_claim uuid,p_outcome text,p_evidence jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE a record; previous record; obj jsonb; accepted boolean:=false; completed boolean:=false; s uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_outcome IS NULL OR p_outcome NOT IN ('acknowledged','rejected','uncertain','identity_mismatch')
  OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' OR octet_length(p_evidence::text)>20000
  OR p_evidence->'protocol' IS DISTINCT FROM '2'::jsonb OR p_evidence->>'provider_version' IS DISTINCT FROM '1.80.2'
  OR p_evidence->'physical_erasure' IS DISTINCT FROM 'false'::jsonb
  OR jsonb_typeof(p_evidence->'absent') IS DISTINCT FROM 'boolean'
  OR (p_outcome<>'acknowledged' AND p_evidence->'absent' IS DISTINCT FROM 'false'::jsonb) THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid historical operational evidence'; END IF;
 SELECT q.submission_id INTO s FROM swiftpress_historical_qa.authorizations x JOIN swiftpress_historical_qa.files q ON q.file_id=x.file_id WHERE x.id=p_authorization;
 PERFORM 1 FROM public.order_submissions WHERE id=s FOR UPDATE;
 SELECT * INTO a FROM swiftpress_historical_qa.authorizations WHERE id=p_authorization AND claim_id=p_claim FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('recorded',false); END IF;
 SELECT * INTO previous FROM swiftpress_historical_qa.results WHERE authorization_id=a.id;
 IF FOUND THEN RETURN jsonb_build_object('recorded',previous.claim_id=p_claim AND previous.outcome=p_outcome AND previous.evidence=p_evidence); END IF;
 IF a.state NOT IN ('claimed','dispatched') THEN RETURN jsonb_build_object('recorded',false); END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY(SELECT jsonb_array_elements_text(paths) FROM swiftpress_historical_qa.files WHERE file_id=a.file_id));
 IF p_outcome='acknowledged' THEN
  obj:=p_evidence->'response'->'objects'->0;
  IF a.state<>'dispatched' OR p_evidence->'absent' IS DISTINCT FROM 'true'::jsonb
   OR p_evidence->'response'->'status' IS DISTINCT FROM '200'::jsonb
   OR jsonb_typeof(p_evidence->'response'->'objects') IS DISTINCT FROM 'array'
   OR jsonb_array_length(p_evidence->'response'->'objects')<>1
   OR obj->>'id' IS DISTINCT FROM a.object_id::text OR obj->>'bucket_id' IS DISTINCT FROM 'order-files'
   OR obj->>'name' IS DISTINCT FROM a.path OR obj->>'version' IS DISTINCT FROM a.storage_version
   OR obj->'metadata'->'size' IS DISTINCT FROM to_jsonb(a.bytes)
   OR p_evidence->'absence_response' NOT IN ('{"http_status":400,"status":404,"code":"NoSuchKey"}'::jsonb,'{"http_status":404,"status":404,"code":"NoSuchKey"}'::jsonb)
   OR p_evidence->'absence_response' IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact deletion acknowledgement and authorized absence required'; END IF;
  accepted:=swiftpress_historical_qa.eligible(a.file_id)
   AND EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy p JOIN swiftpress_historical_qa.checkpoints c ON c.id=p.checkpoint_id
    WHERE p.enabled AND p.checkpoint_id=a.checkpoint_id AND c.expires_at>clock_timestamp())
   AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=a.path);
 END IF;
 INSERT INTO swiftpress_historical_qa.results(authorization_id,claim_id,outcome,evidence,accepted_absence) VALUES(a.id,p_claim,p_outcome,p_evidence,accepted);
 UPDATE swiftpress_historical_qa.authorizations SET state=CASE WHEN accepted THEN 'absent' ELSE 'review' END WHERE id=a.id;
 -- Logical retirement is this separate operational ledger, never permanent
 -- finality, resolved writer state, or the managed cleanup queue's done state.
 IF accepted AND NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.files q CROSS JOIN LATERAL jsonb_array_elements_text(q.paths) path WHERE q.file_id=a.file_id
   AND (EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=path)
    OR NOT EXISTS(SELECT 1 FROM swiftpress_historical_qa.authorizations x WHERE x.file_id=a.file_id AND x.path=path AND x.state='absent'
      AND x.generation=(SELECT max(y.generation) FROM swiftpress_historical_qa.authorizations y WHERE y.path=x.path)))) THEN
  INSERT INTO swiftpress_historical_qa.completions(file_id,checkpoint_id,authorization_ids)
   SELECT a.file_id,a.checkpoint_id,array_agg(id ORDER BY id) FROM swiftpress_historical_qa.authorizations WHERE file_id=a.file_id AND state='absent'
   ON CONFLICT DO NOTHING; completed:=true;
 END IF;
 RETURN jsonb_build_object('recorded',true,'accepted_absence',accepted,'completed',completed);
END $f$;

-- Scanner observes each new generation, without granting another DELETE.
CREATE FUNCTION swiftpress_historical_qa.observe_scan() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.authorizations WHERE path=NEW.path)
  AND NEW.object_id IS NOT NULL THEN
  INSERT INTO swiftpress_historical_qa.observations(run_id,path,object_id,storage_version,observed_at)
   VALUES(NEW.run_id,NEW.path,NEW.object_id,NEW.storage_version,NEW.observed_at) ON CONFLICT DO NOTHING;
 END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER historical_qa_scan_observation AFTER INSERT ON swiftpress_abandoned_draft_discovery.discovery_history
 FOR EACH ROW EXECUTE FUNCTION swiftpress_historical_qa.observe_scan();

-- A reviewed file is a persistent tombstone. Existing submission/path locks
-- serialize new DB admissions and financial/reference mutations with approval.
CREATE FUNCTION public.guard_historical_qa_references() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s uuid; v_paths text[];
BEGIN
 IF TG_TABLE_NAME='order_submissions' THEN s:=NEW.id;
 ELSIF TG_TABLE_NAME='file_analyses' THEN SELECT submission_id INTO s FROM public.order_files WHERE id=NEW.file_id;
 ELSE s:=NEW.submission_id; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=s FOR UPDATE;
 IF TG_TABLE_NAME IN ('order_files','writes') THEN
  IF TG_TABLE_NAME='writes' THEN v_paths:=ARRAY[NEW.object_path];
  ELSE v_paths:=ARRAY[NEW.original_object_path,NEW.preview_object_path]; END IF;
  PERFORM swiftpress_abandoned_drafts.lock_object_references(v_paths);
  IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files f WHERE f.paths ?| array_remove(v_paths,NULL)) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical QA path retired for review'; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=s) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical QA submission retired for review'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER historical_qa_writer_guard BEFORE INSERT OR UPDATE ON swiftpress_abandoned_drafts.writes
 FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_historical_qa FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON SCHEMA swiftpress_historical_qa FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.prepare_historical_qa_checkpoint(text,jsonb,timestamptz),public.authorize_historical_qa_cleanup(uuid,uuid,jsonb,text),
 public.activate_historical_qa_cleanup(uuid,text,boolean),public.review_historical_qa_claim(uuid,text),public.claim_historical_qa_cleanup(),public.dispatch_historical_qa_cleanup(uuid,uuid),
 public.record_historical_qa_cleanup(uuid,uuid,text,jsonb),public.guard_historical_qa_references() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.prepare_historical_qa_checkpoint(text,jsonb,timestamptz),public.authorize_historical_qa_cleanup(uuid,uuid,jsonb,text),
 public.activate_historical_qa_cleanup(uuid,text,boolean),public.review_historical_qa_claim(uuid,text),public.guard_historical_qa_references() TO postgres;
GRANT EXECUTE ON FUNCTION public.claim_historical_qa_cleanup(),public.dispatch_historical_qa_cleanup(uuid,uuid),public.record_historical_qa_cleanup(uuid,uuid,text,jsonb) TO service_role;
RESET ROLE;
-- Provider-owned table: policy installation still requires its real owner.
-- No new UPDATE/DELETE privilege, owner membership, or broad catalog access.
CREATE POLICY cp03a_historical_reviewed_identity ON storage.objects FOR SELECT TO swiftpress_function_owner USING (
 bucket_id='order-files' AND EXISTS(SELECT 1 FROM swiftpress_historical_qa.files f WHERE f.paths ? objects.name));
DO $operator_visibility$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['order_submissions','order_files','orders','payments','guest_sessions','file_analyses'] LOOP
  EXECUTE format('CREATE POLICY cp03a_historical_operator_review ON public.%I FOR SELECT TO swiftpress_function_owner USING(session_user=%L)',t,'postgres');
 END LOOP;
END $operator_visibility$;
CREATE POLICY cp03a_historical_submission_lock ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
 USING ((session_user='postgres' OR (public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM swiftpress_historical_qa.files f WHERE f.submission_id=order_submissions.id)))
  AND status IN ('draft','expired') AND configuration_locked_at IS NULL) WITH CHECK(false);
CREATE TRIGGER historical_qa_submission_guard BEFORE UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
CREATE TRIGGER historical_qa_order_guard BEFORE INSERT OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
CREATE TRIGGER historical_qa_payment_guard BEFORE INSERT OR UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
CREATE TRIGGER historical_qa_file_guard BEFORE INSERT OR UPDATE ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
CREATE TRIGGER historical_qa_analysis_guard BEFORE INSERT OR UPDATE ON public.file_analyses FOR EACH ROW EXECUTE FUNCTION public.guard_historical_qa_references();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.guard_historical_qa_references() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_historical_members)
 UNION ALL (SELECT * FROM cp03a_historical_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM swiftpress_historical_qa.policy WHERE enabled)
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Historical installer must restore authority and remain disabled'; END IF;
END $post$;
COMMIT;
