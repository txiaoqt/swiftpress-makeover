-- ISOLATED ONLY. No physical Storage operations. Explicit fixture approval
-- required; all data and temporary owner authority roll back.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable test opt-in required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(18);
CREATE TEMP TABLE cp237_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM cp237_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unexpected test membership baseline'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
-- The membership table above materializes this backend's temporary schema.
-- pg_temp is a lookup alias, not the catalog name accepted by GRANT ON SCHEMA.
-- CREATE is needed only for the restricted-owner test helper; all rolls back.
DO $fixture_temp_schema$
DECLARE v_schema name;
BEGIN
 SELECT nspname INTO STRICT v_schema FROM pg_catalog.pg_namespace
  WHERE oid=pg_catalog.pg_my_temp_schema();
 EXECUTE pg_catalog.format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',v_schema);
END $fixture_temp_schema$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp237_probe(p_action text,p_a text,p_b text DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF p_action='due' AND p_a IN ('00000000-0000-4000-8000-000000237201','00000000-0000-4000-8000-000000237202','00000000-0000-4000-8000-000000237203') THEN
  RETURN jsonb_build_object('due',swiftpress_abandoned_drafts.guest_due(p_a::uuid));
 ELSIF p_action='path' THEN RETURN jsonb_build_object('matches',public.cp03a_file_path_matches(p_a,p_b));
 END IF;
 RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Synthetic read probe required';
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp237_probe(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp237_probe(text,text,text) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000237001','CP237 isolated','Synthetic',true);
-- Retention fixtures are independent of current Guest admission hours.
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,
 '{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
 WHERE id='00000000-0000-4000-8000-000000237001';
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,created_at,submission_expires_at,terminated_at,termination_reason,sanitized_at)
 VALUES('00000000-0000-4000-8000-000000237011','00000000-0000-4000-8000-000000237001','synthetic-sanitized','terminated',now()-interval '48 hours',now()-interval '47 hours',now()-interval '26 hours','submission_timeout',now()-interval '25 hours'),
 ('00000000-0000-4000-8000-000000237012','00000000-0000-4000-8000-000000237001','synthetic-unsanitized','terminated',now()-interval '48 hours',now()-interval '47 hours',now()-interval '26 hours','submission_timeout',NULL);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash) VALUES('00000000-0000-4000-8000-000000237013','00000000-0000-4000-8000-000000237001','synthetic-recoverable');
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,expires_at)
 VALUES('00000000-0000-4000-8000-000000237101','00000000-0000-4000-8000-000000237001','00000000-0000-4000-8000-000000237011','bw_print','walk_in','draft',now()+interval '30 minutes'),
 ('00000000-0000-4000-8000-000000237102','00000000-0000-4000-8000-000000237001','00000000-0000-4000-8000-000000237012','bw_print','walk_in','draft',now()+interval '30 minutes'),
 ('00000000-0000-4000-8000-000000237103','00000000-0000-4000-8000-000000237001','00000000-0000-4000-8000-000000237013','bw_print','walk_in','draft',now()+interval '30 minutes');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 SELECT ('00000000-0000-4000-8000-00000023720'||n)::uuid,('00000000-0000-4000-8000-00000023710'||n)::uuid,
  1,'walk_in_temporary','synthetic.pdf','application/pdf','pdf',1,'order-files',
  'walk-in/00000000-0000-4000-8000-00000023701'||n||'/00000000-0000-4000-8000-00000023710'||n||'/1'
 FROM generate_series(1,3) n;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
-- 1-6: precise timestamps, not elapsed-time inference of physical finality.
SELECT is((pg_temp.cp237_probe('due','00000000-0000-4000-8000-000000237201')->>'due')::timestamptz,now()-interval '1 hour','Guest deadline is sanitized_at plus 24 hours');
SET LOCAL ROLE service_role;
SELECT public.coordinate_abandoned_draft_cleanup(10,10);
RESET ROLE;
SELECT is((SELECT sanitized_at FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000237011'),now()-interval '25 hours','disabled coordination never resets sanitization clock');
SELECT is((pg_temp.cp237_probe('due','00000000-0000-4000-8000-000000237202')->>'due')::timestamptz,NULL::timestamptz,'termination without sanitization is insufficient');
SELECT is((pg_temp.cp237_probe('due','00000000-0000-4000-8000-000000237203')->>'due')::timestamptz,NULL::timestamptz,'recoverable session is protected');
UPDATE public.order_files SET retention_delete_at=now()+interval '2 hours' WHERE id='00000000-0000-4000-8000-000000237201';
SELECT is((pg_temp.cp237_probe('due','00000000-0000-4000-8000-000000237201')->>'due')::timestamptz,now()+interval '2 hours','later existing retention deadline wins');
UPDATE public.order_files SET retention_delete_at=now()-interval '2 hours' WHERE id='00000000-0000-4000-8000-000000237201';
SELECT is((pg_temp.cp237_probe('due','00000000-0000-4000-8000-000000237201')->>'due')::timestamptz,now()-interval '1 hour','earlier deadline cannot shorten Guest retention');
-- 7-12: exact legacy boundary plus immutable nonce, never prefix-only authority.
SELECT is((pg_temp.cp237_probe('path','registered/a/b/1','registered/a/b/1')->>'matches')::boolean,true,'legacy identity retained');
SELECT is((pg_temp.cp237_probe('path','registered/a/b/1/00000000-0000-4000-8000-000000237301','registered/a/b/1')->>'matches')::boolean,true,'original attempt suffix recognized');
SELECT is((pg_temp.cp237_probe('path','registered/a/foreign/1/00000000-0000-4000-8000-000000237301','registered/a/b/1')->>'matches')::boolean,false,'foreign submission rejected');
SELECT is((pg_temp.cp237_probe('path','validation-previews/registered/a/b/00000000-0000-4000-8000-000000237301.pdf','validation-previews/registered/a/b.pdf')->>'matches')::boolean,true,'preview attempt suffix recognized');
SELECT is((pg_temp.cp237_probe('path','validation-previews/registered/foreign/b/00000000-0000-4000-8000-000000237301.pdf','validation-previews/registered/a/b.pdf')->>'matches')::boolean,false,'foreign preview rejected');
SELECT is((pg_temp.cp237_probe('path','registered/a/b/1/00000000-0000-4000-8000-000000237301/extra','registered/a/b/1')->>'matches')::boolean,false,'extra path segment rejected');
-- 13-18: authorization, default denial, indexes and application contract.
SELECT ok(NOT has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE'),'service private-table access remains denied');
SET LOCAL ROLE service_role;
SELECT is(public.enqueue_abandoned_draft_file_cleanup('00000000-0000-4000-8000-000000237201'),false,'past retention is not deletion authority');
RESET ROLE;
SELECT is((SELECT count(*) FROM pg_indexes WHERE indexname IN ('cp03a_guest_open_deadlines','cp03a_guest_anchored_deadlines')),2::bigint,'both Guest deadline probes have dedicated indexes');
SELECT is((SELECT count(*) FROM ((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp237_members)
 UNION ALL (SELECT * FROM cp237_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)) d),0::bigint,'temporary probe membership restored');
SELECT is((SELECT count(*) FROM pg_policy WHERE polrelid='storage.objects'::regclass AND polname IN ('cp03a_no_browser_attempt_insert','cp03a_no_browser_attempt_update') AND NOT polpermissive),2::bigint,'browser writes have restrictive namespace fences');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'public application table count preserved');
SELECT * FROM finish();
ROLLBACK;
