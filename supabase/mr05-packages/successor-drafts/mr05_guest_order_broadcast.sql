-- UNVERSIONED MR05-GUEST-V1. Review/allocate only after authoritative lineage.
-- Install AFTER MR05-A/B and MR05 notification successor. Application first.
-- Disabled until the operator configures app.settings.swiftpress_guest_realtime_issuer.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $preflight$
BEGIN
 IF current_user <> 'postgres' OR to_regclass('public.guest_sessions') IS NULL
  OR to_regprocedure('public.authorize_guest_realtime_lease(uuid,text,uuid)') IS NOT NULL
  OR EXISTS(SELECT FROM pg_roles WHERE rolname IN ('swiftpress_guest_realtime','swiftpress_guest_sync_owner'))
  OR NOT EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.swiftpress_mr05_order_event()')
   AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
   AND proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND md5(replace(prosrc,E'\r\n',E'\n'))='16f4942f62e51a8cd9d289ef4075321c')
  OR NOT EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.swiftpress_mr05_emit(text,text,text)')
   AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
   AND proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND md5(replace(prosrc,E'\r\n',E'\n'))='995b467da0f824749df7bfd1dec2207e')
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR has_schema_privilege('swiftpress_mr05_broadcast_owner','public','CREATE')
  OR NOT EXISTS(SELECT FROM pg_policy WHERE polrelid='realtime.messages'::regclass
   AND polname='swiftpress_mr05_emitter_insert' AND polcmd='a' AND polpermissive
   AND md5(pg_get_expr(polwithcheck,polrelid))='bac23c42baee88afa872f329cef0092c'
   AND polroles=ARRAY['swiftpress_mr05_broadcast_owner'::regrole::oid])
  OR NOT EXISTS(SELECT FROM pg_class WHERE oid='realtime.messages'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION 'Guest Realtime lineage/role prerequisites unavailable' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.roleid
   WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
    AND r.rolname IN ('swiftpress_function_owner','swiftpress_mr05_broadcast_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner membership' USING ERRCODE='55000'; END IF;
END $preflight$;
CREATE ROLE swiftpress_guest_realtime NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE swiftpress_guest_sync_owner NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
-- Runtime role is NOT a member of anon/authenticated or any application owner.
GRANT swiftpress_guest_realtime TO authenticator WITH INHERIT FALSE, SET TRUE;
GRANT USAGE ON SCHEMA public,realtime TO swiftpress_guest_realtime;
GRANT SELECT ON realtime.messages TO swiftpress_guest_realtime;
GRANT EXECUTE ON FUNCTION realtime.topic() TO swiftpress_guest_realtime;
GRANT USAGE ON SCHEMA public TO swiftpress_guest_sync_owner;
GRANT SELECT(id,branch_id,status,sanitized_at,access_token_hash,submission_expires_at,fallback_expires_at)
 ON public.guest_sessions TO swiftpress_guest_sync_owner;
GRANT SELECT(id,branch_id,guest_session_id,customer_id,order_type,status,queue_lane,service_code)
 ON public.orders TO swiftpress_guest_sync_owner;
CREATE POLICY guest_sessions_guest_sync_read ON public.guest_sessions FOR SELECT TO swiftpress_guest_sync_owner USING(true);
CREATE POLICY orders_guest_sync_read ON public.orders FOR SELECT TO swiftpress_guest_sync_owner USING(true);

CREATE TEMP TABLE mr05_guest_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_roles r LEFT JOIN pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_function_owner','swiftpress_mr05_broadcast_owner','swiftpress_guest_sync_owner');
GRANT swiftpress_function_owner,swiftpress_mr05_broadcast_owner,swiftpress_guest_sync_owner
 TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_mr05_broadcast_owner,swiftpress_guest_sync_owner;

SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.authorize_guest_realtime_lease(p_session_id uuid,p_access_token text,p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $lease$
DECLARE s jsonb; o jsonb; v_binding text; v_issuer text;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN
  RAISE EXCEPTION 'Trusted server required' USING ERRCODE='42501'; END IF;
 -- Delegate all current ownership, classification and anchored-expiry authority.
 s:=public.validate_guest_access_token(p_session_id,p_access_token);
 o:=public.get_guest_order_tracking(p_session_id,p_access_token,p_order_id);
 IF o->>'order_id' IS DISTINCT FROM p_order_id::text THEN
  RAISE EXCEPTION 'Guest order unavailable' USING ERRCODE='P0002'; END IF;
 v_issuer:=nullif(current_setting('app.settings.swiftpress_guest_realtime_issuer',true),'');
 IF v_issuer IS NULL THEN RAISE EXCEPTION 'Guest Realtime inactive' USING ERRCODE='55000'; END IF;
 SELECT encode(sha256(convert_to(access_token_hash,'UTF8')),'hex') INTO v_binding
  FROM public.guest_sessions WHERE id=p_session_id AND sanitized_at IS NULL;
 RETURN jsonb_build_object('contract_version',1,'issuer',v_issuer,'session_id',p_session_id,
  'order_id',p_order_id,'session_binding',v_binding,
  'expires_at',CASE WHEN s->>'status'='anchored' THEN s->>'fallback_expires_at' ELSE s->>'submission_expires_at' END);
END $lease$;
REVOKE ALL ON FUNCTION public.authorize_guest_realtime_lease(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.authorize_guest_realtime_lease(uuid,text,uuid) TO service_role;
RESET ROLE;

SET LOCAL ROLE swiftpress_guest_sync_owner;
CREATE FUNCTION public.swiftpress_guest_can_subscribe(p_topic text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $subscribe$
DECLARE c jsonb; v_now numeric:=extract(epoch FROM clock_timestamp()); v_exp numeric; v_iat numeric; v_nbf numeric;
 v_issuer text:=nullif(current_setting('app.settings.swiftpress_guest_realtime_issuer',true),'');
BEGIN
 c:=nullif(current_setting('request.jwt.claims',true),'')::jsonb;
 IF jsonb_typeof(c) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
 IF EXISTS(SELECT FROM unnest(ARRAY['role','scope','iss','aud','sub','guest_order_id','guest_session_id','guest_session_binding']) k
  WHERE jsonb_typeof(c->k) IS DISTINCT FROM 'string') THEN RETURN false; END IF;
 IF NOT (c ?& ARRAY['role','scope','iss','aud','sub','guest_order_id','guest_session_id','guest_session_binding','iat','nbf','exp'])
  THEN RETURN false; END IF;
 IF c IS NULL OR v_issuer IS NULL OR c->>'role' IS DISTINCT FROM 'swiftpress_guest_realtime'
  OR c->>'scope' IS DISTINCT FROM 'guest_order_v1' OR c->>'iss' IS DISTINCT FROM v_issuer
  OR c->>'aud' IS DISTINCT FROM 'authenticated'
  OR p_topic IS DISTINCT FROM 'swiftpress:guest:order:'||(c->>'guest_order_id')
  OR c->>'guest_session_binding' !~ '^[0-9a-f]{64}$'
  OR c->>'guest_order_id' !~ '^[0-9a-f-]{36}$' OR c->>'guest_session_id' !~ '^[0-9a-f-]{36}$'
  OR c->>'sub' !~ '^[0-9a-f-]{36}$'
  OR jsonb_typeof(c->'iat') IS DISTINCT FROM 'number' OR jsonb_typeof(c->'exp') IS DISTINCT FROM 'number'
  OR jsonb_typeof(c->'nbf') IS DISTINCT FROM 'number' THEN RETURN false; END IF;
 v_exp:=(c->>'exp')::numeric;v_iat:=(c->>'iat')::numeric;v_nbf:=(c->>'nbf')::numeric;
 IF v_exp<=v_now OR v_iat>v_now OR v_nbf>v_now OR v_nbf<>v_iat OR v_exp-v_iat NOT BETWEEN 1 AND 60
  THEN RETURN false; END IF;
 RETURN EXISTS(SELECT FROM public.guest_sessions s JOIN public.orders o ON o.guest_session_id=s.id
  WHERE s.id=(c->>'guest_session_id')::uuid AND o.id=(c->>'guest_order_id')::uuid
   AND s.sanitized_at IS NULL AND s.status IN ('open','anchored')
   AND encode(sha256(convert_to(s.access_token_hash,'UTF8')),'hex')=c->>'guest_session_binding'
   AND v_exp<=extract(epoch FROM CASE WHEN s.status='anchored' THEN s.fallback_expires_at ELSE s.submission_expires_at END)
   AND o.branch_id=s.branch_id AND o.order_type='walk_in' AND o.customer_id IS NULL
   AND o.queue_lane='standard' AND o.service_code IN ('book_binding','bw_print','colored_print','photo_print')
   AND o.status IN ('pending','confirmed','processing','ready_for_claiming'));
EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN RETURN false;
END $subscribe$;
REVOKE ALL ON FUNCTION public.swiftpress_guest_can_subscribe(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_guest_can_subscribe(text) TO swiftpress_guest_realtime;
RESET ROLE;

-- Realtime's authorization probe supplies topic/extension, not private=true.
-- Private delivery is enforced by client config + realtime.send(...,true), not this row flag.
-- Exact row topic also prevents Data API reads of any other order's stored hints.
CREATE POLICY swiftpress_guest_receive ON realtime.messages FOR SELECT TO swiftpress_guest_realtime
 USING(extension='broadcast' AND topic=(SELECT realtime.topic()) AND public.swiftpress_guest_can_subscribe((SELECT realtime.topic())));
CREATE POLICY swiftpress_guest_receive_guard ON realtime.messages AS RESTRICTIVE FOR SELECT TO swiftpress_guest_realtime
 USING(extension='broadcast' AND topic=(SELECT realtime.topic()) AND public.swiftpress_guest_can_subscribe((SELECT realtime.topic())));
CREATE POLICY swiftpress_guest_no_publish ON realtime.messages AS RESTRICTIVE FOR INSERT TO swiftpress_guest_realtime WITH CHECK(false);
-- No INSERT privilege. Restrictive policy also protects against future permissive PUBLIC policies.
ALTER POLICY swiftpress_mr05_emitter_insert ON realtime.messages
  TO swiftpress_mr05_broadcast_owner
  WITH CHECK (
    private IS TRUE
    AND extension = 'broadcast'
    AND event = 'invalidate'
    AND jsonb_typeof(payload) = 'object'
    AND payload ?& ARRAY['id', 'feature', 'event_id']
    AND payload - 'id' - 'feature' - 'event_id' = '{}'::jsonb
    AND (payload->>'id') = id::text
    AND (payload->>'event_id') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND (
      (topic ~ '^swiftpress:branch:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' IN ('inventory', 'transfer', 'orders'))
      OR (topic = 'swiftpress:super'
        AND payload->>'feature' IN ('inventory', 'transfer', 'orders'))
      OR (topic ~ '^swiftpress:notification:(customer|staff):[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' = 'notifications')
      OR (topic ~ '^swiftpress:guest:order:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' = 'orders')
      OR (topic = 'swiftpress:configuration'
        AND payload->>'feature' = 'configuration')
    )
  );
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr05_order_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.status,OLD.queue_lane,OLD.branch_id)
      IS NOT DISTINCT FROM ROW(NEW.status,NEW.queue_lane,NEW.branch_id) THEN RETURN NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||NEW.branch_id,'orders',v_event);
  IF TG_OP='UPDATE' AND OLD.branch_id IS DISTINCT FROM NEW.branch_id THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||OLD.branch_id,'orders',v_event);
  END IF;
  IF NEW.customer_id IS NOT NULL THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:notification:customer:'||NEW.customer_id,'notifications',v_event);
  END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:super','orders',v_event);
  IF NEW.order_type='walk_in' AND NEW.customer_id IS NULL AND NEW.guest_session_id IS NOT NULL THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:guest:order:'||NEW.id,'orders',v_event);
  END IF;
  RETURN NEW;
END $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_mr05_broadcast_owner,swiftpress_guest_sync_owner;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr05_guest_memberships LOOP
  IF r.set_option IS NULL THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname); END IF;
 END LOOP;
END $restore$;
-- Fail the entire installation if PUBLIC/default grants or memberships confer application access.
DO $isolation$
BEGIN
 IF EXISTS(SELECT FROM pg_auth_members WHERE member='swiftpress_guest_realtime'::regrole)
  OR EXISTS(SELECT FROM pg_class t JOIN pg_namespace n ON n.oid=t.relnamespace WHERE n.nspname IN ('public','storage','auth')
   AND t.relkind IN ('r','p','v','m','f') AND (
    has_table_privilege('swiftpress_guest_realtime',t.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
    OR has_any_column_privilege('swiftpress_guest_realtime',t.oid,'SELECT,INSERT,UPDATE,REFERENCES')))
  OR EXISTS(SELECT FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('public','storage','auth')
   AND p.prosecdef AND p.oid<>'public.swiftpress_guest_can_subscribe(text)'::regprocedure
   AND has_function_privilege('swiftpress_guest_realtime',p.oid,'EXECUTE'))
  OR has_table_privilege('swiftpress_guest_realtime','realtime.messages','INSERT,UPDATE,DELETE,TRUNCATE')
  OR has_schema_privilege('swiftpress_guest_realtime','public','CREATE')
  OR NOT has_function_privilege('swiftpress_guest_realtime','realtime.topic()','EXECUTE') THEN
  RAISE EXCEPTION 'Guest Realtime role inherits unrelated application privileges; installation refused' USING ERRCODE='55000'; END IF;
END $isolation$;
NOTIFY pgrst,'reload schema';
COMMIT;
