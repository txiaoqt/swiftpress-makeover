BEGIN;

-- Preserve the final post-notifications single-rate function metadata.
CREATE TEMP TABLE mr02_pricing_metadata ON COMMIT DROP AS
SELECT oid,proowner,proacl,prosecdef,provolatile,proconfig,proargtypes,prorettype
FROM pg_catalog.pg_proc WHERE oid='public.replace_super_admin_document_print_rate(uuid,numeric,boolean)'::regprocedure;
DO $guard$ BEGIN
 IF pg_catalog.has_schema_privilege('swiftpress_super_admin_configuration_owner','public','CREATE') OR EXISTS (
 SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_super_admin_configuration_owner'::regrole
 AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option))
 THEN RAISE EXCEPTION 'MR-02 temporary owner authority differs from baseline' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_configuration_owner;
GRANT swiftpress_super_admin_configuration_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_configuration_owner;

-- No new table: the first two rates encode Base/Surcharge, remaining rows prove arithmetic.
CREATE FUNCTION public.swiftpress_standard_pricing_group(p_group text,p_size public.paper_size)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE codes text[]; rows jsonb; base numeric; surcharge numeric; amounts numeric[];
BEGIN
 IF p_group='bw_base' AND p_size IS NULL THEN codes:=ARRAY['bw_minimum','bw_quarter','bw_half','bw_whole'];
 ELSIF p_group='bw_visual' AND p_size IS NULL THEN codes:=ARRAY['bw_visual_quarter','bw_visual_medium','bw_visual_whole'];
 ELSIF p_group='colored' AND p_size IN ('short','a4','long','a5') THEN codes:=ARRAY['colored_minimum','colored_quarter','colored_medium','colored_whole'];
 ELSE RAISE EXCEPTION 'Invalid pricing selector' USING ERRCODE='22023'; END IF;
 SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id',r.id,'tier_code',t.tier_code,'amount',r.amount,'is_provisional',r.is_provisional) ORDER BY pg_catalog.array_position(codes,t.tier_code)),
 pg_catalog.array_agg(r.amount ORDER BY pg_catalog.array_position(codes,t.tier_code)) INTO rows,amounts
 FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
 WHERE r.is_active AND t.is_active AND r.service_code=CASE WHEN p_group='colored' THEN 'colored_print' ELSE 'bw_print' END
 AND r.paper_size IS NOT DISTINCT FROM p_size AND t.tier_code=ANY(codes);
 IF pg_catalog.cardinality(amounts) IS DISTINCT FROM pg_catalog.cardinality(codes) THEN RAISE EXCEPTION 'Pricing group is incomplete' USING ERRCODE='55000'; END IF;
 base:=amounts[1]; surcharge:=amounts[2]-base;
 RETURN pg_catalog.jsonb_build_object('group',p_group,'paper_size',p_size,'base',base,'surcharge',surcharge,'rates',rows);
END;$f$;
REVOKE ALL ON FUNCTION public.swiftpress_standard_pricing_group(text,public.paper_size) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.get_super_admin_standard_pricing() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE groups jsonb; g jsonb; rate jsonb; i integer;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 groups:=pg_catalog.jsonb_build_array(public.swiftpress_standard_pricing_group('bw_base',NULL),public.swiftpress_standard_pricing_group('bw_visual',NULL),
 public.swiftpress_standard_pricing_group('colored','short'),public.swiftpress_standard_pricing_group('colored','a4'),public.swiftpress_standard_pricing_group('colored','long'),public.swiftpress_standard_pricing_group('colored','a5'));
 FOR g IN SELECT value FROM pg_catalog.jsonb_array_elements(groups) LOOP
  i:=0;
  FOR rate IN SELECT value FROM pg_catalog.jsonb_array_elements(g->'rates') LOOP
   IF (g->>'surcharge')::numeric<0 OR (rate->>'amount')::numeric IS DISTINCT FROM (g->>'base')::numeric+i*(g->>'surcharge')::numeric THEN
    RAISE EXCEPTION 'Pricing arithmetic is inconsistent' USING ERRCODE='55000'; END IF;
   i:=i+1;
  END LOOP;
 END LOOP;
 RETURN pg_catalog.jsonb_build_object('version',1,'groups',groups);
END;$f$;
REVOKE ALL ON FUNCTION public.get_super_admin_standard_pricing() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_super_admin_standard_pricing() TO authenticated;

CREATE FUNCTION public.replace_super_admin_standard_pricing_group(p_group text,p_size public.paper_size,p_base numeric,p_surcharge numeric,p_provisional boolean,p_expected jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE g jsonb; r jsonb; i integer:=0; v_amount numeric; before_snapshot jsonb;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
 IF p_base IS NULL OR p_surcharge IS NULL OR p_provisional IS NULL OR p_expected IS NULL
 OR p_base::text IN ('NaN','Infinity','-Infinity') OR p_surcharge::text IN ('NaN','Infinity','-Infinity')
 OR p_base<0 OR p_surcharge<0 OR pg_catalog.scale(p_base)>2 OR pg_catalog.scale(p_surcharge)>2 OR p_base<>pg_catalog.round(p_base,2) OR p_surcharge<>pg_catalog.round(p_surcharge,2)
 OR p_base+(CASE WHEN p_group='bw_visual' THEN 2 ELSE 3 END)*p_surcharge>9999999999.99 THEN RAISE EXCEPTION 'Invalid Base/Surcharge currency' USING ERRCODE='22023'; END IF;
 g:=public.swiftpress_standard_pricing_group(p_group,p_size);
 IF p_expected IS DISTINCT FROM g->'rates' THEN RAISE EXCEPTION 'Pricing changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 before_snapshot:=public.swiftpress_notification_configuration_snapshot('document_pricing');
 FOR r IN SELECT value FROM pg_catalog.jsonb_array_elements(g->'rates') LOOP
  v_amount:=p_base+i*p_surcharge; i:=i+1;
  IF v_amount IS DISTINCT FROM (r->>'amount')::numeric OR p_provisional IS DISTINCT FROM (r->>'is_provisional')::boolean THEN
   UPDATE public.document_print_rates SET is_active=false WHERE id=(r->>'id')::uuid;
   INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional)
   SELECT service_code,paper_size,coverage_tier_id,v_amount,true,p_provisional FROM public.document_print_rates WHERE id=(r->>'id')::uuid;
  END IF;
 END LOOP;
 PERFORM public.swiftpress_notify_configuration_changes('document_pricing',before_snapshot,public.swiftpress_notification_configuration_snapshot('document_pricing'));
 RETURN public.swiftpress_standard_pricing_group(p_group,p_size);
END;$f$;
REVOKE ALL ON FUNCTION public.replace_super_admin_standard_pricing_group(text,public.paper_size,numeric,numeric,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.replace_super_admin_standard_pricing_group(text,public.paper_size,numeric,numeric,boolean,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.replace_super_admin_document_print_rate(p_id uuid,p_amount numeric,p_provisional boolean) RETURNS uuid
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_notification_before jsonb; v_row record;v_tier text;v_id uuid;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Active Super Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
 v_notification_before:=public.swiftpress_notification_configuration_snapshot('document_pricing');
 IF p_amount IS NULL OR p_amount < 0 OR p_provisional IS NULL THEN RAISE EXCEPTION 'Invalid rate' USING ERRCODE='22023'; END IF;
 SELECT service_code,paper_size,coverage_tier_id INTO v_row FROM public.document_print_rates WHERE id=p_id AND is_active FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Rate changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 SELECT tier_code INTO v_tier FROM public.coverage_tiers WHERE id=v_row.coverage_tier_id;
 IF v_tier IN ('bw_blank','bw_logo','colored_blank') THEN RAISE EXCEPTION 'Fixed document rate cannot be replaced' USING ERRCODE='55000'; END IF;
 IF v_tier IN ('bw_minimum','bw_quarter','bw_half','bw_whole','bw_visual_quarter','bw_visual_medium','bw_visual_whole','colored_minimum','colored_quarter','colored_medium','colored_whole') THEN
  RAISE EXCEPTION 'Use the atomic Base/Surcharge group contract' USING ERRCODE='55000'; END IF;
 UPDATE public.document_print_rates SET is_active=false WHERE id=p_id;
 INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional) VALUES(v_row.service_code,v_row.paper_size,v_row.coverage_tier_id,p_amount,true,p_provisional) RETURNING id INTO v_id;
 PERFORM public.swiftpress_notify_configuration_changes('document_pricing',v_notification_before,public.swiftpress_notification_configuration_snapshot('document_pricing'));
 RETURN v_id;
END;$f$;

-- Local initial activation ONLY after exact known-baseline validation. Hosted
-- application requires read-only rate verification and Human-controlled activation.
DO $activation$
DECLARE g jsonb; size public.paper_size; row_record record; expected numeric[]; actual numeric[]; codes text[]; i integer;
BEGIN
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('swiftpress:super-admin:global-configuration',0));
 FOR row_record IN SELECT * FROM (VALUES ('bw_base',NULL::public.paper_size,1.50::numeric,1.50::numeric),('bw_visual',NULL::public.paper_size,1.00::numeric,1.00::numeric),('colored','short'::public.paper_size,5.00::numeric,3.00::numeric),('colored','a4'::public.paper_size,5.00::numeric,3.00::numeric),('colored','long'::public.paper_size,5.00::numeric,3.00::numeric),('colored','a5'::public.paper_size,5.00::numeric,3.00::numeric)) x(grp,size,base,surcharge) LOOP
  g:=public.swiftpress_standard_pricing_group(row_record.grp,row_record.size);
  SELECT pg_catalog.array_agg((value->>'amount')::numeric ORDER BY ord) INTO actual FROM pg_catalog.jsonb_array_elements(g->'rates') WITH ORDINALITY a(value,ord);
  expected:=CASE row_record.grp WHEN 'bw_base' THEN ARRAY[1.50,3.00,4.00,5.00] WHEN 'bw_visual' THEN ARRAY[1.00,2.00,3.00] ELSE ARRAY[5.00,8.00,10.00,15.00] END;
  IF actual IS DISTINCT FROM expected OR EXISTS(SELECT 1 FROM pg_catalog.jsonb_array_elements(g->'rates') a WHERE (a->>'is_provisional')::boolean) THEN
   RAISE EXCEPTION 'Unknown customized pricing; obtain explicit activation approval' USING ERRCODE='55000'; END IF;
 END LOOP;
 -- All selectors validated before any version is replaced. Initial local activation
 -- preserves approval flags and historical IDs; no fictitious Human notification.
 FOR row_record IN SELECT r.id,r.service_code,r.paper_size,r.coverage_tier_id,r.amount,r.is_provisional,t.tier_code FROM public.document_print_rates r JOIN public.coverage_tiers t ON t.id=r.coverage_tier_id
 WHERE r.is_active AND t.tier_code IN ('bw_half','bw_whole','colored_medium','colored_whole') LOOP
  UPDATE public.document_print_rates SET is_active=false WHERE id=row_record.id;
  INSERT INTO public.document_print_rates(service_code,paper_size,coverage_tier_id,amount,is_active,is_provisional)
  VALUES(row_record.service_code,row_record.paper_size,row_record.coverage_tier_id,CASE row_record.tier_code WHEN 'bw_half' THEN 4.50 WHEN 'bw_whole' THEN 6.00 WHEN 'colored_medium' THEN 11.00 ELSE 14.00 END,true,row_record.is_provisional);
 END LOOP;
END;$activation$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_configuration_owner;
REVOKE swiftpress_super_admin_configuration_owner FROM postgres GRANTED BY postgres;
DO $metadata$ BEGIN
 IF EXISTS(SELECT 1 FROM mr02_pricing_metadata b JOIN pg_catalog.pg_proc p ON p.oid=b.oid WHERE ROW(p.proowner,p.proacl,p.prosecdef,p.provolatile,p.proconfig,p.proargtypes,p.prorettype) IS DISTINCT FROM ROW(b.proowner,b.proacl,b.prosecdef,b.provolatile,b.proconfig,b.proargtypes,b.prorettype)) THEN RAISE EXCEPTION 'MR-02 changed protected pricing metadata' USING ERRCODE='55000'; END IF;
END $metadata$;
COMMIT;
