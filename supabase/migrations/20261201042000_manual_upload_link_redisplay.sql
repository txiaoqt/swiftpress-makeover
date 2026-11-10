-- PROVISIONAL / UNAPPLIED. Application-server AES-GCM; no database encryption key.
-- Trusted service RPC only: verified Auth subject is supplied by the server, never the browser.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_redisplay_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_redisplay_schemas ON COMMIT DROP AS
 SELECT oid,nspacl FROM pg_namespace WHERE nspname IN ('public','swiftpress_manual','vault','extensions');
CREATE TEMP TABLE mr09_redisplay_functions ON COMMIT DROP AS
 SELECT oid,proowner,proacl,prosecdef,proconfig,prosrc FROM pg_proc WHERE oid IN (
 'public.issue_manual_upload_link(uuid,timestamptz)'::regprocedure,
 'public.claim_managed_draft_write(uuid,text)'::regprocedure,
 'public.start_managed_draft_storage_write(uuid,uuid)'::regprocedure,
 'swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure);
CREATE TEMP TABLE mr09_redisplay_relations ON COMMIT DROP AS
 SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class
 WHERE relnamespace IN ('public'::regnamespace,'swiftpress_manual'::regnamespace);
CREATE TEMP TABLE mr09_redisplay_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) state FROM pg_policy p;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regclass('swiftpress_manual.portal_writer_starts') IS NULL
  OR (SELECT count(*) FROM mr09_redisplay_functions)<>4
  OR EXISTS(SELECT 1 FROM mr09_redisplay_functions WHERE proowner<>'swiftpress_function_owner'::regrole OR NOT prosecdef)
  OR (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc
      WHERE oid='public.issue_manual_upload_link(uuid,timestamptz)'::regprocedure) IS DISTINCT FROM 'd41c93af28ca1c437b85175df732ccb1'
  OR (SELECT nspowner FROM pg_namespace WHERE nspname='swiftpress_manual') IS DISTINCT FROM 'swiftpress_function_owner'::regrole
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM mr09_redisplay_members WHERE roleid='swiftpress_function_owner'::regrole
    AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Manual redisplay predecessor or platform authority differs' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_manual.capabilities WHERE revoked_at IS NULL AND expires_at>clock_timestamp()) THEN
  RAISE EXCEPTION 'Existing live digest-only upload access must expire before redisplay installation' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
ALTER TABLE swiftpress_manual.capabilities ADD COLUMN encrypted_token text
 CHECK(encrypted_token IS NULL OR encrypted_token ~ '^v1\.[0-9a-f]{24}\.[0-9a-f]{128}\.[0-9a-f]{32}$');
-- FORCE RLS/owner-only policy and immutable identity trigger also cover ciphertext.
-- Old authenticated issuer cannot commit an unrecoverable credential. Its wire
-- signature and metadata remain unchanged; application uses the service RPC below.
CREATE OR REPLACE FUNCTION public.issue_manual_upload_link(p_submission_id uuid,p_expires_at timestamptz) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 RAISE EXCEPTION 'Trusted server upload issuance required' USING ERRCODE='55000';
END $f$;
CREATE FUNCTION public.manual_upload_link_envelope(p_submission_id uuid,p_actor_id uuid,p_create boolean,
 p_capability_id uuid,p_digest text,p_ciphertext text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='3s' AS $f$
DECLARE b uuid;s record;r swiftpress_manual.capabilities%ROWTYPE;c jsonb;g uuid;n timestamptz;
 saved_claims text:=current_setting('request.jwt.claims',true);saved_sub text:=current_setting('request.jwt.claim.sub',true);result jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 -- Delegation is service-only; actor comes from server-verified Auth getUser().
 -- Use canonical helpers/RLS rather than granting the service new table powers.
 -- No caller claims are trusted for role/branch: helpers re-read active profiles.
 IF p_actor_id IS NULL THEN RAISE EXCEPTION 'Manual staff authority required' USING ERRCODE='42501'; END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',p_actor_id,'role','authenticated')::text,true);
 PERFORM set_config('request.jwt.claim.sub',p_actor_id::text,true);
 b:=swiftpress_manual.staff_scope(p_submission_id);
 -- Submission-first ordering shared with Leave, intake closure and writer fence.
 SELECT status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Manual upload authority unavailable' USING ERRCODE='42501'; END IF;
 b:=swiftpress_manual.staff_scope(p_submission_id);
 IF s.status IS DISTINCT FROM 'draft' OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN
  PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
  PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);RETURN NULL; END IF;
 c:=swiftpress_manual.upload_context(p_submission_id);
 IF c->>'can_upload_more' IS DISTINCT FROM 'true' THEN
  PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
  PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);RETURN NULL; END IF;
 n:=clock_timestamp();
 SELECT * INTO r FROM swiftpress_manual.capabilities WHERE submission_id=p_submission_id
  AND revoked_at IS NULL AND expires_at>n;
 IF FOUND THEN
  IF r.branch_id IS DISTINCT FROM b OR r.file_sequence IS DISTINCT FROM (c->>'next_file_sequence')::integer
   OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots WHERE submission_id=r.submission_id
    AND file_sequence=r.file_sequence AND generation=r.generation) THEN
  PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
  PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);RETURN NULL; END IF;
  IF r.encrypted_token IS NULL THEN RAISE EXCEPTION 'Upload redisplay evidence unavailable' USING ERRCODE='55000'; END IF;
 ELSE
  IF p_create IS DISTINCT FROM true THEN
  PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
  PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);RETURN NULL; END IF;
  -- Only the trusted application may supply evidence. PostgreSQL cannot verify
  -- AES-GCM without the external key: that is the explicit server trust boundary.
  IF p_capability_id IS NULL OR p_digest IS NULL OR p_digest !~ '^[0-9a-f]{64}$'
   OR p_ciphertext IS NULL OR p_ciphertext !~ '^v1\.[0-9a-f]{24}\.[0-9a-f]{128}\.[0-9a-f]{32}$' THEN
   RAISE EXCEPTION 'Recoverable upload evidence required' USING ERRCODE='22023'; END IF;
  INSERT INTO swiftpress_abandoned_drafts.slots(submission_id,file_sequence)
   VALUES(p_submission_id,(c->>'next_file_sequence')::integer) ON CONFLICT DO NOTHING;
  SELECT generation INTO g FROM swiftpress_abandoned_drafts.slots
   WHERE submission_id=p_submission_id AND file_sequence=(c->>'next_file_sequence')::integer;
  UPDATE swiftpress_manual.capabilities SET revoked_at=n WHERE submission_id=p_submission_id AND revoked_at IS NULL;
  -- One transaction, one row: no active digest-only or pending-secret interval.
  n:=clock_timestamp();
  INSERT INTO swiftpress_manual.capabilities(id,submission_id,branch_id,file_sequence,generation,token_digest,encrypted_token,created_by,created_at,expires_at)
   VALUES(p_capability_id,p_submission_id,b,(c->>'next_file_sequence')::integer,g,decode(p_digest,'hex'),p_ciphertext,p_actor_id,n,n+interval '15 minutes')
   RETURNING * INTO r;
 END IF;
 n:=clock_timestamp();IF r.expires_at<=n THEN
  PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
  PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);RETURN NULL; END IF;
 result:=jsonb_build_object('capability_id',r.id,'submission_id',r.submission_id,'branch_id',r.branch_id,
  'generation',r.generation,'file_sequence',r.file_sequence,'ciphertext',r.encrypted_token,
  'digest',encode(r.token_digest,'hex'),'created_at',r.created_at,'expires_at',r.expires_at,'database_now',n);
 PERFORM set_config('request.jwt.claims',coalesce(saved_claims,''),true);
 PERFORM set_config('request.jwt.claim.sub',coalesce(saved_sub,''),true);
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.manual_upload_link_envelope(uuid,uuid,boolean,uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.manual_upload_link_envelope(uuid,uuid,boolean,uuid,text,text) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$
DECLARE failed_checks text[];added_memberships jsonb;removed_memberships jsonb;
BEGIN
 -- Exact membership preservation; no new role or bootstrap membership is created.
 -- Error DETAIL contains only fixed check names and role-catalog membership data;
 -- never print function bodies, policy expressions, keys, ciphertext or tokens.
 SELECT array_agg(check_name ORDER BY check_name) INTO failed_checks
 FROM (VALUES
  ('role_memberships',EXISTS((SELECT * FROM mr09_redisplay_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
   UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_redisplay_members))),
  ('function_metadata',EXISTS(SELECT 1 FROM mr09_redisplay_functions b JOIN pg_proc p USING(oid)
   WHERE (p.proowner,p.proacl,p.prosecdef,p.proconfig) IS DISTINCT FROM (b.proowner,b.proacl,b.prosecdef,b.proconfig))),
  ('function_source',EXISTS(SELECT 1 FROM mr09_redisplay_functions b JOIN pg_proc p USING(oid)
   WHERE p.oid<>'public.issue_manual_upload_link(uuid,timestamptz)'::regprocedure AND p.prosrc IS DISTINCT FROM b.prosrc)),
  ('temporary_schema_create',has_schema_privilege('swiftpress_function_owner','public','CREATE')),
  ('authenticated_envelope_execute',has_function_privilege('authenticated','public.manual_upload_link_envelope(uuid,uuid,boolean,uuid,text,text)','EXECUTE')),
  ('anon_envelope_execute',has_function_privilege('anon','public.manual_upload_link_envelope(uuid,uuid,boolean,uuid,text,text)','EXECUTE')),
  ('authenticated_capability_table_select',has_table_privilege('authenticated','swiftpress_manual.capabilities','SELECT')),
  ('authenticated_capability_column_select',has_any_column_privilege('authenticated','swiftpress_manual.capabilities','SELECT')),
  ('service_role_capability_column_select',has_any_column_privilege('service_role','swiftpress_manual.capabilities','SELECT')),
  ('relation_metadata',EXISTS(SELECT 1 FROM mr09_redisplay_relations b JOIN pg_class r USING(oid)
   WHERE (r.relowner,r.relacl,r.relrowsecurity,r.relforcerowsecurity) IS DISTINCT FROM (b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity))),
  ('policy_definitions',EXISTS(SELECT 1 FROM mr09_redisplay_policies b FULL JOIN pg_policy p USING(oid)
   WHERE b.state IS DISTINCT FROM to_jsonb(p)))
 ) AS checks(check_name,failed) WHERE failed;
 IF failed_checks IS NOT NULL THEN
  SELECT coalesce(jsonb_agg(jsonb_build_object('role',pg_get_userbyid(m.roleid),'member',pg_get_userbyid(m.member),
   'grantor',pg_get_userbyid(m.grantor),'admin',m.admin_option,'inherit',m.inherit_option,'set',m.set_option)
   ORDER BY m.roleid,m.member,m.grantor),'[]'::jsonb) INTO added_memberships
  FROM (SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   EXCEPT SELECT * FROM mr09_redisplay_members) m;
  SELECT coalesce(jsonb_agg(jsonb_build_object('role',pg_get_userbyid(m.roleid),'member',pg_get_userbyid(m.member),
   'grantor',pg_get_userbyid(m.grantor),'admin',m.admin_option,'inherit',m.inherit_option,'set',m.set_option)
   ORDER BY m.roleid,m.member,m.grantor),'[]'::jsonb) INTO removed_memberships
  FROM (SELECT * FROM mr09_redisplay_members
   EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members) m;
  RAISE EXCEPTION 'Manual redisplay authority restoration failed' USING ERRCODE='55000',
   DETAIL=jsonb_build_object('failed_checks',failed_checks,'added_memberships',added_memberships,
    'removed_memberships',removed_memberships)::text;
 END IF;
 IF EXISTS(SELECT 1 FROM mr09_redisplay_schemas b JOIN pg_namespace n USING(oid)
  WHERE n.nspacl IS DISTINCT FROM b.nspacl) THEN
  RAISE EXCEPTION 'Unexpected existing schema privilege change' USING ERRCODE='55000'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
