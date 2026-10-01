-- Additive Tarpaulin integration correction. Applied migrations remain immutable.
BEGIN;

GRANT SELECT (validation_message) ON public.order_files TO swiftpress_function_owner;
GRANT swiftpress_function_owner,swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE,SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_registered_order_owner;

SET ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_upload_context(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_file_count integer;
  v_files jsonb;
  v_pending_removals jsonb;

  v_next_file_sequence integer;
  v_next_storage_object_name text;
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress upload-context read requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- The existing protected-owner order_submissions SELECT policy
  -- makes another customer's Registered submission invisible.
  --
  -- Missing and other-customer submissions therefore share the
  -- same externally observable result.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts upload-context reads'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  -- This is a read-only context operation.
  --
  -- Do not add FOR UPDATE or FOR SHARE. Storage admission and
  -- active-file registration remain the authoritative write-time
  -- revalidation boundaries.
  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission branch does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is inactive'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes,
    service_record.allowed_extensions,
    service_record.allowed_mime_types
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes,
    v_allowed_extensions,
    v_allowed_mime_types
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code =
      v_service_code
    AND service_record.allows_registered_orders = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission service is inactive or does not allow Registered-Customer ordering'
      USING ERRCODE = '55000';
  END IF;

  -- Return only active file metadata to the customer-facing
  -- context.
  --
  -- Deleted rows remain internally visible to the protected
  -- owner so that an occupied UNIQUE(submission_id,file_sequence)
  -- slot is never accidentally proposed again.
  SELECT
    (
      count(*) FILTER (
        WHERE file_record.deleted_at IS NULL
      )
    )::integer,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'id',
          file_record.id,
          'file_sequence',
          file_record.file_sequence,
          'original_file_name',
          file_record.original_file_name,
          'mime_type',
          file_record.mime_type,
          'extension',
          file_record.extension,
          'size_bytes',
          file_record.size_bytes,
          'validation_status',
          file_record.validation_status,
          'validation_message',
          file_record.validation_message
        )
        ORDER BY file_record.file_sequence
      ) FILTER (
        WHERE file_record.deleted_at IS NULL
      ),
      '[]'::jsonb
    )
  INTO
    v_file_count,
    v_files
  FROM public.order_files AS file_record
  WHERE file_record.submission_id =
    p_submission_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id',f.id,'file_sequence',f.file_sequence,
    'original_file_name',f.original_file_name) ORDER BY f.file_sequence),'[]'::jsonb)
  INTO v_pending_removals FROM public.order_files f
  WHERE f.submission_id=p_submission_id AND f.deleted_at IS NOT NULL
    AND f.deletion_reason='customer_removed_before_proceed';
  IF pg_catalog.jsonb_array_length(v_pending_removals)>0 THEN
    v_next_file_sequence:=NULL;
    v_next_storage_object_name:=NULL;
  ELSE
  -- Select the lowest currently unoccupied physical file slot.
  --
  -- This intentionally does not use MAX(file_sequence) + 1.
  -- A caller may already have an occupied later slot, and the
  -- UNIQUE(submission_id,file_sequence) contract means only an
  -- actually unused slot is safe to propose.
  SELECT slot_record.file_sequence
  INTO v_next_file_sequence
  FROM pg_catalog.generate_series(
    1,
    v_maximum_files::integer
  ) AS slot_record(file_sequence)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.order_files AS occupied_file
    WHERE occupied_file.submission_id =
        p_submission_id
      AND occupied_file.file_sequence =
        slot_record.file_sequence
  )
  ORDER BY slot_record.file_sequence
  LIMIT 1;

  IF v_next_file_sequence IS NOT NULL THEN
    v_next_storage_object_name :=
      pg_catalog.format(
        'registered/%s/%s/%s',
        v_customer_id,
        p_submission_id,
        v_next_file_sequence
      );
  ELSE
    v_next_storage_object_name := NULL;
  END IF;
  END IF;

  RETURN jsonb_build_object(
    'submission_id',
    p_submission_id,
    'branch_id',
    v_branch_id,
    'service_code',
    v_service_code,
    'branch_locked',
    v_branch_locked_at IS NOT NULL,
    'maximum_files',
    v_maximum_files,
    'maximum_file_size_bytes',
    v_maximum_file_size_bytes,
    'allowed_extensions',
    v_allowed_extensions,
    'allowed_mime_types',
    v_allowed_mime_types,
    'file_count',
    v_file_count,
    'can_upload_more',
    v_next_file_sequence IS NOT NULL,
    'next_file_sequence',
    v_next_file_sequence,
    'next_storage_object_name',
    v_next_storage_object_name,
    'pending_removals',
    v_pending_removals,
    'files',
    v_files
  );
END;
$function$;

RESET ROLE;
SET ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_branch_tarpaulin_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE branch uuid; result jsonb;
BEGIN
 branch:=public.current_branch_id();
 IF branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'Assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 WITH ranked AS (
   SELECT q_waiting.order_id,
     pg_catalog.row_number() OVER (
       PARTITION BY waiting.branch_id
       ORDER BY q_waiting.position,waiting.confirmed_at,waiting.id
     )::integer AS display_position
   FROM public.orders waiting
   JOIN public.queue_entries q_waiting ON q_waiting.order_id=waiting.id
     AND q_waiting.removed_at IS NULL
   WHERE waiting.branch_id=branch
     AND waiting.service_code='tarpaulin_printing'
     AND waiting.queue_lane='tarpaulin'
     AND waiting.status='confirmed'
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',o.id,'order_reference',o.order_reference,'customer_name',o.customer_display_name_snapshot,
  'status',o.status,'position',ranked.display_position,'artwork',public.get_tarpaulin_order_artwork(o.id),
  'estimate',jsonb_build_object('status',CASE WHEN b.queue_paused THEN 'unavailable' ELSE e.status::text END,
   'earliest_ready_at',CASE WHEN NOT b.queue_paused THEN e.earliest_ready_at END,'latest_ready_at',CASE WHEN NOT b.queue_paused THEN e.latest_ready_at END,
   'unavailable_reason',CASE WHEN b.queue_paused THEN 'branch_queue_paused' ELSE e.unavailable_reason END),
  'inventory',(SELECT coalesce(jsonb_agg(jsonb_build_object('code',x->>'inventory_item_code','required_units',x->'required_units',
   'available_units',coalesce(i.quantity_on_hand,0),'sufficient',coalesce(i.quantity_on_hand,0)>=(x->>'required_units')::numeric)),'[]')
   FROM jsonb_array_elements(o.pricing_snapshot->'inventory_usage') x LEFT JOIN public.branch_inventory i
    ON i.branch_id=o.branch_id AND i.inventory_item_id=(x->>'inventory_item_id')::uuid))
  ORDER BY CASE o.status WHEN 'processing' THEN 0 ELSE 1 END,q.position NULLS LAST,o.confirmed_at),'[]') INTO result
 FROM public.orders o JOIN public.branches b ON b.id=o.branch_id
 LEFT JOIN public.queue_entries q ON q.order_id=o.id AND q.removed_at IS NULL
 LEFT JOIN ranked ON ranked.order_id=o.id
 LEFT JOIN public.order_estimates e ON e.order_id=o.id
 WHERE o.branch_id=branch AND o.service_code='tarpaulin_printing' AND o.queue_lane='tarpaulin' AND o.status IN ('confirmed','processing','ready_for_claiming');
 RETURN result;
END;$fn$;

CREATE FUNCTION public.get_tarpaulin_revision_recording_state(
  p_order_id uuid,p_object_path text
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path=pg_catalog AS $function$
DECLARE v_version integer; v_path text; v_eligible boolean;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted revision gateway required' USING ERRCODE='42501';
  END IF;
  IF p_order_id IS NULL OR p_object_path IS NULL OR p_object_path NOT LIKE
    'tarpaulin-revisions/'||p_order_id::text||'/%' THEN
    RAISE EXCEPTION 'Tarpaulin revision state unavailable' USING ERRCODE='P0002';
  END IF;
  SELECT f.tarpaulin_layout_revision_version,f.tarpaulin_layout_revision_object_path,
    (o.status='confirmed'
      AND o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true'
      AND f.tarpaulin_layout_revision_approved_at IS NULL
      AND EXISTS(SELECT 1 FROM public.payments p
        WHERE p.order_id=o.id AND p.status='successful'))
  INTO v_version,v_path,v_eligible
  FROM public.orders o
  JOIN public.order_files f ON f.order_id=o.id AND f.deleted_at IS NULL
  WHERE o.id=p_order_id AND o.service_code='tarpaulin_printing'
    AND o.order_type='registered' AND o.queue_lane='tarpaulin';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tarpaulin revision state unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN pg_catalog.jsonb_build_object(
    'version',v_version,'object_path',v_path,
    'recording_eligible',v_eligible,
    'is_canonical',coalesce(v_path=p_object_path,false)
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.get_tarpaulin_revision_recording_state(uuid,text)
  FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_tarpaulin_revision_recording_state(uuid,text)
  TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_registered_order_owner;
REVOKE swiftpress_function_owner,swiftpress_registered_order_owner FROM postgres;
COMMIT;
