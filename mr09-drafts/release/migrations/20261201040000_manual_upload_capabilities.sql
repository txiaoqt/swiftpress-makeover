-- PROVISIONAL / UNAPPLIED. After 030000. Upload-only one-slot capabilities.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_cap_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_cap_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $g$ BEGIN IF current_user<>'postgres' OR to_regprocedure('public.issue_manual_draft_upload(uuid,text,text,bigint)') IS NULL
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM mr09_cap_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Manual capability predecessor/authority differs' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE TABLE swiftpress_manual.capabilities(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 branch_id uuid NOT NULL,file_sequence integer NOT NULL CHECK(file_sequence>0),generation uuid NOT NULL,
 token_digest bytea NOT NULL CHECK(octet_length(token_digest)=32),created_by uuid NOT NULL,
 created_at timestamptz NOT NULL,expires_at timestamptz NOT NULL,revoked_at timestamptz,
 CHECK(expires_at>created_at AND expires_at<=created_at+interval '15 minutes')
);
CREATE UNIQUE INDEX mr09_one_live_capability ON swiftpress_manual.capabilities(submission_id) WHERE revoked_at IS NULL;
ALTER TABLE swiftpress_manual.capabilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_manual.capabilities FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_manual.capabilities TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_manual.intakes ADD FOREIGN KEY(capability_id) REFERENCES swiftpress_manual.capabilities(id);
CREATE FUNCTION swiftpress_manual.guard_capability() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' OR (to_jsonb(NEW)-'revoked_at') IS DISTINCT FROM (to_jsonb(OLD)-'revoked_at')
  OR (OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS DISTINCT FROM OLD.revoked_at) THEN
  RAISE EXCEPTION 'Manual capability identity/revocation is immutable' USING ERRCODE='55000'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER immutable_capability BEFORE UPDATE OR DELETE ON swiftpress_manual.capabilities FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.guard_capability();
CREATE FUNCTION swiftpress_manual.revoke_terminal_capabilities() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN UPDATE swiftpress_manual.capabilities SET revoked_at=NEW.closed_at WHERE submission_id=NEW.submission_id AND revoked_at IS NULL; RETURN NEW; END $f$;
CREATE TRIGGER revoke_terminal_capabilities AFTER INSERT ON swiftpress_manual.terminals FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.revoke_terminal_capabilities();
CREATE FUNCTION public.issue_manual_upload_link(p_submission_id uuid,p_expires_at timestamptz) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid;c jsonb;g uuid;t text:=replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');n timestamptz;r swiftpress_manual.capabilities%ROWTYPE;
BEGIN
 b:=swiftpress_manual.staff_scope(p_submission_id); c:=swiftpress_manual.upload_context(p_submission_id);
 n:=clock_timestamp();
 IF p_expires_at IS NULL OR p_expires_at<=n OR p_expires_at>n+interval '15 minutes' OR c->>'can_upload_more' IS DISTINCT FROM 'true' THEN
  RAISE EXCEPTION 'Valid fifteen-minute upload slot required' USING ERRCODE='22023'; END IF;
 INSERT INTO swiftpress_abandoned_drafts.slots(submission_id,file_sequence) VALUES(p_submission_id,(c->>'next_file_sequence')::integer) ON CONFLICT DO NOTHING;
 SELECT generation INTO g FROM swiftpress_abandoned_drafts.slots WHERE submission_id=p_submission_id AND file_sequence=(c->>'next_file_sequence')::integer;
 -- Staff can issue upload access, but cannot replace an unexpired, open slot's
 -- credential. Only expiration or canonical slot closure permits fresh access.
 IF EXISTS(SELECT 1 FROM swiftpress_manual.capabilities WHERE submission_id=p_submission_id
  AND revoked_at IS NULL AND expires_at>n AND file_sequence=(c->>'next_file_sequence')::integer AND generation=g) THEN
  RAISE EXCEPTION 'Temporary upload access is already issued for this slot' USING ERRCODE='PT409'; END IF;
 UPDATE swiftpress_manual.capabilities SET revoked_at=n WHERE submission_id=p_submission_id AND revoked_at IS NULL;
 INSERT INTO swiftpress_manual.capabilities(submission_id,branch_id,file_sequence,generation,token_digest,created_by,created_at,expires_at)
 VALUES(p_submission_id,b,(c->>'next_file_sequence')::integer,g,sha256(convert_to(t,'UTF8')),public.current_profile_id(),n,p_expires_at) RETURNING * INTO r;
 RETURN jsonb_build_object('protocol',1,'capability_id',r.id,'submission_id',r.submission_id,'branch_id',r.branch_id,
  'generation',r.generation,'file_sequence',r.file_sequence,'token',t,'database_now',n,'expires_at',r.expires_at,'revoked_at',NULL);
END $f$;
CREATE FUNCTION swiftpress_manual.link_scope(p_capability_id uuid,p_token text,p_require_slot boolean DEFAULT true) RETURNS swiftpress_manual.capabilities
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;s uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_token IS NULL OR p_token!~'^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'Upload access unavailable' USING ERRCODE='42501'; END IF;
 SELECT submission_id INTO s FROM swiftpress_manual.capabilities WHERE id=p_capability_id;
 IF s IS NULL THEN RAISE EXCEPTION 'Upload access unavailable' USING ERRCODE='42501'; END IF;
 -- Same submission-first order as staff admission, registration and closure.
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(s);
 SELECT * INTO r FROM swiftpress_manual.capabilities WHERE id=p_capability_id FOR UPDATE;
 IF r.revoked_at IS NOT NULL OR r.expires_at<=clock_timestamp() OR r.token_digest IS DISTINCT FROM sha256(convert_to(p_token,'UTF8'))
  OR (p_require_slot AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots WHERE submission_id=r.submission_id
   AND file_sequence=r.file_sequence AND generation=r.generation)) THEN
  RAISE EXCEPTION 'Upload access expired, revoked or replaced' USING ERRCODE='42501'; END IF;
 RETURN r;
END $f$;
CREATE FUNCTION public.get_manual_link_upload_context(p_capability_id uuid,p_token text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;c jsonb;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token);c:=swiftpress_manual.upload_context(r.submission_id);
 IF (c->>'next_file_sequence')::integer IS DISTINCT FROM r.file_sequence THEN RAISE EXCEPTION 'Upload slot replaced' USING ERRCODE='PT409'; END IF;
 RETURN c||jsonb_build_object('expires_at',r.expires_at);
END $f$;
CREATE FUNCTION public.resolve_manual_upload_link(p_capability_id uuid,p_token text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token,false);
 RETURN jsonb_build_object('submission_id',r.submission_id,'branch_id',r.branch_id,'expires_at',r.expires_at);
END $f$;
CREATE FUNCTION public.issue_manual_link_draft_upload(p_capability_id uuid,p_token text,p_original_file_name text,p_mime_type text,p_size_bytes bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;c jsonb;u jsonb;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token);c:=swiftpress_manual.upload_context(r.submission_id);
 IF (c->>'next_file_sequence')::integer IS DISTINCT FROM r.file_sequence THEN RAISE EXCEPTION 'Upload slot replaced' USING ERRCODE='PT409'; END IF;
 u:=swiftpress_abandoned_drafts.issue_upload(r.submission_id,c,p_original_file_name,p_mime_type,p_size_bytes);
 INSERT INTO swiftpress_manual.intakes(attempt_id,submission_id,capability_id) VALUES((u->>'attempt_id')::uuid,r.submission_id,r.id);
 RETURN u;
END $f$;
CREATE FUNCTION public.register_managed_manual_link_file(p_capability_id uuid,p_token text,p_attempt_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;f uuid;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token,false);
 IF NOT EXISTS(SELECT 1 FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id AND capability_id=r.id AND submission_id=r.submission_id) THEN
  RAISE EXCEPTION 'Upload attempt scope differs' USING ERRCODE='42501'; END IF;
 f:=swiftpress_abandoned_drafts.register_upload(p_attempt_id);
 RETURN jsonb_build_object('protocol',1,'submission_id',r.submission_id,'file_id',f);
END $f$;
CREATE FUNCTION public.recover_managed_manual_link_upload(p_capability_id uuid,p_token text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;a uuid;f uuid;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token,false);
 SELECT w.attempt_id INTO a FROM swiftpress_manual.intakes i JOIN swiftpress_abandoned_drafts.writes w ON w.attempt_id=i.attempt_id
 WHERE i.capability_id=r.id AND w.submission_id=r.submission_id AND w.writer_phase='storage_accepted'
  AND w.registration_blocked_at IS NULL AND (w.logical_file_id IS NOT NULL OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots sl
   WHERE sl.submission_id=w.submission_id AND sl.file_sequence=w.logical_file_sequence AND sl.generation=w.slot_generation)) ORDER BY w.admitted_at,w.attempt_id LIMIT 1;
 IF a IS NOT NULL THEN f:=swiftpress_abandoned_drafts.register_upload(a); END IF;
 RETURN jsonb_build_object('protocol',1,'submission_id',r.submission_id,'file_id',f);
END $f$;
CREATE FUNCTION public.cancel_managed_manual_link_upload(p_capability_id uuid,p_token text,p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r swiftpress_manual.capabilities%ROWTYPE;
BEGIN r:=swiftpress_manual.link_scope(p_capability_id,p_token,false);
 IF NOT EXISTS(SELECT 1 FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id AND capability_id=r.id AND submission_id=r.submission_id) THEN
  RAISE EXCEPTION 'Upload attempt scope differs' USING ERRCODE='42501'; END IF;
 RETURN swiftpress_abandoned_drafts.cancel_upload(p_attempt_id);
END $f$;
REVOKE ALL ON FUNCTION public.issue_manual_upload_link(uuid,timestamptz),
 public.get_manual_link_upload_context(uuid,text),public.resolve_manual_upload_link(uuid,text),public.issue_manual_link_draft_upload(uuid,text,text,text,bigint),
 public.register_managed_manual_link_file(uuid,text,uuid),public.recover_managed_manual_link_upload(uuid,text),public.cancel_managed_manual_link_upload(uuid,text,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.issue_manual_upload_link(uuid,timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_manual_link_upload_context(uuid,text),public.resolve_manual_upload_link(uuid,text),public.issue_manual_link_draft_upload(uuid,text,text,text,bigint),
 public.register_managed_manual_link_file(uuid,text,uuid),public.recover_managed_manual_link_upload(uuid,text),public.cancel_managed_manual_link_upload(uuid,text,uuid) TO service_role;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE ALL ON TABLE swiftpress_manual.capabilities FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_manual FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $v$ BEGIN IF EXISTS((SELECT * FROM mr09_cap_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_cap_members))
 OR EXISTS(SELECT nspacl FROM mr09_cap_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') THEN
 RAISE EXCEPTION 'Manual capability authority restoration failed' USING ERRCODE='55000'; END IF; END $v$;
NOTIFY pgrst,'reload schema'; COMMIT;
