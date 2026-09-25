BEGIN;

-- Isolate Photo commercial execution behind one service-specific owner while
-- preserving the existing configuration boundary and commercial algorithms.
DO $do$
DECLARE
  role_record pg_catalog.pg_roles%ROWTYPE;
BEGIN
  SELECT * INTO role_record
  FROM pg_catalog.pg_roles
  WHERE rolname = 'swiftpress_photo_cost_owner';

  IF NOT FOUND THEN
    CREATE ROLE swiftpress_photo_cost_owner
      NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOREPLICATION NOBYPASSRLS;
  ELSIF role_record.rolcanlogin
     OR role_record.rolinherit
     OR role_record.rolsuper
     OR role_record.rolcreatedb
     OR role_record.rolcreaterole
     OR role_record.rolreplication
     OR role_record.rolbypassrls THEN
    RAISE EXCEPTION
      'Existing swiftpress_photo_cost_owner has conflicting role attributes'
      USING ERRCODE = '55000';
  END IF;
END;
$do$;

GRANT USAGE ON SCHEMA public TO swiftpress_photo_cost_owner;

GRANT USAGE ON TYPE
  public.order_type,
  public.submission_status,
  public.file_validation_status,
  public.cost_item_type,
  public.photo_material,
  public.photo_option_category
TO swiftpress_photo_cost_owner;

GRANT SELECT (
  id, branch_id, customer_id, guest_session_id, service_code, order_type,
  status, quantity, photo_option_id, photo_material, calculation_snapshot,
  subtotal_amount, addon_amount, total_amount, uses_provisional_configuration,
  configuration_locked_at, expires_at
) ON public.order_submissions TO swiftpress_photo_cost_owner;
GRANT UPDATE (
  status, subtotal_amount, finishing_amount, addon_amount, total_amount,
  total_pages, uses_provisional_configuration, calculation_snapshot,
  configuration_locked_at
) ON public.order_submissions TO swiftpress_photo_cost_owner;

GRANT SELECT (
  id, submission_id, file_sequence, original_file_name, mime_type, extension,
  sha256_hex, validation_status, deleted_at
) ON public.order_files TO swiftpress_photo_cost_owner;

GRANT SELECT (id, file_id)
ON public.file_analyses TO swiftpress_photo_cost_owner;

GRANT SELECT (
  id, submission_id, item_type, service_code, description, quantity,
  unit_amount, line_amount, metadata
) ON public.submission_cost_items TO swiftpress_photo_cost_owner;
GRANT INSERT (
  submission_id, item_type, service_code, photo_print_rate_id, description,
  quantity, unit_amount, is_provisional_snapshot, metadata
) ON public.submission_cost_items TO swiftpress_photo_cost_owner;
GRANT DELETE ON public.submission_cost_items TO swiftpress_photo_cost_owner;
GRANT USAGE, SELECT ON SEQUENCE public.submission_cost_items_id_seq
TO swiftpress_photo_cost_owner;

GRANT SELECT ON public.photo_print_options TO swiftpress_photo_cost_owner;
GRANT SELECT ON public.photo_print_rates TO swiftpress_photo_cost_owner;
GRANT SELECT (
  id, service_code, inventory_item_id, consumption_basis, quantity_per_unit,
  is_provisional, formula_parameters, photo_option_id, photo_material, is_active
) ON public.inventory_usage_rules TO swiftpress_photo_cost_owner;
GRANT SELECT (id, code, is_active)
ON public.inventory_items TO swiftpress_photo_cost_owner;
GRANT SELECT (id, name, address)
ON public.branches TO swiftpress_photo_cost_owner;
GRANT SELECT (code, display_name)
ON public.services TO swiftpress_photo_cost_owner;

CREATE POLICY order_submissions_photo_cost_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_photo_cost_owner
USING (service_code = 'photo_print');

CREATE POLICY order_submissions_photo_cost_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_photo_cost_owner
USING (service_code = 'photo_print')
WITH CHECK (service_code = 'photo_print');

CREATE POLICY order_files_photo_cost_owner_select
ON public.order_files FOR SELECT TO swiftpress_photo_cost_owner
USING (
  EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.service_code = 'photo_print'
  )
);

CREATE POLICY file_analyses_photo_cost_owner_select
ON public.file_analyses FOR SELECT TO swiftpress_photo_cost_owner
USING (
  EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
    WHERE file_record.id = file_analyses.file_id
      AND submission_record.service_code = 'photo_print'
  )
);

CREATE POLICY submission_cost_items_photo_cost_owner_select
ON public.submission_cost_items FOR SELECT TO swiftpress_photo_cost_owner
USING (service_code = 'photo_print');

CREATE POLICY submission_cost_items_photo_cost_owner_insert
ON public.submission_cost_items FOR INSERT TO swiftpress_photo_cost_owner
WITH CHECK (service_code = 'photo_print');

CREATE POLICY submission_cost_items_photo_cost_owner_delete
ON public.submission_cost_items FOR DELETE TO swiftpress_photo_cost_owner
USING (service_code = 'photo_print');

CREATE POLICY inventory_usage_rules_photo_cost_owner_select
ON public.inventory_usage_rules FOR SELECT TO swiftpress_photo_cost_owner
USING (service_code = 'photo_print');

GRANT CREATE ON SCHEMA public
TO swiftpress_photo_cost_owner, swiftpress_registered_order_owner;

GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
GRANT swiftpress_photo_cost_owner TO swiftpress_registered_order_owner
  WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_registered_order_owner;

ALTER FUNCTION public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_photo_cost_owner;
ALTER FUNCTION public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_photo_cost_owner;
ALTER FUNCTION public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)
OWNER TO swiftpress_photo_cost_owner;

SET ROLE swiftpress_photo_cost_owner;

CREATE OR REPLACE FUNCTION public.get_photo_print_cost_preview_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_result jsonb;
BEGIN
 IF p_submission_id IS NULL
    OR (p_customer_id IS NOT NULL AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL))
    OR (p_customer_id IS NULL AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL))
 THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'status',s.status,'is_locked',s.configuration_locked_at IS NOT NULL,'branch',pg_catalog.jsonb_build_object('id',b.id,'name',b.name,'address',b.address),'service',pg_catalog.jsonb_build_object('code',v.code,'display_name',v.display_name),'photo_configuration',s.calculation_snapshot->'photo_configuration','files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,'mime_type',f.mime_type) ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb),'cost_items',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',i.id,'item_type',i.item_type,'description',i.description,'quantity',i.quantity,'unit_amount',i.unit_amount,'line_amount',i.line_amount,'metadata',i.metadata) ORDER BY i.id) FROM public.submission_cost_items i WHERE i.submission_id=s.id),'[]'::jsonb),'subtotal_amount',s.subtotal_amount,'addon_amount',s.addon_amount,'total_amount',s.total_amount,'uses_provisional_configuration',s.uses_provisional_configuration) INTO v_result FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id JOIN public.services v ON v.code=s.service_code WHERE s.id=p_submission_id AND s.service_code='photo_print' AND s.status IN('draft','payment_pending') AND s.total_amount>0 AND pg_catalog.jsonb_typeof(s.calculation_snapshot->'photo_configuration')='object' AND ((p_customer_id IS NOT NULL AND s.customer_id=p_customer_id AND s.guest_session_id IS NULL AND s.order_type='registered') OR (p_customer_id IS NULL AND s.customer_id IS NULL AND s.order_type='walk_in' AND s.guest_session_id=p_guest_session_id AND s.branch_id=p_guest_branch_id AND s.expires_at>pg_catalog.clock_timestamp()));
 IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Photo preview is unavailable' USING ERRCODE='P0002'; END IF;RETURN v_result;
END;$f$;


CREATE OR REPLACE FUNCTION public.calculate_photo_print_cost_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE s record;o public.photo_print_options%ROWTYPE;r public.photo_print_rates%ROWTYPE;d jsonb;a text;a_amount numeric(12,2);addon numeric(12,2):=0;a_seconds integer:=0;pieces integer;etc integer;a_count integer;components jsonb;file_snapshot jsonb;inventory jsonb;rate_material public.photo_material;
BEGIN
 IF p_submission_id IS NULL
    OR (p_customer_id IS NOT NULL AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL))
    OR (p_customer_id IS NULL AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL))
 THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023'; END IF;
 SELECT x.branch_id,x.calculation_snapshot,x.quantity,x.photo_option_id,x.photo_material INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND x.status='draft' AND x.configuration_locked_at IS NULL
 AND ((p_customer_id IS NOT NULL AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL AND x.order_type='registered') OR (p_customer_id IS NULL AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp())) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002'; END IF;
 d:=s.calculation_snapshot->'draft_photo_configuration';IF pg_catalog.jsonb_typeof(d)<>'object' OR d->>'quantity' IS DISTINCT FROM s.quantity::text THEN RAISE EXCEPTION 'SwiftPress Photo configuration is incomplete' USING ERRCODE='55000';END IF;
 SELECT * INTO o FROM public.photo_print_options WHERE id=s.photo_option_id AND code=d->>'option_code' AND category::text=d->>'mode' AND is_active AND is_orderable;
 IF NOT FOUND OR o.category='studio_display_only' THEN RAISE EXCEPTION 'SwiftPress Photo option is unavailable' USING ERRCODE='55000';END IF;
 IF (SELECT pg_catalog.count(*) FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL AND validation_status='valid' AND mime_type IN('image/jpeg','image/png') AND extension IN('jpg','jpeg','png'))<>1 OR EXISTS(SELECT 1 FROM public.file_analyses fa JOIN public.order_files f ON f.id=fa.file_id WHERE f.submission_id=p_submission_id) THEN RAISE EXCEPTION 'Exactly one validated Photo image without AFA is required' USING ERRCODE='55000';END IF;
 rate_material:=CASE WHEN o.category='loose_print' THEN s.photo_material ELSE NULL END;
 IF (o.category='package' AND (s.photo_material IS NOT NULL OR o.default_material<>'matte')) OR (o.category='loose_print' AND s.photo_material IS NULL) THEN RAISE EXCEPTION 'SwiftPress Photo material selection is invalid' USING ERRCODE='55000';END IF;
 SELECT * INTO r FROM public.photo_print_rates WHERE photo_option_id=o.id AND material IS NOT DISTINCT FROM rate_material AND is_active;IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo rate is unavailable' USING ERRCODE='55000';END IF;
 IF pg_catalog.jsonb_typeof(d->'selected_add_ons')<>'array' THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_array_length(d->'selected_add_ons') INTO a_count;
 IF d->'selected_add_ons'?'formal_attire' AND d->'selected_add_ons'?'toga' THEN RAISE EXCEPTION 'Formal Attire and Toga cannot be selected together' USING ERRCODE='22023';END IF;
 IF o.category='loose_print' AND a_count<>0 THEN RAISE EXCEPTION 'Loose Photo Print cannot use Package add-ons' USING ERRCODE='55000';END IF;
 IF d->'selected_add_ons'?'with_name' AND (d->>'name_to_display' IS NULL OR pg_catalog.btrim(d->>'name_to_display')='') THEN RAISE EXCEPTION 'Name to Display is required with the With Name add-on' USING ERRCODE='22023';END IF;
 DELETE FROM public.submission_cost_items WHERE submission_id=p_submission_id;
 INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,(CASE WHEN o.category='package' THEN 'photo_package' ELSE 'photo_loose_print' END)::public.cost_item_type,'photo_print',r.id,CASE WHEN o.category='package' THEN o.display_name||' base' ELSE o.display_name||' - '||CASE s.photo_material WHEN 'glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END END,s.quantity,r.amount,r.is_provisional,pg_catalog.jsonb_build_object('charge_basis',CASE WHEN o.category='package' THEN 'complete_set' ELSE 'physical_piece' END));
 FOR a IN SELECT value FROM pg_catalog.jsonb_array_elements_text(d->'selected_add_ons') LOOP
  IF a NOT IN('with_name','formal_attire','toga') OR NOT(o.configuration->'add_ons'?a) THEN RAISE EXCEPTION 'SwiftPress Photo add-on selection is invalid' USING ERRCODE='55000';END IF;
  a_amount:=(o.configuration->'add_ons'->a->>'amount')::numeric;addon:=addon+a_amount;a_seconds:=a_seconds+(o.configuration->'add_ons'->a->>'etc_seconds')::integer;
  INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,photo_print_rate_id,description,quantity,unit_amount,is_provisional_snapshot,metadata) VALUES(p_submission_id,'photo_package','photo_print',r.id,o.configuration->'add_ons'->a->>'display_name',1,a_amount,false,pg_catalog.jsonb_build_object('charge_basis','once_per_order','add_on_code',a));
 END LOOP;
 pieces:=CASE WHEN o.category='package' THEN o.included_quantity*s.quantity ELSE s.quantity END;
 components:=CASE WHEN o.category='package' THEN (SELECT pg_catalog.jsonb_agg(c.value||pg_catalog.jsonb_build_object('total_quantity',(c.value->>'quantity')::integer*s.quantity)) FROM pg_catalog.jsonb_array_elements(o.configuration->'components') c(value)) ELSE '[]'::jsonb END;
 IF (SELECT pg_catalog.count(*) FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active)<>1 THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 SELECT pg_catalog.jsonb_build_object('usage_rule_id',u.id,'inventory_item_id',i.id,'inventory_item_code',i.code,'consumption_basis',u.consumption_basis,'quantity_per_unit',u.quantity_per_unit,'is_provisional',u.is_provisional,'formula_parameters',u.formula_parameters) INTO inventory FROM public.inventory_usage_rules u JOIN public.inventory_items i ON i.id=u.inventory_item_id WHERE u.service_code='photo_print' AND u.photo_option_id=o.id AND u.photo_material IS NOT DISTINCT FROM rate_material AND u.is_active AND i.is_active;
 IF inventory IS NULL OR inventory->>'is_provisional' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SwiftPress Photo inventory configuration is unavailable' USING ERRCODE='55000';END IF;
 etc:=CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer+a_seconds+pieces*(o.configuration->>'per_piece_seconds')::integer ELSE pieces*(o.configuration->>'per_piece_seconds')::integer END;
 SELECT pg_catalog.jsonb_build_object('id',f.id,'original_file_name',f.original_file_name,'mime_type',f.mime_type,'extension',f.extension,'sha256_hex',f.sha256_hex) INTO file_snapshot FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL;
 UPDATE public.order_submissions SET subtotal_amount=r.amount*quantity,finishing_amount=0,addon_amount=addon,total_amount=r.amount*quantity+addon,total_pages=NULL,uses_provisional_configuration=true,calculation_snapshot=pg_catalog.jsonb_build_object('version',1,'service_code','photo_print','branch_id',branch_id,'draft_photo_configuration',d,'photo_configuration',pg_catalog.jsonb_build_object('mode',o.category,'option_id',o.id,'option_code',o.code,'option_name',o.display_name,'dimensions',o.configuration->>'dimensions','sets_or_pieces',quantity,'quantity_label',CASE WHEN o.category='package' THEN 'Sets' ELSE 'Pieces' END,'included_quantity_per_set',o.included_quantity,'components',components,'total_physical_pieces',pieces,'material',CASE WHEN o.category='package' THEN 'matte' ELSE photo_material::text END,'material_display_name',CASE WHEN o.category='package' THEN 'Matte Photo Paper' WHEN photo_material='glossy' THEN 'Glossy Photo Paper' ELSE 'Matte Photo Paper' END,'white_background_required',o.category='package','selected_add_ons',d->'selected_add_ons','name_to_display',d->>'name_to_display','base_rate_id',r.id,'base_unit_amount',r.amount,'preparation_seconds',CASE WHEN o.category='package' THEN (o.configuration->>'preparation_seconds')::integer ELSE 0 END,'add_on_seconds',a_seconds,'per_piece_seconds',(o.configuration->>'per_piece_seconds')::integer,'etc_seconds',etc),'file',file_snapshot,'inventory_usage',inventory,'subtotal_amount',r.amount*quantity,'addon_amount',addon,'total_amount',r.amount*quantity+addon) WHERE id=p_submission_id;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

CREATE OR REPLACE FUNCTION public.proceed_photo_print_submission_engine(p_submission_id uuid,p_customer_id uuid,p_guest_session_id uuid,p_guest_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE s record;items numeric(12,2);
BEGIN
 IF p_submission_id IS NULL
    OR (p_customer_id IS NOT NULL AND (p_guest_session_id IS NOT NULL OR p_guest_branch_id IS NOT NULL))
    OR (p_customer_id IS NULL AND (p_guest_session_id IS NULL OR p_guest_branch_id IS NULL))
 THEN RAISE EXCEPTION 'SwiftPress Photo engine input is invalid' USING ERRCODE='22023';END IF;
 SELECT x.status,x.configuration_locked_at,x.total_amount,x.calculation_snapshot INTO s FROM public.order_submissions x WHERE x.id=p_submission_id AND x.service_code='photo_print' AND ((p_customer_id IS NOT NULL AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL AND x.order_type='registered') OR (p_customer_id IS NULL AND x.customer_id IS NULL AND x.order_type='walk_in' AND x.guest_session_id=p_guest_session_id AND x.branch_id=p_guest_branch_id AND x.expires_at>pg_catalog.clock_timestamp())) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission is unavailable' USING ERRCODE='P0002';END IF;
 IF s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL THEN RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);END IF;
 PERFORM public.calculate_photo_print_cost_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
 SELECT x.status,x.configuration_locked_at,x.total_amount,x.calculation_snapshot INTO s FROM public.order_submissions x WHERE x.id=p_submission_id FOR UPDATE;SELECT pg_catalog.sum(line_amount) INTO items FROM public.submission_cost_items WHERE submission_id=p_submission_id AND service_code='photo_print';
 IF s.status<>'draft' OR s.configuration_locked_at IS NOT NULL OR s.total_amount<=0 OR items IS DISTINCT FROM s.total_amount OR pg_catalog.jsonb_typeof(s.calculation_snapshot->'photo_configuration')<>'object' THEN RAISE EXCEPTION 'SwiftPress Photo submission is not eligible to Proceed' USING ERRCODE='55000';END IF;
 UPDATE public.order_submissions SET status='payment_pending',configuration_locked_at=pg_catalog.clock_timestamp(),calculation_snapshot=calculation_snapshot||pg_catalog.jsonb_build_object('locked_at',pg_catalog.clock_timestamp(),'locked_total_amount',total_amount) WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Photo submission changed concurrently' USING ERRCODE='40001';END IF;
 RETURN public.get_photo_print_cost_preview_engine(p_submission_id,p_customer_id,p_guest_session_id,p_guest_branch_id);
END;$f$;

REVOKE ALL ON FUNCTION
  public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid),
  public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid),
  public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)
FROM PUBLIC, anon, authenticated, service_role,
     swiftpress_function_owner, swiftpress_registered_order_owner;

GRANT EXECUTE ON FUNCTION
  public.get_photo_print_cost_preview_engine(uuid,uuid,uuid,uuid),
  public.calculate_photo_print_cost_engine(uuid,uuid,uuid,uuid),
  public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)
TO swiftpress_function_owner, swiftpress_registered_order_owner;

RESET ROLE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_registered_customer_photo_print_cost_preview(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION
      'SwiftPress Photo preview requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  RETURN public.get_photo_print_cost_preview_engine(
    p_submission_id, v_profile_id, NULL, NULL
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.calculate_registered_customer_photo_print_cost(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION
      'SwiftPress Photo costing requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  RETURN public.calculate_photo_print_cost_engine(
    p_submission_id, v_profile_id, NULL, NULL
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.proceed_registered_customer_photo_print_submission(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_user_role public.user_role;
BEGIN
  v_profile_id := public.current_profile_id();
  v_user_role := public.current_user_role();

  IF v_profile_id IS NULL OR v_user_role IS DISTINCT FROM 'customer' THEN
    RAISE EXCEPTION
      'SwiftPress Proceed requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  RETURN public.proceed_photo_print_submission_engine(
    p_submission_id, v_profile_id, NULL, NULL
  );
END;
$function$;

RESET ROLE;

REVOKE CREATE ON SCHEMA public
FROM swiftpress_photo_cost_owner, swiftpress_registered_order_owner;
REVOKE swiftpress_photo_cost_owner FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMIT;
