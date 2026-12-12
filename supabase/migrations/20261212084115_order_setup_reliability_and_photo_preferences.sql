-- Photo preference persistence is independent of file readiness. Pricing/locking is unchanged.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE photo_preferences_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_customer_configuration_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer authority'; END IF; END $g$;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_function_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer authority'; END IF; END $g$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
-- Narrow Registered/Guest pre-upload UPDATE; existing role/ownership and unlocked-draft boundary.
CREATE POLICY order_submissions_photo_pending_preferences_update ON public.order_submissions FOR UPDATE TO swiftpress_customer_configuration_owner
USING (service_code='photo_print' AND status='draft' AND configuration_locked_at IS NULL AND ((customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND order_type='registered' AND guest_session_id IS NULL) OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())))
WITH CHECK (service_code='photo_print' AND status='draft' AND configuration_locked_at IS NULL AND ((customer_id=public.current_profile_id() AND public.current_user_role()='customer' AND order_type='registered' AND guest_session_id IS NULL) OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())));
SET LOCAL ROLE swiftpress_customer_configuration_owner;
RESET ROLE;
DO $g$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE proname='set_registered_customer_photo_print_configuration' AND pronamespace='public'::regnamespace)<>'8ec9e4c4641697bc90b37eb060e1a906' THEN RAISE EXCEPTION 'Photo preference predecessor differs: set_registered_customer_photo_print_configuration'; END IF; END $g$;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
CREATE FUNCTION public.set_registered_photo_preferences_core(p_submission_id uuid, p_mode text, p_option_code text, p_material photo_material, p_quantity integer, p_add_ons jsonb, p_name_to_display text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_option public.photo_print_options%ROWTYPE; v_add_on text; v_add_on_count integer; v_distinct_count integer;
BEGIN
  IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration requires an active Registered Customer profile' USING ERRCODE = '42501';
  END IF;
  IF p_mode NOT IN ('package', 'loose_print') OR p_quantity IS NULL OR p_quantity < 1
     OR p_add_ons IS NULL OR pg_catalog.jsonb_typeof(p_add_ons) <> 'array' THEN
    RAISE EXCEPTION 'SwiftPress Photo configuration is invalid' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_option FROM public.photo_print_options
  WHERE code = p_option_code AND category::text = p_mode AND is_active AND is_orderable;
  IF NOT FOUND THEN RAISE EXCEPTION 'The selected Photo Print option is unavailable' USING ERRCODE = '22023'; END IF;

  SELECT pg_catalog.count(*), pg_catalog.count(DISTINCT value)
  INTO v_add_on_count, v_distinct_count FROM pg_catalog.jsonb_array_elements_text(p_add_ons);
  IF v_add_on_count <> v_distinct_count OR EXISTS (
    SELECT 1 FROM pg_catalog.jsonb_array_elements_text(p_add_ons) AS selected(value)
    WHERE selected.value NOT IN ('with_name', 'formal_attire', 'toga')) THEN
    RAISE EXCEPTION 'Photo Package add-on selection is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_add_ons ? 'formal_attire' AND p_add_ons ? 'toga' THEN
    RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE = '22023';
  END IF;
  IF p_mode = 'package' THEN
    IF p_material IS NOT NULL OR v_option.default_material <> 'matte' THEN
      RAISE EXCEPTION 'Photo Packages use Matte Photo Paper' USING ERRCODE = '22023';
    END IF;
    FOR v_add_on IN SELECT value FROM pg_catalog.jsonb_array_elements_text(p_add_ons) LOOP
      IF NOT (v_option.configuration->'add_ons' ? v_add_on) THEN
        RAISE EXCEPTION 'Photo Package add-on is unavailable' USING ERRCODE = '22023';
      END IF;
    END LOOP;
    IF p_add_ons ? 'with_name' AND (p_name_to_display IS NULL OR pg_catalog.btrim(p_name_to_display) = '') THEN
      RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE = '22023';
    END IF;
    IF NOT (p_add_ons ? 'with_name') AND p_name_to_display IS NOT NULL THEN
      RAISE EXCEPTION 'Name to Display requires the With Name add-on' USING ERRCODE = '22023';
    END IF;
  ELSE
    IF p_material IS NULL OR v_add_on_count <> 0 OR p_name_to_display IS NOT NULL THEN
      RAISE EXCEPTION 'Loose Photo Print requires one material and no Package add-ons' USING ERRCODE = '22023';
    END IF;
  END IF;
  IF p_name_to_display IS NOT NULL AND pg_catalog.length(p_name_to_display) > 120 THEN
    RAISE EXCEPTION 'Name to Display is too long' USING ERRCODE = '22023';
  END IF;
  PERFORM 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.customer_id = public.current_profile_id()
    AND submission_record.service_code = 'photo_print'
    AND submission_record.order_type = 'registered' AND submission_record.status = 'draft'
    AND submission_record.configuration_locked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE = 'P0002'; END IF;
  UPDATE public.order_submissions SET
    photo_option_id = v_option.id,
    photo_material = CASE WHEN p_mode = 'loose_print' THEN p_material ELSE NULL END,
    quantity = p_quantity,
    paper_size = NULL,
    book_title_line_count = 0,
    book_name_count = 0,
    subtotal_amount = 0,
    finishing_amount = 0,
    addon_amount = 0,
    total_amount = 0,
    calculation_snapshot = pg_catalog.jsonb_build_object('draft_photo_configuration', pg_catalog.jsonb_build_object(
      'mode', p_mode, 'option_code', p_option_code,
      'material', CASE WHEN p_mode = 'loose_print' THEN p_material::text ELSE 'matte' END,
      'quantity', p_quantity, 'selected_add_ons', p_add_ons,
      'name_to_display', p_name_to_display
    ))
  WHERE id = p_submission_id;
  RETURN public.get_registered_customer_photo_print_configuration(p_submission_id);
END;$function$
;
REVOKE ALL ON FUNCTION public.set_registered_photo_preferences_core(uuid,text,text,public.photo_material,integer,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
DO $g$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE proname='set_photo_print_configuration_engine' AND pronamespace='public'::regnamespace)<>'6f8d4a815c54fe1e2fbd79751387bb53' THEN RAISE EXCEPTION 'Photo preference predecessor differs: set_photo_print_configuration_engine'; END IF; END $g$;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
CREATE FUNCTION public.set_photo_preferences_core(p_submission_id uuid, p_customer_id uuid, p_guest_session_id uuid, p_guest_branch_id uuid, p_mode text, p_option_code text, p_material photo_material, p_quantity integer, p_add_ons jsonb, p_name_to_display text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE v_option public.photo_print_options%ROWTYPE;v_add_on text;v_count integer;v_distinct integer;
BEGIN
 IF p_submission_id IS NULL OR p_customer_id IS NOT NULL OR (p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) OR p_guest_branch_id IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 IF p_mode NOT IN('package','loose_print') OR p_quantity IS NULL OR p_quantity<1 OR p_add_ons IS NULL OR pg_catalog.jsonb_typeof(p_add_ons)<>'array' THEN RAISE EXCEPTION 'SwiftPress Photo configuration is invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_option FROM public.photo_print_options WHERE code=p_option_code AND category::text=p_mode AND is_active AND is_orderable;
 IF NOT FOUND THEN RAISE EXCEPTION 'The selected Photo Print option is unavailable' USING ERRCODE='22023'; END IF;
 SELECT pg_catalog.count(*),pg_catalog.count(DISTINCT value) INTO v_count,v_distinct FROM pg_catalog.jsonb_array_elements_text(p_add_ons);
 IF v_count<>v_distinct OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements_text(p_add_ons) a(value) WHERE a.value NOT IN('with_name','formal_attire','toga')) THEN RAISE EXCEPTION 'Photo Package add-on selection is invalid' USING ERRCODE='22023'; END IF;
 IF p_add_ons?'formal_attire' AND p_add_ons?'toga' THEN RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE='22023'; END IF;
 IF p_mode='package' THEN
  IF p_material IS NOT NULL OR v_option.default_material<>'matte' THEN RAISE EXCEPTION 'Photo Packages use Matte Photo Paper' USING ERRCODE='22023'; END IF;
  FOR v_add_on IN SELECT value FROM pg_catalog.jsonb_array_elements_text(p_add_ons) LOOP IF NOT(v_option.configuration->'add_ons'?v_add_on) THEN RAISE EXCEPTION 'Photo Package add-on is unavailable' USING ERRCODE='22023'; END IF; END LOOP;
  IF p_add_ons?'with_name' AND (p_name_to_display IS NULL OR pg_catalog.btrim(p_name_to_display)='') THEN RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE='22023'; END IF;
  IF NOT(p_add_ons?'with_name') AND p_name_to_display IS NOT NULL THEN RAISE EXCEPTION 'Name to Display requires the With Name add-on' USING ERRCODE='22023'; END IF;
 ELSE
  IF p_material IS NULL OR v_count<>0 OR p_name_to_display IS NOT NULL THEN RAISE EXCEPTION 'Loose Photo Print requires one material and no Package add-ons' USING ERRCODE='22023'; END IF;
 END IF;
 IF p_name_to_display IS NOT NULL AND pg_catalog.length(p_name_to_display)>120 THEN RAISE EXCEPTION 'Name to Display is too long' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.order_submissions s WHERE s.id=p_submission_id AND s.service_code='photo_print' AND s.status='draft' AND s.configuration_locked_at IS NULL
 AND s.customer_id IS NULL AND s.order_type='walk_in' AND (s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))) AND s.branch_id=p_guest_branch_id AND (s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo configuration is unavailable' USING ERRCODE='P0002'; END IF;
 UPDATE public.order_submissions SET photo_option_id=v_option.id,photo_material=CASE WHEN p_mode='loose_print' THEN p_material ELSE NULL END,quantity=p_quantity,paper_size=NULL,book_title_line_count=0,book_name_count=0,subtotal_amount=0,finishing_amount=0,addon_amount=0,total_amount=0,calculation_snapshot=pg_catalog.jsonb_build_object('draft_photo_configuration',pg_catalog.jsonb_build_object('mode',p_mode,'option_code',p_option_code,'material',CASE WHEN p_mode='loose_print' THEN p_material::text ELSE 'matte' END,'quantity',p_quantity,'selected_add_ons',p_add_ons,'name_to_display',p_name_to_display)) WHERE id=p_submission_id;
 RETURN public.get_photo_print_configuration_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$function$
;
REVOKE ALL ON FUNCTION public.set_photo_preferences_core(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.photo_pending_preferences_engine(p_submission_id uuid,p_branch_id uuid,p_session_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE c jsonb; rev text;
BEGIN
 IF p_branch_id IS NULL THEN
  IF p_session_id IS NOT NULL THEN RAISE EXCEPTION 'Invalid Photo authority' USING ERRCODE='42501'; END IF;
  c:=public.get_registered_customer_photo_print_configuration(p_submission_id);
 ELSE c:=public.get_photo_print_configuration_engine(p_submission_id,NULL,p_session_id,p_branch_id);
 END IF;
 IF p_preferences IS NOT NULL THEN
  PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
  IF p_branch_id IS NULL THEN c:=public.get_registered_customer_photo_print_configuration(p_submission_id);
  ELSE c:=public.get_photo_print_configuration_engine(p_submission_id,NULL,p_session_id,p_branch_id); END IF;
 END IF;
 rev:=md5((c-'file'-'options')::text);
 IF p_preferences IS NOT NULL THEN
  IF p_expected_revision IS DISTINCT FROM rev THEN RAISE EXCEPTION 'Photo preferences changed concurrently' USING ERRCODE='PT409'; END IF;
  IF jsonb_typeof(p_preferences) IS DISTINCT FROM 'object' OR
   (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_preferences) k) IS DISTINCT FROM ARRAY['add_ons','material','mode','name_to_display','option_code','quantity'] OR
   jsonb_typeof(p_preferences->'quantity') IS DISTINCT FROM 'number' OR (p_preferences->>'quantity')!~'^[1-9][0-9]{0,9}$' OR
   jsonb_typeof(p_preferences->'mode') IS DISTINCT FROM 'string' OR jsonb_typeof(p_preferences->'option_code') IS DISTINCT FROM 'string' OR
   jsonb_typeof(p_preferences->'add_ons') IS DISTINCT FROM 'array' OR
   jsonb_typeof(p_preferences->'material') NOT IN ('null','string') OR jsonb_typeof(p_preferences->'name_to_display') NOT IN ('null','string') THEN
   RAISE EXCEPTION 'Invalid Photo preferences' USING ERRCODE='22023'; END IF;
  IF p_branch_id IS NULL THEN
   PERFORM public.set_registered_photo_preferences_core(p_submission_id,p_preferences->>'mode',p_preferences->>'option_code',(p_preferences->>'material')::public.photo_material,(p_preferences->>'quantity')::integer,p_preferences->'add_ons',p_preferences->>'name_to_display');
  ELSE
   PERFORM public.set_photo_preferences_core(p_submission_id,NULL,p_session_id,p_branch_id,p_preferences->>'mode',p_preferences->>'option_code',(p_preferences->>'material')::public.photo_material,(p_preferences->>'quantity')::integer,p_preferences->'add_ons',p_preferences->>'name_to_display');
  END IF;
  RETURN public.photo_pending_preferences_engine(p_submission_id,p_branch_id,p_session_id);
 END IF;
 RETURN c||jsonb_build_object('photo_preferences_version',1,'preferences_revision',rev);
END $f$;
REVOKE ALL ON FUNCTION public.photo_pending_preferences_engine(uuid,uuid,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.photo_pending_preferences_engine(uuid,uuid,uuid,jsonb,text) TO swiftpress_function_owner;
CREATE FUNCTION public.registered_photo_preferences(p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ SELECT public.photo_pending_preferences_engine(p_submission_id,NULL,NULL,p_preferences,p_expected_revision); $f$;
REVOKE ALL ON FUNCTION public.registered_photo_preferences(uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.registered_photo_preferences(uuid,jsonb,text) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.guest_photo_preferences(p_session_id uuid,p_access_token text,p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE g jsonb; BEGIN g:=public.validate_guest_access_token(p_session_id,p_access_token); RETURN public.photo_pending_preferences_engine(p_submission_id,(g->>'branch_id')::uuid,p_session_id,p_preferences,p_expected_revision); END $f$;
REVOKE ALL ON FUNCTION public.guest_photo_preferences(uuid,text,uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.guest_photo_preferences(uuid,text,uuid,jsonb,text) TO service_role;
CREATE FUNCTION public.manual_photo_preferences(p_submission_id uuid,p_preferences jsonb DEFAULT NULL,p_expected_revision text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$ DECLARE b uuid; BEGIN b:=swiftpress_manual.staff_scope(p_submission_id); IF EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN RAISE EXCEPTION 'Manual terminal draft unavailable' USING ERRCODE='55000'; END IF; RETURN public.photo_pending_preferences_engine(p_submission_id,b,NULL,p_preferences,p_expected_revision); END $f$;
REVOKE ALL ON FUNCTION public.manual_photo_preferences(uuid,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.manual_photo_preferences(uuid,jsonb,text) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $g$ BEGIN IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_preferences_members) UNION ALL (SELECT * FROM photo_preferences_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Installer memberships changed'; END IF; END $g$;
NOTIFY pgrst,'reload schema';
COMMIT;
