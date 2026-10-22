BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Observation only; no Storage scans or deletion authority.
-- Orphans remain protected until positively resolved by the accepted writer
-- model. No timeout, registration absence or Storage absence resolves a writer.
CREATE TEMP TABLE cp03a_reconciliation_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_reconciliation_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
-- UNAPPLIED: observation support only. Requires Architecture review before installation.
-- No Storage mutations, API absence receipts, finality producer or activation.
-- Installation authority/transaction wrapper is the existing CP03A 180000 model.
CREATE TABLE swiftpress_abandoned_drafts.reconciliation_cursor (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton), last_file uuid
);
INSERT INTO swiftpress_abandoned_drafts.reconciliation_cursor(singleton) VALUES(true);
CREATE TABLE swiftpress_abandoned_drafts.reconciliation (
 file_id uuid NOT NULL REFERENCES swiftpress_abandoned_drafts.cleanup_queue(file_id),
 ordinal integer NOT NULL CHECK(ordinal BETWEEN 1 AND 2),
 observations integer NOT NULL DEFAULT 0 CHECK(observations BETWEEN 0 AND 96),
 next_check_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 last_catalog text CHECK(last_catalog IN ('present','absent','identity_mismatch')),
 review_reason text CHECK(review_reason IN ('identity_mismatch','observation_limit')),
 reappearances integer NOT NULL DEFAULT 0 CHECK(reappearances>=0),
 PRIMARY KEY(file_id,ordinal)
);
CREATE INDEX cp03a_reconciliation_due ON swiftpress_abandoned_drafts.reconciliation(next_check_at,file_id,ordinal)
 WHERE review_reason IS NULL;
CREATE INDEX cp03a_reconciliation_review ON swiftpress_abandoned_drafts.reconciliation(file_id,ordinal)
 WHERE review_reason IS NOT NULL;
CREATE TABLE swiftpress_abandoned_drafts.reconciliation_observations (
 file_id uuid NOT NULL, ordinal integer NOT NULL, sequence integer NOT NULL CHECK(sequence BETWEEN 1 AND 96),
 observed_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 manifest_digest text NOT NULL CHECK(manifest_digest~'^[0-9a-f]{64}$'),
 catalog_state text NOT NULL CHECK(catalog_state IN ('present','absent','identity_mismatch')),
 observed_object_id uuid, observed_version text,
 protection_state text NOT NULL CHECK(protection_state IN ('eligible_at_observation','protected_or_unresolved')),
 reappeared boolean NOT NULL,
 api_absence text NOT NULL DEFAULT 'not_checked' CHECK(api_absence='not_checked'),
 physical_absence text NOT NULL DEFAULT 'unverified' CHECK(physical_absence='unverified'),
 PRIMARY KEY(file_id,ordinal,sequence),
 FOREIGN KEY(file_id,ordinal) REFERENCES swiftpress_abandoned_drafts.reconciliation(file_id,ordinal)
);
CREATE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation observations are append-only';
END $f$;
CREATE TRIGGER cp03a_reconciliation_history BEFORE UPDATE OR DELETE
 ON swiftpress_abandoned_drafts.reconciliation_observations
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history();
ALTER TABLE swiftpress_abandoned_drafts.reconciliation_cursor ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.reconciliation_cursor FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.reconciliation_cursor TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.reconciliation ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.reconciliation FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.reconciliation TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.reconciliation_observations ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.reconciliation_observations FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.reconciliation_observations TO swiftpress_function_owner USING(true) WITH CHECK(true);

CREATE FUNCTION public.observe_abandoned_draft_reconciliation(p_limit integer DEFAULT 10) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; r record; obj jsonb; actual record; v_last uuid; v_cursor uuid; v_due timestamptz;
 v_state text; v_reappeared boolean; v_sequence integer; v_review text;
 v_seeded integer:=0; v_observed integer:=0; v_present integer:=0; v_absent integer:=0;
 v_reappearances integer:=0; v_reviews integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_limit IS NULL OR p_limit<1 OR p_limit>10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Reconciliation limit must be 1..10'; END IF;
 -- Existing lifecycle gate; this preparation never enables it. Catalog-only
 -- observation cannot substitute for eligibility, writer or deletion gates.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN
  SELECT last_file INTO v_last FROM swiftpress_abandoned_drafts.reconciliation_cursor WHERE singleton FOR UPDATE;
  v_cursor:=v_last;
  -- Indexed cyclic discovery of immutable queue history, INCLUDING done/review.
  -- No historical backfill scan at installation, no bucket or Storage scan.
  FOR q IN EXECUTE (CASE WHEN v_last IS NULL THEN
   'SELECT file_id,manifest FROM swiftpress_abandoned_drafts.cleanup_queue ORDER BY file_id LIMIT $1'
   ELSE 'SELECT file_id,manifest FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id>$2 ORDER BY file_id LIMIT $1' END)
   USING p_limit,v_last LOOP
   IF jsonb_typeof(q.manifest->'objects') IS DISTINCT FROM 'array'
    OR jsonb_array_length(q.manifest->'objects') NOT BETWEEN 1 AND 2 THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unsupported immutable manifest'; END IF;
   INSERT INTO swiftpress_abandoned_drafts.reconciliation(file_id,ordinal)
    SELECT q.file_id,n FROM generate_series(1,jsonb_array_length(q.manifest->'objects')) n
    ON CONFLICT DO NOTHING;
   v_cursor:=q.file_id; v_seeded:=v_seeded+1;
  END LOOP;
  UPDATE swiftpress_abandoned_drafts.reconciliation_cursor SET last_file=CASE WHEN v_seeded=0 THEN NULL ELSE v_cursor END WHERE singleton;
  FOR r IN SELECT * FROM swiftpress_abandoned_drafts.reconciliation
   WHERE review_reason IS NULL AND next_check_at<=statement_timestamp()
   ORDER BY next_check_at,file_id,ordinal LIMIT (p_limit*2) FOR UPDATE SKIP LOCKED LOOP
   SELECT * INTO STRICT q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=r.file_id;
   obj:=q.manifest->'objects'->(r.ordinal-1);
   -- Same authoritative checks as cleanup claims: canonical orders, payments,
   -- session/retention, analyses, original/preview references, uncertain writers.
   -- Null means protected OR unknown; observation does not relax that decision.
   v_due:=swiftpress_abandoned_drafts.cleanup_due(r.file_id);
   SELECT id,version INTO actual FROM storage.objects
    WHERE bucket_id=obj->>'bucket' AND name=obj->>'path';
   v_state:=CASE WHEN NOT FOUND THEN 'absent'
    WHEN actual.id::text IS DISTINCT FROM obj->>'object_id'
     OR actual.version::text IS DISTINCT FROM obj->>'storage_version' THEN 'identity_mismatch'
    ELSE 'present' END;
   -- A newly visible replacement is a reappearance AND a review case. Never
   -- suppress that observation just because its identity cannot be trusted.
   v_reappeared:=r.last_catalog='absent' AND v_state IN ('present','identity_mismatch');
   v_sequence:=r.observations+1;
   v_review:=CASE WHEN v_state='identity_mismatch' THEN 'identity_mismatch'
    WHEN v_sequence>=96 THEN 'observation_limit' ELSE NULL END;
   INSERT INTO swiftpress_abandoned_drafts.reconciliation_observations
    (file_id,ordinal,sequence,manifest_digest,catalog_state,observed_object_id,observed_version,protection_state,reappeared)
    VALUES(r.file_id,r.ordinal,v_sequence,q.manifest_digest,v_state,actual.id,actual.version,
     CASE WHEN v_due IS NOT NULL AND v_due<=statement_timestamp() THEN 'eligible_at_observation' ELSE 'protected_or_unresolved' END,
     coalesce(v_reappeared,false));
   UPDATE swiftpress_abandoned_drafts.reconciliation SET observations=v_sequence,last_catalog=v_state,
    review_reason=v_review,reappearances=reappearances+CASE WHEN coalesce(v_reappeared,false) THEN 1 ELSE 0 END,
    next_check_at=statement_timestamp()+make_interval(mins=>least(300,15*(1<<least(v_sequence-1,5))))
    WHERE file_id=r.file_id AND ordinal=r.ordinal;
   v_observed:=v_observed+1;
   IF v_state='identity_mismatch' THEN v_reviews:=v_reviews+1;
   ELSIF v_state='absent' THEN v_absent:=v_absent+1;
   ELSE v_present:=v_present+1; END IF;
   IF coalesce(v_reappeared,false) THEN v_reappearances:=v_reappearances+1; END IF;
  END LOOP;
 END IF;
 RETURN jsonb_build_object('protocol',1,'seeded',v_seeded,'observed',v_observed,
  'present',v_present,'absent',v_absent,'reappeared',v_reappearances,'review',v_reviews,
  'authorizes_deletion',false,'physical_absence','unverified',
  'review_sample',coalesce((SELECT jsonb_agg(to_jsonb(x)) FROM
   (SELECT file_id,ordinal,review_reason,observations FROM swiftpress_abandoned_drafts.reconciliation
    WHERE review_reason IS NOT NULL ORDER BY file_id,ordinal LIMIT 20) x),'[]'::jsonb));
END $f$;
REVOKE ALL ON swiftpress_abandoned_drafts.reconciliation_cursor,
 swiftpress_abandoned_drafts.reconciliation,swiftpress_abandoned_drafts.reconciliation_observations
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history(),
 public.observe_abandoned_draft_reconciliation(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.observe_abandoned_draft_reconciliation(integer) TO service_role;

DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
  OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Reconciliation preparation must install disabled'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_reconciliation_members)
 UNION ALL (SELECT * FROM cp03a_reconciliation_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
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
