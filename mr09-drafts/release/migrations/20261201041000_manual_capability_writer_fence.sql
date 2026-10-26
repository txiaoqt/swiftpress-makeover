-- PROVISIONAL / UNAPPLIED. After 040000, before 050000. No physical cleanup authority.
-- The pinned CP Validator calls claim, then start, then performs its one Storage PUT.
-- This patch keeps those RPC signatures and all Registered/Guest paths intact.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_fence_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_fence_schema ON COMMIT DROP AS
 SELECT nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE mr09_fence_functions ON COMMIT DROP AS
 SELECT oid::regprocedure::text AS signature,proowner,proacl,prosecdef,proconfig,provolatile
 FROM pg_proc WHERE oid IN ('public.claim_managed_draft_write(uuid,text)'::regprocedure,
  'public.start_managed_draft_storage_write(uuid,uuid)'::regprocedure,
  'swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure);
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regclass('swiftpress_manual.capabilities') IS NULL
  OR to_regclass('swiftpress_manual.intakes') IS NULL
  OR (SELECT count(*) FROM mr09_fence_functions)<>3
  OR EXISTS(SELECT 1 FROM mr09_fence_functions WHERE proowner<>'swiftpress_function_owner'::regrole
   OR NOT prosecdef OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog','lock_timeout=2s']::text[])
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM mr09_fence_members WHERE roleid='swiftpress_function_owner'::regrole
   AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Manual capability writer predecessor or authority differs' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

-- Durable evidence is written in the same transaction that moves receiving to
-- storage_started. A portal attempt has an immutable intake -> capability FK;
-- Staff Direct Upload has actor_id instead and never consults portal revocation.
CREATE TABLE swiftpress_manual.portal_writer_starts(
 attempt_id uuid PRIMARY KEY REFERENCES swiftpress_manual.intakes(attempt_id),
 capability_id uuid NOT NULL REFERENCES swiftpress_manual.capabilities(id),
 started_at timestamptz NOT NULL
);
ALTER TABLE swiftpress_manual.portal_writer_starts ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_manual.portal_writer_starts FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_manual.portal_writer_starts TO swiftpress_function_owner
 USING(true) WITH CHECK(true);
CREATE TRIGGER immutable_portal_writer_start BEFORE UPDATE OR DELETE ON swiftpress_manual.portal_writer_starts
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.immutable_terminal();
REVOKE ALL ON TABLE swiftpress_manual.portal_writer_starts FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swiftpress_manual.assert_portal_writer_admission(p_attempt_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w swiftpress_abandoned_drafts.writes%ROWTYPE; i swiftpress_manual.intakes%ROWTYPE;
 c swiftpress_manual.capabilities%ROWTYPE; s record;
BEGIN
 SELECT * INTO w
  FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND OR w.writer IS DISTINCT FROM 'manual_managed' THEN RETURN; END IF;
 SELECT * INTO i FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id;
 IF NOT FOUND OR i.submission_id IS DISTINCT FROM w.submission_id
  OR ((i.actor_id IS NULL) = (i.capability_id IS NULL)) THEN
  RAISE EXCEPTION 'Manual writer intake unavailable' USING ERRCODE='PT409'; END IF;
 IF i.actor_id IS NOT NULL THEN RETURN; END IF;
 -- Callers already hold the submission row lock. Capability invalidation obtains
 -- the same lock first, then changes the capability, so this lock cannot race it.
 SELECT * INTO c FROM swiftpress_manual.capabilities WHERE id=i.capability_id FOR UPDATE;
 SELECT branch_id,origin,status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=w.submission_id;
 IF NOT FOUND OR c.id IS NULL OR c.submission_id IS DISTINCT FROM w.submission_id
  OR c.branch_id IS DISTINCT FROM s.branch_id OR s.origin IS DISTINCT FROM 'staff_initiated'
  OR s.status IS DISTINCT FROM 'draft' OR s.configuration_locked_at IS NOT NULL
  OR c.file_sequence IS DISTINCT FROM w.logical_file_sequence OR c.generation IS DISTINCT FROM w.slot_generation
  OR c.revoked_at IS NOT NULL OR c.expires_at<=clock_timestamp()
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots sl
   WHERE sl.submission_id=w.submission_id AND sl.file_sequence=w.logical_file_sequence
    AND sl.generation=w.slot_generation) THEN
  RAISE EXCEPTION 'Manual upload capability unavailable' USING ERRCODE='PT409'; END IF;
END $f$;

CREATE FUNCTION swiftpress_manual.record_portal_writer_start(p_attempt_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE i swiftpress_manual.intakes%ROWTYPE; c swiftpress_manual.capabilities%ROWTYPE;
 n timestamptz; w text;
BEGIN
 SELECT writer INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND OR w IS DISTINCT FROM 'manual_managed' THEN RETURN; END IF;
 SELECT * INTO i FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Manual writer intake unavailable' USING ERRCODE='PT409'; END IF;
 IF i.capability_id IS NULL THEN RETURN; END IF;
 -- Recheck at the database start transition, including a deadline crossed while
 -- the RPC was running. Failure rolls back storage_started and leaves no evidence.
 SELECT * INTO c FROM swiftpress_manual.capabilities WHERE id=i.capability_id FOR UPDATE;
 n:=clock_timestamp();
 IF c.id IS NULL OR c.revoked_at IS NOT NULL OR c.expires_at<=n THEN
  RAISE EXCEPTION 'Manual upload capability unavailable' USING ERRCODE='PT409'; END IF;
 INSERT INTO swiftpress_manual.portal_writer_starts(attempt_id,capability_id,started_at)
 VALUES(p_attempt_id,i.capability_id,n);
END $f$;

CREATE FUNCTION swiftpress_manual.assert_portal_registration(p_attempt_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w swiftpress_abandoned_drafts.writes%ROWTYPE; i swiftpress_manual.intakes%ROWTYPE;
 c swiftpress_manual.capabilities%ROWTYPE; e swiftpress_manual.portal_writer_starts%ROWTYPE; s record;
BEGIN
 SELECT * INTO w
  FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND OR w.writer IS DISTINCT FROM 'manual_managed' THEN RETURN; END IF;
 SELECT * INTO i FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id;
 IF NOT FOUND OR i.submission_id IS DISTINCT FROM w.submission_id
  OR ((i.actor_id IS NULL) = (i.capability_id IS NULL)) THEN
  RAISE EXCEPTION 'Manual writer intake unavailable' USING ERRCODE='PT409'; END IF;
 IF i.actor_id IS NOT NULL THEN RETURN; END IF;
 SELECT * INTO c FROM swiftpress_manual.capabilities WHERE id=i.capability_id;
 SELECT * INTO e FROM swiftpress_manual.portal_writer_starts WHERE attempt_id=p_attempt_id;
 SELECT branch_id,origin INTO s FROM public.order_submissions WHERE id=w.submission_id;
 -- Revocation closes future starts, not a validly started in-flight receipt.
 -- Current portal credentials are separately required by portal-facing RPCs.
 IF c.id IS NULL OR e.attempt_id IS NULL OR e.capability_id IS DISTINCT FROM c.id
  OR c.submission_id IS DISTINCT FROM w.submission_id OR c.branch_id IS DISTINCT FROM s.branch_id
  OR s.origin IS DISTINCT FROM 'staff_initiated'
  OR c.file_sequence IS DISTINCT FROM w.logical_file_sequence OR c.generation IS DISTINCT FROM w.slot_generation
  OR e.started_at<c.created_at OR e.started_at>=c.expires_at
  OR (c.revoked_at IS NOT NULL AND e.started_at>c.revoked_at)
  OR w.writer_phase IS DISTINCT FROM 'storage_accepted' THEN
  RAISE EXCEPTION 'Manual portal writer start evidence unavailable' USING ERRCODE='PT409'; END IF;
END $f$;

-- A source guard is required because these are protected CP functions. The
-- replacements inject only Manual checks; pg_get_functiondef retains the exact
-- final pinned body, signature, SECURITY DEFINER, search path and lock timeout.
DO $replace$ DECLARE o oid; d text; a text; b text;
BEGIN
 o:='public.claim_managed_draft_write(uuid,text)'::regprocedure;
 IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid=o)<>'b6662031555206822cdcada606580a7e' THEN
  RAISE EXCEPTION 'Pinned CP claim source differs' USING ERRCODE='55000'; END IF;
 d:=pg_get_functiondef(o);
 a:=' SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;';
 b:=' PERFORM swiftpress_manual.assert_portal_writer_admission(p_attempt_id);'||E'\n'||a;
 IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'CP claim patch anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,a,b);

 o:='public.start_managed_draft_storage_write(uuid,uuid)'::regprocedure;
 IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid=o)<>'69f87879cfdcd4d26943f2b55cd07298' THEN
  RAISE EXCEPTION 'Pinned CP start source differs' USING ERRCODE='55000'; END IF;
 d:=pg_get_functiondef(o);
 a:=' UPDATE swiftpress_abandoned_drafts.writes SET writer_phase=''storage_started'',';
 b:=' PERFORM swiftpress_manual.assert_portal_writer_admission(p_attempt_id);'||E'\n'||a;
 IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'CP start patch anchor differs' USING ERRCODE='55000'; END IF;
 d:=replace(d,a,b);
 a:=' IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE=''PT409'',MESSAGE=''Storage writer already started or closed''; END IF;';
 b:=a||E'\n'||' PERFORM swiftpress_manual.record_portal_writer_start(p_attempt_id);';
 IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'CP start evidence anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,a,b);

 o:='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure;
 IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid=o)<>'3bf6854ae1ca4ce23b406549329ff39d' THEN
  RAISE EXCEPTION 'Pinned CP registration source differs' USING ERRCODE='55000'; END IF;
 d:=pg_get_functiondef(o);
 a:=' PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(p_attempt_id);';
 b:=a||E'\n'||' PERFORM swiftpress_manual.assert_portal_registration(p_attempt_id);';
 IF (length(d)-length(replace(d,a,'')))<>length(a) THEN RAISE EXCEPTION 'CP registration patch anchor differs' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,a,b);
END $replace$;

REVOKE ALL ON FUNCTION swiftpress_manual.assert_portal_writer_admission(uuid),
 swiftpress_manual.record_portal_writer_start(uuid),
 swiftpress_manual.assert_portal_registration(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM mr09_fence_members
   EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
  UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM mr09_fence_members))
  OR EXISTS((SELECT nspacl FROM mr09_fence_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public')
   UNION ALL(SELECT nspacl FROM pg_namespace WHERE nspname='public' EXCEPT SELECT nspacl FROM mr09_fence_schema))
  OR EXISTS(SELECT 1 FROM mr09_fence_functions f JOIN pg_proc p ON p.oid=f.signature::regprocedure
   WHERE p.proowner IS DISTINCT FROM f.proowner OR p.proacl IS DISTINCT FROM f.proacl
    OR p.prosecdef IS DISTINCT FROM f.prosecdef OR p.proconfig IS DISTINCT FROM f.proconfig
    OR p.provolatile IS DISTINCT FROM f.provolatile) THEN
  RAISE EXCEPTION 'Manual writer fence authority restoration failed' USING ERRCODE='55000'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
