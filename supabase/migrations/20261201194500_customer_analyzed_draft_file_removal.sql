-- CR-08 only. Permit logical retirement of a completed AFA document from an editable draft.
-- Never erase Storage bytes, reuse Storage identity, or permit completed/payment-locked orders.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
SET LOCAL search_path=pg_catalog;
DO $guard$
BEGIN
  IF current_user <> 'postgres'
     OR md5(pg_get_functiondef('public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure)) <> '6746f0fe225de2e86a11df1f2e7d67d6'
     OR md5(pg_get_functiondef('public.guard_private_photo_removal_update()'::regprocedure)) <> '2a4d283fcec551626726b5551ffb041a'
     OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.guard_private_photo_removal_update()'::regprocedure) <> 'swiftpress_file_removal_owner'
     OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)'::regprocedure) <> 'swiftpress_file_removal_owner'
     OR EXISTS (SELECT 1 FROM pg_roles WHERE rolname='swiftpress_file_removal_owner' AND (rolcanlogin OR rolsuper OR rolbypassrls))
  THEN RAISE EXCEPTION 'CR08 predecessor drift: stop and review before applying' USING ERRCODE='55000';
  END IF;
END $guard$;

-- The removal role gets only the columns necessary to invalidate document quotations.
GRANT UPDATE(total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,uses_provisional_configuration)
  ON public.order_submissions TO swiftpress_file_removal_owner;
GRANT SELECT(status) ON public.file_analyses TO swiftpress_file_removal_owner;
GRANT DELETE ON public.submission_finishing_items TO swiftpress_file_removal_owner;
GRANT DELETE ON public.submission_cost_items TO swiftpress_file_removal_owner;

CREATE POLICY submission_cost_file_removal_document_invalidation
  ON public.submission_cost_items FOR DELETE TO swiftpress_file_removal_owner
  USING (service_code IN ('bw_print','colored_print','book_binding')
    AND EXISTS (SELECT 1 FROM public.order_submissions s
      WHERE s.id=submission_cost_items.submission_id
        AND s.service_code=submission_cost_items.service_code
        AND s.status='draft' AND s.configuration_locked_at IS NULL
        AND s.expires_at>clock_timestamp() AND s.branch_locked_at IS NOT NULL
        AND s.order_type IN ('registered','walk_in')
        AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
        AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)));

CREATE POLICY submission_finishing_file_removal_document_invalidation
  ON public.submission_finishing_items FOR DELETE TO swiftpress_file_removal_owner
  USING (EXISTS (SELECT 1 FROM public.order_submissions s
    WHERE s.id=submission_finishing_items.submission_id
      AND s.service_code IN ('bw_print','colored_print','book_binding')
      AND s.status='draft' AND s.configuration_locked_at IS NULL
      AND s.expires_at>clock_timestamp() AND s.branch_locked_at IS NOT NULL
      AND s.order_type IN ('registered','walk_in')
      AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)));

-- Completed-analysis retirement has a DISTINCT reason, so existing pending
-- Storage cleanup barriers never treat it as an unfinished pre-analysis removal.
ALTER POLICY order_files_file_removal_update ON public.order_files TO swiftpress_file_removal_owner
  -- FOR UPDATE must be able to lock a previously retired analyzed file so
  -- the protected wrapper can return its exact idempotent logical_removed receipt.
  -- Access stays confined to the dedicated non-login removal owner.
  USING (order_id IS NULL AND (deleted_at IS NULL
      OR deletion_reason IN ('customer_removed_before_proceed','customer_removed_after_analysis'))
    AND EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id))
  WITH CHECK (order_id IS NULL AND deleted_at IS NOT NULL
    AND deletion_reason IN ('customer_removed_before_proceed','customer_removed_after_analysis')
    AND retention_delete_at IS NULL
    AND EXISTS (SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id));

-- Transaction-scoped role switch for the narrowly delegated function ownership.
GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_file_removal_owner;

CREATE OR REPLACE FUNCTION public.guard_private_photo_removal_update()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $function$
BEGIN
  IF current_user='swiftpress_file_removal_owner' AND
    (NEW.photo_option_id,NEW.photo_material,NEW.quantity,NEW.total_pages,NEW.subtotal_amount,NEW.finishing_amount,NEW.addon_amount,NEW.total_amount,NEW.calculation_snapshot,NEW.uses_provisional_configuration)
    IS DISTINCT FROM
    (OLD.photo_option_id,OLD.photo_material,OLD.quantity,OLD.total_pages,OLD.subtotal_amount,OLD.finishing_amount,OLD.addon_amount,OLD.total_amount,OLD.calculation_snapshot,OLD.uses_provisional_configuration)
  THEN
    IF OLD.service_code IN ('bw_print','colored_print','book_binding') THEN
      IF OLD.status<>'draft' OR OLD.configuration_locked_at IS NOT NULL OR OLD.expires_at<=clock_timestamp()
        OR NEW.photo_option_id IS DISTINCT FROM OLD.photo_option_id
        OR NEW.photo_material IS DISTINCT FROM OLD.photo_material OR NEW.quantity IS DISTINCT FROM OLD.quantity
        OR NEW.total_pages IS NOT NULL OR NEW.subtotal_amount<>0 OR NEW.finishing_amount<>0
        OR NEW.addon_amount<>0 OR NEW.total_amount<>0 OR NEW.calculation_snapshot<>'{}'::jsonb
        OR NEW.uses_provisional_configuration
        OR to_jsonb(NEW)-ARRAY['total_pages','subtotal_amount','finishing_amount','addon_amount','total_amount','calculation_snapshot','uses_provisional_configuration','updated_at']
          IS DISTINCT FROM to_jsonb(OLD)-ARRAY['total_pages','subtotal_amount','finishing_amount','addon_amount','total_amount','calculation_snapshot','uses_provisional_configuration','updated_at']
      THEN RAISE EXCEPTION 'Private document invalidation only' USING ERRCODE='42501'; END IF;
    ELSIF OLD.service_code='photo_print' THEN
      IF OLD.status<>'draft' OR OLD.configuration_locked_at IS NOT NULL OR OLD.expires_at<=clock_timestamp()
        OR NEW.photo_option_id IS NOT NULL OR NEW.photo_material IS NOT NULL OR NEW.quantity<>1
        OR NEW.total_pages IS NOT NULL OR NEW.subtotal_amount<>0 OR NEW.finishing_amount<>0
        OR NEW.addon_amount<>0 OR NEW.total_amount<>0 OR NEW.calculation_snapshot<>'{}'::jsonb
        OR NEW.uses_provisional_configuration
      THEN RAISE EXCEPTION 'Private Photo invalidation only' USING ERRCODE='42501'; END IF;
    ELSE RAISE EXCEPTION 'Private removal invalidation unavailable for this service' USING ERRCODE='42501';
    END IF;
  END IF;
  RETURN NEW;
END $function$;

-- Never exposed to browsers. Only the wrapper's SECURITY DEFINER identity
-- can reach this service-role-authenticated transaction.
CREATE FUNCTION public.prepare_customer_analyzed_file_removal_core(
  p_actor text,p_customer_id uuid,p_session_id uuid,p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $function$
DECLARE s record; f record; c jsonb; expected_path text; expected_scope text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted file-removal boundary required' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL OR p_file_id IS NULL OR p_actor NOT IN ('registered','guest') THEN
    RAISE EXCEPTION 'Invalid removal request' USING ERRCODE='22023';
  END IF;
  IF p_actor='guest' THEN
    c:=public.validate_guest_access_token(p_session_id,p_access_token);
  ELSIF p_customer_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer' USING ERRCODE='22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:file-analysis:file:'||p_file_id::text,0));
  SELECT x.id,x.service_code INTO s FROM public.order_submissions x
    WHERE x.id=p_submission_id AND x.status='draft' AND x.configuration_locked_at IS NULL
      AND x.expires_at>clock_timestamp() AND x.branch_locked_at IS NOT NULL
      AND x.service_code IN ('bw_print','colored_print','book_binding')
      AND ((p_actor='registered' AND x.order_type='registered'
            AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL)
        OR (p_actor='guest' AND x.order_type='walk_in' AND x.customer_id IS NULL
            AND x.guest_session_id=p_session_id AND x.branch_id=(c->>'branch_id')::uuid))
      AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
      AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=x.id)
    FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','protected'); END IF;
  SELECT id,file_sequence,order_id,original_bucket,original_object_path,storage_scope,
    cleanup_claimed_at,cleanup_claim_id,deleted_at,deletion_reason
  INTO f FROM public.order_files WHERE id=p_file_id AND submission_id=s.id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','already_removed'); END IF;
  IF f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_after_analysis' THEN
    RETURN jsonb_build_object('protocol',2,'status','logical_removed',
      'logical_removed',true,'file_id',f.id,'submission_id',s.id,
      'cleanup_pending',true,'physical_deleted',false);
  END IF;
  expected_path:=format('%s/%s/%s/%s',
    CASE WHEN p_actor='guest' THEN 'walk-in' ELSE 'registered' END,
    CASE WHEN p_actor='guest' THEN p_session_id ELSE p_customer_id END,s.id,f.file_sequence);
  IF public.cp03a_file_path_matches(f.original_object_path,expected_path) THEN
    expected_path:=f.original_object_path;
  END IF;
  expected_scope:=CASE WHEN p_actor='guest' THEN 'walk_in_temporary' ELSE 'registered' END;
  IF f.deleted_at IS NOT NULL OR f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL
    OR f.cleanup_claim_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files'
    OR f.original_object_path IS DISTINCT FROM expected_path OR f.storage_scope::text<>expected_scope
    OR (cardinality(string_to_array(f.original_object_path,'/'))=5
        AND public.has_unresolved_draft_writes(s.id,f.id))
    OR NOT EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id AND a.status='completed')
    OR EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id AND a.status<>'completed')
    OR EXISTS (SELECT 1 FROM public.submission_cost_items i WHERE i.submission_id=s.id AND i.service_code<>s.service_code)
  THEN RETURN jsonb_build_object('status','protected'); END IF;

  -- All quotation lines, including those for other still-active files, become
  -- non-authoritative. Their prices must be regenerated by the existing Save action.
  DELETE FROM public.submission_cost_items WHERE submission_id=s.id AND service_code=s.service_code;
  DELETE FROM public.submission_finishing_items WHERE submission_id=s.id;
  UPDATE public.order_submissions SET total_pages=NULL,subtotal_amount=0,finishing_amount=0,
    addon_amount=0,total_amount=0,calculation_snapshot='{}'::jsonb,
    uses_provisional_configuration=false WHERE id=s.id;
  UPDATE public.order_files SET deleted_at=clock_timestamp(),
    deletion_reason='customer_removed_after_analysis',retention_delete_at=NULL WHERE id=f.id;
  RETURN jsonb_build_object('protocol',2,'status','logical_removed','logical_removed',true,
    'file_id',f.id,'submission_id',s.id,'cleanup_pending',true,'physical_deleted',false);
END $function$;

CREATE FUNCTION public.prepare_registered_customer_analyzed_file_removal(
  p_customer_id uuid,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $wrapper$
 SELECT public.prepare_customer_analyzed_file_removal_core(
  'registered',$1,NULL,NULL,$2,$3);
$wrapper$;
CREATE FUNCTION public.prepare_guest_analyzed_file_removal(
  p_session_id uuid,p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $wrapper$
 SELECT public.prepare_customer_analyzed_file_removal_core(
  'guest',NULL,$1,$2,$3,$4);
$wrapper$;
REVOKE ALL ON FUNCTION public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.prepare_guest_analyzed_file_removal(uuid,text,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.prepare_registered_customer_analyzed_file_removal(uuid,uuid,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.prepare_guest_analyzed_file_removal(uuid,text,uuid,uuid) TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;
COMMIT;
