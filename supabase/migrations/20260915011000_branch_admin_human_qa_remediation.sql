BEGIN;

ALTER TABLE public.order_files
  ADD COLUMN tarpaulin_layout_revision_changes_requested_at timestamptz,
  ADD COLUMN tarpaulin_layout_revision_changes_requested_by uuid
    REFERENCES public.profiles(id) ON DELETE RESTRICT,
  ADD COLUMN tarpaulin_layout_revision_change_request text;

ALTER TABLE public.order_files DROP CONSTRAINT tarpaulin_revision_metadata_check;
ALTER TABLE public.order_files ADD CONSTRAINT tarpaulin_revision_metadata_check CHECK (
  (tarpaulin_layout_revision_version = 0 AND
   pg_catalog.num_nonnulls(
     tarpaulin_layout_revision_file_name, tarpaulin_layout_revision_bucket,
     tarpaulin_layout_revision_object_path, tarpaulin_layout_revision_mime_type,
     tarpaulin_layout_revision_size_bytes, tarpaulin_layout_revision_sha256_hex,
     tarpaulin_layout_revision_uploaded_at, tarpaulin_layout_revision_uploaded_by,
     tarpaulin_layout_revision_approved_at, tarpaulin_layout_revision_approved_by,
     tarpaulin_layout_revision_changes_requested_at,
     tarpaulin_layout_revision_changes_requested_by,
     tarpaulin_layout_revision_change_request
   ) = 0)
  OR
  (tarpaulin_layout_revision_version > 0
   AND pg_catalog.num_nonnulls(
     tarpaulin_layout_revision_file_name, tarpaulin_layout_revision_bucket,
     tarpaulin_layout_revision_object_path, tarpaulin_layout_revision_mime_type,
     tarpaulin_layout_revision_size_bytes, tarpaulin_layout_revision_sha256_hex,
     tarpaulin_layout_revision_uploaded_at, tarpaulin_layout_revision_uploaded_by
   ) = 8
   AND pg_catalog.btrim(tarpaulin_layout_revision_file_name) <> ''
   AND tarpaulin_layout_revision_bucket = 'order-files'
   AND tarpaulin_layout_revision_object_path LIKE 'tarpaulin-revisions/%'
   AND tarpaulin_layout_revision_mime_type IN ('application/pdf','image/png','image/jpeg')
   AND tarpaulin_layout_revision_size_bytes BETWEEN 1 AND 104857600
   AND tarpaulin_layout_revision_sha256_hex ~ '^[0-9a-f]{64}$'
   AND (
     (pg_catalog.num_nonnulls(
       tarpaulin_layout_revision_approved_at, tarpaulin_layout_revision_approved_by,
       tarpaulin_layout_revision_changes_requested_at,
       tarpaulin_layout_revision_changes_requested_by,
       tarpaulin_layout_revision_change_request
     ) = 0)
     OR
     (tarpaulin_layout_revision_approved_at IS NOT NULL
      AND tarpaulin_layout_revision_approved_by IS NOT NULL
      AND tarpaulin_layout_revision_approved_at >= tarpaulin_layout_revision_uploaded_at
      AND pg_catalog.num_nonnulls(
        tarpaulin_layout_revision_changes_requested_at,
        tarpaulin_layout_revision_changes_requested_by,
        tarpaulin_layout_revision_change_request
      ) = 0)
     OR
     (tarpaulin_layout_revision_approved_at IS NULL
      AND tarpaulin_layout_revision_approved_by IS NULL
      AND tarpaulin_layout_revision_changes_requested_at IS NOT NULL
      AND tarpaulin_layout_revision_changes_requested_by IS NOT NULL
      AND tarpaulin_layout_revision_change_request IS NOT NULL
      AND pg_catalog.btrim(tarpaulin_layout_revision_change_request) <> ''
      AND pg_catalog.char_length(tarpaulin_layout_revision_change_request) <= 1000
      AND tarpaulin_layout_revision_changes_requested_at >= tarpaulin_layout_revision_uploaded_at)
   ))
);

GRANT UPDATE(
  tarpaulin_layout_revision_changes_requested_at,
  tarpaulin_layout_revision_changes_requested_by,
  tarpaulin_layout_revision_change_request
) ON public.order_files TO swiftpress_registered_order_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.record_tarpaulin_layout_revision(
  p_order_id uuid, p_uploaded_by uuid, p_expected_version integer,
  p_file_name text, p_object_path text, p_mime_type text,
  p_size_bytes bigint, p_sha256_hex text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE;
BEGIN
 IF NOT public.swiftpress_is_service_role_request() THEN RAISE EXCEPTION 'Trusted validation gateway required' USING ERRCODE='42501'; END IF;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id;
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=p_uploaded_by AND role='branch_admin' AND branch_id=o.branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Tarpaulin revision upload unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_approved_at IS NOT NULL OR p_expected_version IS DISTINCT FROM f.tarpaulin_layout_revision_version THEN
  RAISE EXCEPTION 'Tarpaulin revision changed or is already approved' USING ERRCODE='40001'; END IF;
 IF p_object_path IS NULL OR p_object_path NOT LIKE 'tarpaulin-revisions/'||o.id::text||'/%'
  OR p_object_path=f.tarpaulin_layout_revision_object_path
  OR NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
   WHERE x.bucket_id='order-files' AND x.name=p_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Validated revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_version=tarpaulin_layout_revision_version+1,
  tarpaulin_layout_revision_file_name=p_file_name,
  tarpaulin_layout_revision_bucket='order-files',
  tarpaulin_layout_revision_object_path=p_object_path,
  tarpaulin_layout_revision_mime_type=p_mime_type,
  tarpaulin_layout_revision_size_bytes=p_size_bytes,
  tarpaulin_layout_revision_sha256_hex=p_sha256_hex,
  tarpaulin_layout_revision_uploaded_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_uploaded_by=p_uploaded_by,
  tarpaulin_layout_revision_approved_at=NULL,
  tarpaulin_layout_revision_approved_by=NULL,
  tarpaulin_layout_revision_changes_requested_at=NULL,
  tarpaulin_layout_revision_changes_requested_by=NULL,
  tarpaulin_layout_revision_change_request=NULL
 WHERE id=f.id;
 RETURN pg_catalog.jsonb_build_object(
   'version',f.tarpaulin_layout_revision_version+1,
   'superseded_object_path',f.tarpaulin_layout_revision_object_path);
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_tarpaulin_layout_revision(
  p_order_id uuid, p_expected_version integer, p_expected_sha256_hex text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN RAISE EXCEPTION 'Only the owning Registered Customer may approve artwork' USING ERRCODE='42501'; END IF;
 SELECT * INTO o FROM public.orders WHERE id=p_order_id AND customer_id=public.current_profile_id() AND order_type='registered';
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Artwork approval unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_version=0
  OR f.tarpaulin_layout_revision_approved_at IS NOT NULL
  OR f.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
  OR f.tarpaulin_layout_revision_version IS DISTINCT FROM p_expected_version
  OR f.tarpaulin_layout_revision_sha256_hex IS DISTINCT FROM p_expected_sha256_hex THEN
  RAISE EXCEPTION 'Artwork revision changed; review the latest revision before approval' USING ERRCODE='40001'; END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.objects x JOIN storage.buckets b ON b.id=x.bucket_id
  WHERE x.bucket_id=f.tarpaulin_layout_revision_bucket AND x.name=f.tarpaulin_layout_revision_object_path AND NOT b.public) THEN
  RAISE EXCEPTION 'Revision artifact unavailable' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_approved_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_approved_by=public.current_profile_id()
 WHERE id=f.id;
 PERFORM public.swiftpress_tarpaulin_refresh_estimate(o.id);
 RETURN pg_catalog.jsonb_build_object('order_id',o.id,'version',p_expected_version,'approved',true);
END;
$function$;

CREATE FUNCTION public.request_tarpaulin_layout_revision_changes(
  p_order_id uuid, p_expected_version integer,
  p_expected_sha256_hex text, p_change_request text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE o public.orders%ROWTYPE; f public.order_files%ROWTYPE; normalized text;
BEGIN
 normalized:=pg_catalog.btrim(normalize(p_change_request,NFKC));
 IF normalized IS NULL OR normalized='' OR pg_catalog.char_length(normalized)>1000 THEN
  RAISE EXCEPTION 'Artwork change request must contain 1 to 1000 characters' USING ERRCODE='22023';
 END IF;
 IF public.current_user_role() IS DISTINCT FROM 'customer' THEN
  RAISE EXCEPTION 'Only the owning Registered Customer may request artwork changes' USING ERRCODE='42501';
 END IF;
 SELECT * INTO o FROM public.orders
 WHERE id=p_order_id AND customer_id=public.current_profile_id() AND order_type='registered';
 IF NOT FOUND OR o.service_code<>'tarpaulin_printing' OR o.status<>'confirmed'
  OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT 1 FROM public.payments WHERE order_id=o.id AND status='successful') THEN
  RAISE EXCEPTION 'Artwork change request unavailable' USING ERRCODE='42501';
 END IF;
 SELECT * INTO f FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL FOR UPDATE;
 IF NOT FOUND OR f.tarpaulin_layout_revision_version=0
  OR f.tarpaulin_layout_revision_approved_at IS NOT NULL
  OR f.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
  OR f.tarpaulin_layout_revision_version IS DISTINCT FROM p_expected_version
  OR f.tarpaulin_layout_revision_sha256_hex IS DISTINCT FROM p_expected_sha256_hex THEN
  RAISE EXCEPTION 'Artwork revision changed; review the latest revision before requesting changes' USING ERRCODE='40001';
 END IF;
 UPDATE public.order_files SET
  tarpaulin_layout_revision_changes_requested_at=pg_catalog.clock_timestamp(),
  tarpaulin_layout_revision_changes_requested_by=public.current_profile_id(),
  tarpaulin_layout_revision_change_request=normalized
 WHERE id=f.id;
 PERFORM public.swiftpress_tarpaulin_refresh_estimate(o.id);
 RETURN pg_catalog.jsonb_build_object('order_id',o.id,'version',p_expected_version,'changes_requested',true);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_tarpaulin_order_artwork(p_order_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE result jsonb;
BEGIN
 SELECT pg_catalog.jsonb_build_object(
  'order_id',o.id,'configuration',o.pricing_snapshot->'tarpaulin_configuration',
  'file_id',f.id,'original_file_name',f.original_file_name,
  'source_mime_type',public.swiftpress_tarpaulin_source(o.submission_id)->>'canonical_mime_type',
  'version',f.tarpaulin_layout_revision_version,
  'revision_file_name',f.tarpaulin_layout_revision_file_name,
  'revision_mime_type',f.tarpaulin_layout_revision_mime_type,
  'revision_sha256_hex',f.tarpaulin_layout_revision_sha256_hex,
  'uploaded_at',f.tarpaulin_layout_revision_uploaded_at,
  'approved_at',f.tarpaulin_layout_revision_approved_at,
  'changes_requested_at',f.tarpaulin_layout_revision_changes_requested_at,
  'change_request',f.tarpaulin_layout_revision_change_request,
  'production_ready',public.swiftpress_tarpaulin_production_ready(o.id)) INTO result
 FROM public.orders o JOIN public.order_files f ON f.order_id=o.id AND f.deleted_at IS NULL
 WHERE o.id=p_order_id AND o.service_code='tarpaulin_printing' AND o.order_type='registered'
  AND ((public.current_user_role()='customer' AND o.customer_id=public.current_profile_id())
    OR public.is_branch_admin_for(o.branch_id));
 IF result IS NULL THEN RAISE EXCEPTION 'Tarpaulin artwork unavailable' USING ERRCODE='42501'; END IF;
 RETURN result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.guard_tarpaulin_artifact_mutation()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE s public.order_submissions%ROWTYPE; before_revision jsonb; after_revision jsonb;
BEGIN
 SELECT * INTO s FROM public.order_submissions WHERE id=OLD.submission_id;
 IF s.service_code IS DISTINCT FROM 'tarpaulin_printing' THEN RETURN NEW; END IF;
 SELECT pg_catalog.jsonb_object_agg(key,value) INTO before_revision FROM pg_catalog.jsonb_each(pg_catalog.to_jsonb(OLD)) WHERE key LIKE 'tarpaulin_layout_revision_%';
 SELECT pg_catalog.jsonb_object_agg(key,value) INTO after_revision FROM pg_catalog.jsonb_each(pg_catalog.to_jsonb(NEW)) WHERE key LIKE 'tarpaulin_layout_revision_%';
 IF before_revision IS DISTINCT FROM after_revision THEN
  IF OLD.tarpaulin_layout_revision_approved_at IS NOT NULL THEN RAISE EXCEPTION 'Approved artwork revision is immutable' USING ERRCODE='55000'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.id=OLD.order_id AND o.status='confirmed'
    AND o.service_code='tarpaulin_printing' AND o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true') THEN
   RAISE EXCEPTION 'Layout revision unavailable for this order' USING ERRCODE='55000'; END IF;
  IF NEW.tarpaulin_layout_revision_version=OLD.tarpaulin_layout_revision_version THEN
   IF (
     OLD.tarpaulin_layout_revision_changes_requested_at IS NULL
     AND NEW.tarpaulin_layout_revision_approved_at IS NOT NULL
     AND NEW.tarpaulin_layout_revision_approved_by IS NOT DISTINCT FROM s.customer_id
     AND (before_revision-ARRAY['tarpaulin_layout_revision_approved_at','tarpaulin_layout_revision_approved_by'])
       IS NOT DISTINCT FROM
       (after_revision-ARRAY['tarpaulin_layout_revision_approved_at','tarpaulin_layout_revision_approved_by'])
   ) THEN NULL;
   ELSIF (
     OLD.tarpaulin_layout_revision_approved_at IS NULL
     AND OLD.tarpaulin_layout_revision_changes_requested_at IS NULL
     AND NEW.tarpaulin_layout_revision_approved_at IS NULL
     AND NEW.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
     AND NEW.tarpaulin_layout_revision_changes_requested_by IS NOT DISTINCT FROM s.customer_id
     AND NEW.tarpaulin_layout_revision_change_request IS NOT NULL
     AND pg_catalog.btrim(NEW.tarpaulin_layout_revision_change_request)<>''
     AND pg_catalog.char_length(NEW.tarpaulin_layout_revision_change_request)<=1000
     AND (before_revision-ARRAY[
       'tarpaulin_layout_revision_changes_requested_at',
       'tarpaulin_layout_revision_changes_requested_by',
       'tarpaulin_layout_revision_change_request'
     ]) IS NOT DISTINCT FROM
     (after_revision-ARRAY[
       'tarpaulin_layout_revision_changes_requested_at',
       'tarpaulin_layout_revision_changes_requested_by',
       'tarpaulin_layout_revision_change_request'
     ])
   ) THEN NULL;
   ELSE RAISE EXCEPTION 'Invalid revision review mutation' USING ERRCODE='55000';
   END IF;
  ELSIF NEW.tarpaulin_layout_revision_version<>OLD.tarpaulin_layout_revision_version+1
    OR NEW.tarpaulin_layout_revision_approved_at IS NOT NULL
    OR NEW.tarpaulin_layout_revision_approved_by IS NOT NULL
    OR NEW.tarpaulin_layout_revision_changes_requested_at IS NOT NULL
    OR NEW.tarpaulin_layout_revision_changes_requested_by IS NOT NULL
    OR NEW.tarpaulin_layout_revision_change_request IS NOT NULL THEN
   RAISE EXCEPTION 'Invalid revision replacement' USING ERRCODE='55000';
  END IF;
 END IF;
 IF s.configuration_locked_at IS NOT NULL AND
  ROW(NEW.original_file_name,NEW.extension,NEW.mime_type,NEW.size_bytes,NEW.submission_id,NEW.file_sequence,NEW.validation_status)
  IS DISTINCT FROM
  ROW(OLD.original_file_name,OLD.extension,OLD.mime_type,OLD.size_bytes,OLD.submission_id,OLD.file_sequence,OLD.validation_status) THEN
  RAISE EXCEPTION 'Locked source artwork provenance is immutable' USING ERRCODE='55000';
 END IF;
 RETURN NEW;
END;
$function$;

CREATE FUNCTION public.match_branch_admin_claim_credential(
  p_token text, p_order_id uuid DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE v_branch_id uuid; v_count integer; v_match jsonb;
BEGIN
 PERFORM public.throttle_branch_admin_claim_verification();
 v_branch_id:=public.current_branch_id();
 IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
   OR v_branch_id IS NULL OR NOT public.is_branch_admin_for(v_branch_id) THEN
  RAISE EXCEPTION 'SwiftPress claim verification is unavailable' USING ERRCODE='42501';
 END IF;
 IF p_token IS NULL OR p_token!~'^[0-9]{6,8}$' THEN
  RAISE EXCEPTION 'SwiftPress claim credential is invalid' USING ERRCODE='22023';
 END IF;
 WITH candidates AS (
  SELECT o.id,o.order_reference,o.customer_display_name_snapshot,o.order_type,
    o.service_code,s.display_name AS service_display_name,b.name AS branch_name,
    payment.method,payment.amount
  FROM public.orders o
  JOIN public.services s ON s.code=o.service_code
  JOIN public.branches b ON b.id=o.branch_id
  JOIN public.claim_tokens token ON token.order_id=o.id AND token.status='active'
    AND token.invalidated_at IS NULL
  JOIN LATERAL (
    SELECT p.method,p.amount FROM public.payments p
    WHERE p.order_id=o.id AND p.status='successful'
    ORDER BY p.paid_at DESC NULLS LAST,p.created_at DESC LIMIT 1
  ) payment ON true
  WHERE o.branch_id=v_branch_id AND o.status='ready_for_claiming'
    AND o.service_code IN('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    AND (p_order_id IS NULL OR o.id=p_order_id)
    AND extensions.crypt(p_token,token.token_hash)=token.token_hash
 )
 SELECT pg_catalog.count(*)::integer,
   CASE WHEN pg_catalog.count(*)=1 THEN pg_catalog.max(pg_catalog.jsonb_build_object(
    'matched',true,'id',id,'order_reference',order_reference,
    'customer_display_name',customer_display_name_snapshot,'order_type',order_type,
    'service_code',service_code,'service_display_name',service_display_name,
    'branch_name',branch_name,'status','ready_for_claiming',
    'payment',pg_catalog.jsonb_build_object('method',method,'status','successful','amount',amount)
   )::text)::jsonb END
 INTO v_count,v_match FROM candidates;
 IF v_count=0 THEN RETURN pg_catalog.jsonb_build_object('matched',false,'reason','no_match'); END IF;
 IF v_count>1 THEN RETURN pg_catalog.jsonb_build_object('matched',false,'reason','ambiguous'); END IF;
 RETURN v_match;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_branch_admin_reports(p_start_date date, p_end_date date)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor_id uuid;
  v_branch_id uuid;
  v_start_at timestamptz;
  v_end_at timestamptz;
  v_branch record;
  v_orders_received bigint;
  v_confirmed bigint;
  v_completed bigint;
  v_registered_orders bigint;
  v_walk_in_orders bigint;
  v_unique_registered bigint;
  v_released bigint;
  v_revenue numeric(14,2);
  v_payment_count bigint;
  v_active_orders bigint;
  v_current_queue bigint;
  v_low_stock bigint;
  v_peak_hour integer;
  v_status_counts jsonb;
  v_payment_methods jsonb;
  v_revenue_order_type jsonb;
  v_daily jsonb;
  v_services jsonb;
  v_inventory_status jsonb;
  v_inventory_movements jsonb;
  v_queue jsonb;
  v_tarpaulin jsonb;
BEGIN
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION 'SwiftPress reporting dates are required' USING ERRCODE = '22023';
  END IF;
  IF p_start_date > p_end_date THEN
    RAISE EXCEPTION 'SwiftPress reporting start date must not follow end date' USING ERRCODE = '22023';
  END IF;

  v_actor_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'::public.user_role
     OR v_actor_id IS NULL OR v_branch_id IS NULL
     OR NOT public.is_branch_admin_for(v_branch_id) THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.name, branch_record.address
  INTO v_branch
  FROM public.profiles AS profile_record
  JOIN public.branches AS branch_record ON branch_record.id = profile_record.branch_id
  WHERE profile_record.id = v_actor_id
    AND profile_record.role = 'branch_admin'::public.user_role
    AND profile_record.is_active = true
    AND profile_record.branch_id = v_branch_id
    AND branch_record.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Reports requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_start_at := p_start_date::timestamp AT TIME ZONE 'Asia/Manila';
  v_end_at := (p_end_date + 1)::timestamp AT TIME ZONE 'Asia/Manila';

  SELECT pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE confirmed_at >= v_start_at AND confirmed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE completed_at >= v_start_at AND completed_at < v_end_at),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered'),
    pg_catalog.count(*) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'walk_in'),
    pg_catalog.count(DISTINCT customer_id) FILTER (WHERE created_at >= v_start_at AND created_at < v_end_at AND order_type = 'registered' AND customer_id IS NOT NULL),
    pg_catalog.count(*) FILTER (WHERE status <> 'completed')
  INTO v_orders_received, v_confirmed, v_completed, v_registered_orders,
    v_walk_in_orders, v_unique_registered, v_active_orders
  FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.jsonb_build_object(
    'pending', pg_catalog.count(*) FILTER (WHERE status = 'pending'),
    'confirmed', pg_catalog.count(*) FILTER (WHERE status = 'confirmed'),
    'processing', pg_catalog.count(*) FILTER (WHERE status = 'processing'),
    'ready_for_claiming', pg_catalog.count(*) FILTER (WHERE status = 'ready_for_claiming'),
    'completed', pg_catalog.count(*) FILTER (WHERE status = 'completed'))
  INTO v_status_counts FROM public.orders WHERE branch_id = v_branch_id;

  SELECT pg_catalog.count(*) INTO v_released FROM public.release_records
  WHERE branch_id = v_branch_id AND action_type = 'order_released'
    AND occurred_at >= v_start_at AND occurred_at < v_end_at;

  SELECT COALESCE(pg_catalog.sum(amount), 0::numeric), pg_catalog.count(*)
  INTO v_revenue, v_payment_count FROM public.payments
  WHERE branch_id = v_branch_id AND status = 'successful'
    AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.count(*) INTO v_current_queue FROM public.queue_entries
  WHERE branch_id = v_branch_id AND queue_lane = 'standard' AND removed_at IS NULL;
  SELECT pg_catalog.count(*) INTO v_low_stock FROM public.vw_inventory_status
  WHERE branch_id = v_branch_id AND quantity_on_hand <= minimum_threshold;

  SELECT ordering_hour INTO v_peak_hour FROM (
    SELECT EXTRACT(hour FROM pg_catalog.timezone('Asia/Manila', created_at))::integer AS ordering_hour,
      pg_catalog.count(*) AS order_count
    FROM public.orders WHERE branch_id = v_branch_id
      AND created_at >= v_start_at AND created_at < v_end_at
    GROUP BY ordering_hour ORDER BY order_count DESC, ordering_hour ASC LIMIT 1
  ) AS peak;

  SELECT pg_catalog.jsonb_build_object(
    'cash', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'cash'), 0::numeric),
    'gcash_counter', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_counter'), 0::numeric),
    'gcash_online', COALESCE(pg_catalog.sum(amount) FILTER (WHERE method = 'gcash_online'), 0::numeric))
  INTO v_payment_methods FROM public.payments WHERE branch_id = v_branch_id
    AND status = 'successful' AND paid_at >= v_start_at AND paid_at < v_end_at;

  SELECT pg_catalog.jsonb_build_object(
    'registered', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'registered'), 0::numeric),
    'walk_in', COALESCE(pg_catalog.sum(payment_record.amount) FILTER (WHERE order_record.order_type = 'walk_in'), 0::numeric))
  INTO v_revenue_order_type
  FROM public.payments AS payment_record
  JOIN public.orders AS order_record ON order_record.id = payment_record.order_id
    OR (payment_record.order_id IS NULL AND order_record.submission_id = payment_record.submission_id)
  WHERE payment_record.branch_id = v_branch_id AND payment_record.status = 'successful'
    AND payment_record.paid_at >= v_start_at AND payment_record.paid_at < v_end_at;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'date', calendar_day.day::date, 'orders_received', COALESCE(sales.orders_received, 0::bigint),
    'successful_payments', COALESCE(sales.successful_payments, 0::bigint),
    'collected_revenue', COALESCE(sales.collected_revenue, 0::numeric)) ORDER BY calendar_day.day), '[]'::jsonb)
  INTO v_daily
  FROM pg_catalog.generate_series(p_start_date::timestamp, p_end_date::timestamp, '1 day'::interval) AS calendar_day(day)
  LEFT JOIN public.vw_daily_sales AS sales ON sales.branch_id = v_branch_id AND sales.activity_date = calendar_day.day::date;

  WITH service_totals AS (
    SELECT service_record.code, service_record.display_name, service_record.sort_order,
      COALESCE(pg_catalog.sum(performance.orders_received), 0::numeric)::bigint AS orders_received,
      COALESCE(pg_catalog.sum(performance.completed_orders), 0::numeric)::bigint AS completed_orders,
      COALESCE(pg_catalog.sum(performance.successful_payments), 0::numeric)::bigint AS successful_payments,
      COALESCE(pg_catalog.sum(performance.collected_revenue), 0::numeric)::numeric(14,2) AS collected_revenue,
      CASE
        WHEN pg_catalog.count(*) FILTER (WHERE performance.orders_received > 0 AND performance.output_quantity IS NULL) > 0 THEN NULL
        ELSE COALESCE(pg_catalog.sum(performance.output_quantity), 0::numeric)::numeric(16,2)
      END AS output_quantity,
      CASE WHEN service_record.code IN ('bw_print', 'colored_print') THEN 'pages'
           WHEN service_record.code = 'book_binding' THEN 'binding jobs' ELSE 'pieces' END AS output_unit
    FROM public.services AS service_record
    LEFT JOIN public.vw_service_performance AS performance
      ON performance.branch_id = v_branch_id AND performance.service_code = service_record.code
     AND performance.activity_date BETWEEN p_start_date AND p_end_date
    WHERE service_record.code IN ('bw_print','colored_print','book_binding','photo_print','tarpaulin_printing')
    GROUP BY service_record.code, service_record.display_name, service_record.sort_order
  )
  SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'service_code', code, 'service_display_name', display_name,
    'orders_received', orders_received,
    'percentage_of_orders', CASE WHEN v_orders_received = 0 THEN 0 ELSE pg_catalog.round(orders_received * 100.0 / v_orders_received, 2) END,
    'completed_orders', completed_orders, 'successful_payments', successful_payments,
    'collected_revenue', collected_revenue,
    'average_order_value', CASE WHEN successful_payments = 0 THEN 0 ELSE pg_catalog.round(collected_revenue / successful_payments, 2) END,
    'output_quantity', output_quantity, 'output_unit', output_unit) ORDER BY sort_order, code)
  INTO v_services FROM service_totals;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'quantity_on_hand', quantity_on_hand, 'minimum_threshold', minimum_threshold,
    'stock_status', stock_status) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_status FROM public.vw_inventory_status WHERE branch_id = v_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'item_code', item_code, 'item_display_name', item_display_name, 'category', category,
    'base_unit', base_unit, 'reporting_unit', reporting_unit,
    'units_per_reporting_unit', units_per_reporting_unit,
    'manual_restock', manual_restock, 'manual_adjustment', manual_adjustment,
    'automatic_consumption', automatic_consumption,
    'consumption_in_reporting_unit', CASE WHEN reporting_unit IS NULL THEN NULL ELSE pg_catalog.round(automatic_consumption / units_per_reporting_unit, 4) END,
    'net_movement', net_movement, 'transaction_count', transaction_count) ORDER BY item_display_name), '[]'::jsonb)
  INTO v_inventory_movements FROM (
    SELECT item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit,
      pg_catalog.sum(manual_restock)::numeric(14,4) AS manual_restock,
      pg_catalog.sum(manual_adjustment)::numeric(14,4) AS manual_adjustment,
      pg_catalog.sum(automatic_consumption)::numeric(14,4) AS automatic_consumption,
      pg_catalog.sum(net_movement)::numeric(14,4) AS net_movement,
      pg_catalog.sum(transaction_count)::bigint AS transaction_count
    FROM public.vw_inventory_movement WHERE branch_id = v_branch_id
      AND activity_date BETWEEN p_start_date AND p_end_date
    GROUP BY item_code, item_display_name, category, base_unit, reporting_unit, units_per_reporting_unit
  ) AS movement;

  SELECT pg_catalog.jsonb_build_object(
    'queue_entries', COALESCE(pg_catalog.sum(queue_entries), 0::numeric),
    'current_queue_count', v_current_queue,
    'average_queue_wait_seconds', CASE WHEN COALESCE(pg_catalog.sum(queue_wait_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(queue_wait_total_seconds) / pg_catalog.sum(queue_wait_sample_count), 2) END,
    'longest_queue_wait_seconds', pg_catalog.max(longest_queue_wait_seconds),
    'average_job_duration_seconds', CASE WHEN COALESCE(pg_catalog.sum(job_duration_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(job_duration_total_seconds) / pg_catalog.sum(job_duration_sample_count), 2) END,
    'average_confirmation_to_ready_seconds', CASE WHEN COALESCE(pg_catalog.sum(turnaround_sample_count), 0::numeric) = 0 THEN NULL
      ELSE pg_catalog.round(pg_catalog.sum(turnaround_total_seconds) / pg_catalog.sum(turnaround_sample_count), 2) END)
  INTO v_queue FROM public.vw_queue_performance WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  SELECT pg_catalog.jsonb_build_object(
    'orders_received', COALESCE(pg_catalog.sum(orders_received), 0::numeric),
    'completed_orders', COALESCE(pg_catalog.sum(completed_orders), 0::numeric),
    'pieces_received', COALESCE(pg_catalog.sum(pieces_received), 0::numeric),
    'square_feet_received', COALESCE(pg_catalog.sum(square_feet_received), 0::numeric))
  INTO v_tarpaulin FROM public.vw_tarpaulin_production WHERE branch_id = v_branch_id
    AND activity_date BETWEEN p_start_date AND p_end_date;

  RETURN pg_catalog.jsonb_build_object(
    'report', pg_catalog.jsonb_build_object('branch_name', v_branch.name, 'branch_address', v_branch.address,
      'start_date', p_start_date, 'end_date', p_end_date,
      'generated_at', pg_catalog.statement_timestamp(), 'currency', 'PHP'),
    'kpis', pg_catalog.jsonb_build_object('orders_received', v_orders_received, 'confirmed_orders', v_confirmed,
      'completed_orders', v_completed, 'collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'registered_orders', v_registered_orders, 'walk_in_orders', v_walk_in_orders,
      'unique_registered_customers', v_unique_registered, 'walk_in_customer_visits', v_walk_in_orders,
      'total_customers_served', v_unique_registered + v_walk_in_orders, 'released_orders', v_released,
      'active_orders', v_active_orders, 'current_queue_count', v_current_queue, 'low_stock_items', v_low_stock),
    'order_operations', pg_catalog.jsonb_build_object('current_status_counts', v_status_counts, 'peak_ordering_hour', v_peak_hour),
    'customer_activity', pg_catalog.jsonb_build_object('unique_registered_customers', v_unique_registered,
      'walk_in_customer_visits', v_walk_in_orders, 'total_customers_served', v_unique_registered + v_walk_in_orders),
    'revenue_payments', pg_catalog.jsonb_build_object('collected_revenue', v_revenue,
      'successful_payment_count', v_payment_count,
      'average_order_value', CASE WHEN v_payment_count = 0 THEN 0 ELSE pg_catalog.round(v_revenue / v_payment_count, 2) END,
      'by_payment_method', v_payment_methods, 'by_order_type', v_revenue_order_type),
    'daily_sales', v_daily, 'service_performance', v_services,
    'resource_utilization', v_inventory_movements, 'inventory_status', v_inventory_status,
    'queue_performance', v_queue, 'tarpaulin_production', v_tarpaulin);
END;
$function$;

REVOKE ALL ON FUNCTION public.record_tarpaulin_layout_revision(uuid,uuid,integer,text,text,text,bigint,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_tarpaulin_layout_revision(uuid,uuid,integer,text,text,text,bigint,text)
  TO service_role;
REVOKE ALL ON FUNCTION public.approve_tarpaulin_layout_revision(uuid,integer,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_tarpaulin_layout_revision(uuid,integer,text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.get_tarpaulin_order_artwork(uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_tarpaulin_order_artwork(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.guard_tarpaulin_artifact_mutation()
  FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.match_branch_admin_claim_credential(text,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.match_branch_admin_claim_credential(text,uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.throttle_branch_admin_claim_verification()
  TO swiftpress_registered_order_owner;
REVOKE ALL ON FUNCTION public.get_branch_admin_reports(date,date)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_reports(date,date)
  TO authenticated;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst,'reload schema';
COMMIT;
