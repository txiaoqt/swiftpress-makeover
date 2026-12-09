-- Save document preferences independently of file validation and analysis.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE pending_preferences_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_customer_configuration_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer authority'; END IF; END $g$;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_function_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer authority'; END IF; END $g$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE POLICY order_submissions_pending_preferences_select ON public.order_submissions FOR SELECT TO swiftpress_customer_configuration_owner USING (status='draft' AND configuration_locked_at IS NULL AND service_code IN ('bw_print','colored_print','book_binding') AND
 ((customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND order_type='registered' AND guest_session_id IS NULL)
 OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())
 OR public.swiftpress_manual_actor_for(id,branch_id)));
CREATE POLICY order_submissions_pending_preferences_update ON public.order_submissions FOR UPDATE TO swiftpress_customer_configuration_owner USING (status='draft' AND configuration_locked_at IS NULL AND service_code IN ('bw_print','colored_print','book_binding') AND
 ((customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND order_type='registered' AND guest_session_id IS NULL)
 OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())
 OR public.swiftpress_manual_actor_for(id,branch_id))) WITH CHECK (status='draft' AND configuration_locked_at IS NULL AND service_code IN ('bw_print','colored_print','book_binding') AND
 ((customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND order_type='registered' AND guest_session_id IS NULL)
 OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())
 OR public.swiftpress_manual_actor_for(id,branch_id)));
CREATE POLICY finishing_pending_preferences_owner ON public.submission_finishing_items FOR ALL TO swiftpress_customer_configuration_owner
 USING (EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code IN ('bw_print','colored_print') AND s.status='draft' AND s.configuration_locked_at IS NULL AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL AND s.expires_at>clock_timestamp()))
 WITH CHECK (EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.service_code IN ('bw_print','colored_print') AND s.status='draft' AND s.configuration_locked_at IS NULL AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL AND s.expires_at>clock_timestamp()));
SET LOCAL ROLE swiftpress_customer_configuration_owner;
CREATE FUNCTION public.document_pending_preferences_engine(p_submission_id uuid,p_branch_id uuid,p_session_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s record; current_preferences jsonb; finishing text; finishing_quantity integer; revision text; result jsonb; k text; copies integer; title_lines smallint; names smallint;
BEGIN
 IF p_preferences IS NULL THEN
  SELECT id,branch_id,customer_id,guest_session_id,service_code,order_type,status,configuration_locked_at,expires_at,paper_size,quantity,colored_paper_stock,book_title_line_count,book_name_count INTO s FROM public.order_submissions WHERE id=p_submission_id;
 ELSE
  SELECT id,branch_id,customer_id,guest_session_id,service_code,order_type,status,configuration_locked_at,expires_at,paper_size,quantity,colored_paper_stock,book_title_line_count,book_name_count INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 END IF;
 IF s.id IS NULL OR s.service_code NOT IN ('bw_print','colored_print','book_binding') OR s.status<>'draft' OR s.configuration_locked_at IS NOT NULL THEN RAISE EXCEPTION 'Editable document draft required' USING ERRCODE='P0002'; END IF;
 IF p_branch_id IS NULL THEN
  IF p_session_id IS NOT NULL OR public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer'::public.user_role OR s.customer_id IS DISTINCT FROM public.current_profile_id() OR s.order_type<>'registered' OR s.guest_session_id IS NOT NULL THEN RAISE EXCEPTION 'Customer draft authority required' USING ERRCODE='42501'; END IF;
 ELSIF s.branch_id IS DISTINCT FROM p_branch_id OR s.customer_id IS NOT NULL OR s.order_type<>'walk_in' OR
  (p_session_id IS NOT NULL AND (s.guest_session_id IS DISTINCT FROM p_session_id OR s.expires_at IS NULL OR s.expires_at<=clock_timestamp())) OR
  (p_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(s.id,p_branch_id)) THEN RAISE EXCEPTION 'Draft authority required' USING ERRCODE='42501'; END IF;
 current_preferences:=jsonb_strip_nulls(jsonb_build_object('paperSize',s.paper_size,'copies',s.quantity::text));
 IF s.service_code='book_binding' THEN
  current_preferences:=current_preferences||jsonb_build_object('titleLines',coalesce(s.book_title_line_count,0)::text,'names',coalesce(s.book_name_count,0)::text);
 ELSE
  SELECT i.finishing_code,i.quantity INTO finishing,finishing_quantity FROM public.submission_finishing_items i WHERE i.submission_id=s.id ORDER BY i.id LIMIT 1;
  IF finishing='lamination' THEN finishing:='none';finishing_quantity:=1;END IF;
  current_preferences:=current_preferences||jsonb_build_object('finishingCode',coalesce(finishing,'none'),'finishingQuantity',CASE WHEN finishing IN ('none','staple') OR finishing IS NULL THEN '1' ELSE finishing_quantity::text END);
  IF s.service_code='colored_print' THEN current_preferences:=current_preferences||jsonb_build_object('paperStock',s.colored_paper_stock); END IF;
 END IF;
 revision:=md5(jsonb_build_object('branch',s.branch_id,'preferences',current_preferences)::text);
 IF p_preferences IS NOT NULL THEN
  IF p_expected_revision IS DISTINCT FROM revision THEN RAISE EXCEPTION 'Document preferences changed concurrently' USING ERRCODE='PT409'; END IF;
  IF jsonb_typeof(p_preferences) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Invalid document preferences' USING ERRCODE='22023'; END IF;
  FOR k IN SELECT jsonb_object_keys(p_preferences) LOOP
   IF NOT (k=ANY(CASE s.service_code WHEN 'book_binding' THEN ARRAY['paperSize','copies','titleLines','names'] WHEN 'colored_print' THEN ARRAY['paperSize','paperStock','copies','finishingCode','finishingQuantity'] ELSE ARRAY['paperSize','copies','finishingCode','finishingQuantity'] END)) THEN RAISE EXCEPTION 'Invalid preference field' USING ERRCODE='22023'; END IF;
  END LOOP;
  IF jsonb_typeof(p_preferences->'paperSize') IS DISTINCT FROM 'string' OR (p_preferences->>'paperSize') NOT IN ('short','a4','long','a5') OR ((p_preferences->>'paperSize')='a5' AND s.service_code<>'colored_print') OR
    jsonb_typeof(p_preferences->'copies') IS DISTINCT FROM 'string' OR (p_preferences->>'copies')!~'^[1-9][0-9]{0,9}$' THEN RAISE EXCEPTION 'Invalid paper size or copies' USING ERRCODE='22023'; END IF;
  copies:=(p_preferences->>'copies')::integer;
  IF s.service_code='colored_print' THEN
   IF NOT (p_preferences ? 'paperStock') OR (p_preferences->'paperStock'<>'null'::jsonb AND (jsonb_typeof(p_preferences->'paperStock')<>'string' OR (p_preferences->>'paperStock') NOT IN ('c2s_glossy_120','c2s_glossy_150','c2s_matte_150'))) OR
    ((p_preferences->>'paperStock') IS NULL AND (p_preferences->>'paperSize')='a5') OR ((p_preferences->>'paperStock') IS NOT NULL AND (p_preferences->>'paperSize') NOT IN ('a4','a5')) THEN RAISE EXCEPTION 'Invalid paper stock and size' USING ERRCODE='22023'; END IF;
  END IF;
  IF s.service_code='book_binding' THEN
   IF jsonb_typeof(p_preferences->'titleLines') IS DISTINCT FROM 'string' OR (p_preferences->>'titleLines')!~'^(0|[1-9][0-9]{0,4})$' OR jsonb_typeof(p_preferences->'names') IS DISTINCT FROM 'string' OR (p_preferences->>'names')!~'^(0|[1-9][0-9]{0,4})$' THEN RAISE EXCEPTION 'Invalid cover counts' USING ERRCODE='22023'; END IF;
   title_lines:=(p_preferences->>'titleLines')::smallint; names:=(p_preferences->>'names')::smallint;
  ELSE
   finishing:=p_preferences->>'finishingCode';
   IF jsonb_typeof(p_preferences->'finishingCode') IS DISTINCT FROM 'string' OR finishing NOT IN ('none','staple','folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') OR jsonb_typeof(p_preferences->'finishingQuantity') IS DISTINCT FROM 'string' OR (p_preferences->>'finishingQuantity')!~'^[1-9][0-9]{0,9}$' THEN RAISE EXCEPTION 'Invalid finishing selection' USING ERRCODE='22023'; END IF;
   finishing_quantity:=(p_preferences->>'finishingQuantity')::integer;
   PERFORM public.swiftpress_validate_finishing_selection(s.id,finishing,CASE WHEN finishing IN ('none','staple') THEN NULL ELSE finishing_quantity END);
  END IF;
  IF p_preferences IS DISTINCT FROM current_preferences THEN
   UPDATE public.order_submissions SET paper_size=(p_preferences->>'paperSize')::public.paper_size,quantity=copies,
    colored_paper_stock=CASE WHEN s.service_code='colored_print' THEN (p_preferences->>'paperStock')::public.colored_paper_stock ELSE s.colored_paper_stock END,
    book_title_line_count=CASE WHEN s.service_code='book_binding' THEN title_lines ELSE s.book_title_line_count END,
    book_name_count=CASE WHEN s.service_code='book_binding' THEN names ELSE s.book_name_count END WHERE id=s.id;
   IF s.service_code<>'book_binding' THEN
    DELETE FROM public.submission_finishing_items WHERE submission_id=s.id;
    IF finishing<>'none' THEN INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) VALUES(s.id,finishing,CASE WHEN finishing='staple' THEN copies ELSE finishing_quantity END); END IF;
   END IF;
  END IF;
  RETURN public.document_pending_preferences_engine(s.id,p_branch_id,p_session_id);
 END IF;
 result:=jsonb_build_object('submission_id',s.id,'branch_id',s.branch_id,'service_code',s.service_code,'preferences',current_preferences,'revision',revision,'finishing_availability',CASE WHEN s.service_code='book_binding' THEN NULL ELSE public.swiftpress_finishing_availability(s.id) END);
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION public.document_pending_preferences_engine(uuid,uuid,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.document_pending_preferences_engine(uuid,uuid,uuid,jsonb,text) TO swiftpress_function_owner;
CREATE FUNCTION public.registered_document_preferences(p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ SELECT public.document_pending_preferences_engine(p_submission_id,NULL,NULL,p_preferences,p_expected_revision); $f$;
REVOKE ALL ON FUNCTION public.registered_document_preferences(uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.registered_document_preferences(uuid,jsonb,text) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.guest_document_preferences(p_session_id uuid,p_access_token text,p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE g jsonb; BEGIN g:=public.validate_guest_access_token(p_session_id,p_access_token); RETURN public.document_pending_preferences_engine(p_submission_id,(g->>'branch_id')::uuid,p_session_id,p_preferences,p_expected_revision); END $f$;
REVOKE ALL ON FUNCTION public.guest_document_preferences(uuid,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.guest_document_preferences(uuid,text,uuid,jsonb,text) TO service_role;
CREATE FUNCTION public.manual_document_preferences(p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE b uuid; BEGIN b:=swiftpress_manual.staff_scope(p_submission_id); IF EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN RAISE EXCEPTION 'Manual terminal draft unavailable' USING ERRCODE='55000'; END IF; RETURN public.document_pending_preferences_engine(p_submission_id,b,NULL,p_preferences,p_expected_revision); END $f$;
REVOKE ALL ON FUNCTION public.manual_document_preferences(uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.manual_document_preferences(uuid,jsonb,text) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $g$ BEGIN IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM pending_preferences_members) UNION ALL (SELECT * FROM pending_preferences_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Installer memberships changed'; END IF; END $g$;
NOTIFY pgrst,'reload schema';
COMMIT;
