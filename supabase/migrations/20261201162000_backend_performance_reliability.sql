BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- Package 2: dependency order is after both Package 1 migrations. No existing
-- function body, owner, ACL, retention deadline, scheduler or control is changed.
CREATE TEMP TABLE backend2_metadata ON COMMIT DROP AS
 SELECT oid,to_jsonb(p) AS metadata FROM pg_proc p WHERE oid IN (
 'public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure,
 'public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure,
 'public.recover_stale_registered_customer_file_analyses(integer,integer)'::regprocedure,
 'swiftpress_file_retention.classify(text)'::regprocedure);
CREATE TEMP TABLE backend2_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)<>'eb12200cf0813b2f18726db76c2b7ce4'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure)<>'365d63b85f9965d8d4fd17b33be653d2'
 OR EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled)
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
 RAISE EXCEPTION 'Backend Package 2 predecessor or installation contract changed' USING ERRCODE='55000'; END IF;
END $guard$;

-- Measured bounded recovery selection: terminal history is excluded entirely.
CREATE INDEX backend_p2_processing_lease ON public.file_analyses(lease_expires_at,id)
 WHERE status='processing'::public.analysis_status AND worker_id IS NOT NULL;

-- Invoker wrapper: service already has both EXECUTEs. Preserve Registered-first
-- priority and all original parent/analysis SKIP LOCKED and lease checks.
CREATE FUNCTION public.claim_next_file_analysis_lane(
 p_worker_id text,p_engine_version text,p_workload_class text,p_lease_seconds integer,
 p_max_attempts integer,p_interactive_max_pages integer,p_interactive_max_bytes integer)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE claimed jsonb;
BEGIN
 claimed:=public.claim_next_registered_customer_file_analysis_lane(p_worker_id,p_engine_version,p_workload_class,
 p_lease_seconds,p_max_attempts,p_interactive_max_pages,p_interactive_max_bytes);
 IF claimed IS NOT NULL THEN RETURN jsonb_build_object('audience','registered','claim',claimed); END IF;
 claimed:=public.claim_next_guest_file_analysis_lane(p_worker_id,p_engine_version,p_workload_class,
 p_lease_seconds,p_max_attempts,p_interactive_max_pages,p_interactive_max_bytes);
 IF claimed IS NOT NULL THEN RETURN jsonb_build_object('audience','guest','claim',claimed); END IF;
 RETURN NULL;
END $f$;
REVOKE ALL ON FUNCTION public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer) TO service_role;

-- Availability delegates lifecycle decisions to Package 1. This read grants no
-- deletion authority, and callers still perform their original authorization.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_file_lifecycle_availability(p_file_ids uuid[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE fid uuid; f record; c jsonb; result jsonb:='[]'; state text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_file_ids IS NULL OR cardinality(p_file_ids)>25 OR array_position(p_file_ids,NULL) IS NOT NULL THEN
  RAISE EXCEPTION 'Invalid availability bound' USING ERRCODE='22023'; END IF;
 FOR fid IN SELECT DISTINCT unnest(p_file_ids) LOOP
  state:='unavailable';
  SELECT original_bucket,original_object_path,deleted_at INTO f FROM public.order_files WHERE id=fid;
  IF FOUND AND f.original_bucket='order-files' AND f.original_object_path IS NOT NULL THEN
   c:=swiftpress_file_retention.classify(f.original_object_path);
   state:=CASE
    WHEN c->>'classification' IN ('completed_due','expired_draft') THEN 'expired'
    WHEN c->>'classification' IN ('active_draft','protected_order','completed_retained') AND f.deleted_at IS NULL THEN 'available'
    ELSE 'unavailable' END;
   IF EXISTS(SELECT 1 FROM swiftpress_file_retention.objects o WHERE o.path=f.original_object_path
    AND o.state IN ('claimed','dispatched','review','operationally_absent')) THEN state:='unavailable'; END IF;
  END IF;
  result:=result||jsonb_build_array(jsonb_build_object('file_id',fid,'state',state));
 END LOOP;
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.get_file_lifecycle_availability(uuid[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_file_lifecycle_availability(uuid[]) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM backend2_metadata b JOIN pg_proc p USING(oid) WHERE to_jsonb(p) IS DISTINCT FROM b.metadata)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM backend2_members)
 UNION ALL (SELECT * FROM backend2_members EXCEPT SELECT * FROM pg_auth_members)) THEN
 RAISE EXCEPTION 'Backend Package 2 changed protected metadata or memberships' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
