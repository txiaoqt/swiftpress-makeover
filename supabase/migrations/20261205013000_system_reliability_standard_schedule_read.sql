-- Read optimization only: preserve fairness, capacity, RLS, mutation authority and output.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE schedule_reliability_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE schedule_reliability_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE schedule_reliability_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid='public.get_branch_standard_queue_schedule()'::regprocedure)<>'4240ad2e6cbf4b795dae26996474d078'
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR (SELECT array_agg(enumlabel::text ORDER BY enumlabel) FROM pg_enum WHERE enumtypid='public.order_type'::regtype)<>ARRAY['registered','walk_in']::text[]
 THEN RAISE EXCEPTION 'Schedule read baseline requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.get_branch_standard_queue_schedule()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_in_use integer;
  v_streak integer := 0;
  v_recent record;
  v_entry jsonb;
  v_walkins jsonb;
  v_registered jsonb;
  v_walkin_index integer := 0;
  v_registered_index integer := 0;
  v_remaining integer;
  v_items jsonb := '[]'::jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id AND branch_record.is_active = true;
  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an active branch'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*) INTO v_in_use
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing' AND order_record.closed_at IS NULL;

  FOR v_recent IN
    SELECT order_record.order_type
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.processing_started_at IS NOT NULL
    ORDER BY order_record.processing_started_at DESC, order_record.id DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_streak := v_streak + 1;
  END LOOP;

  -- Materialize eligible waiting rows once under this statement snapshot.
  -- Keep each type in persisted FIFO order; selection below implements exactly
  -- the existing non-preemptive Walk-in / five-start Registered-turn policy.
  SELECT
    COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'order_id',queue_record.order_id,'service_code',order_record.service_code,'order_type',order_record.order_type
    ) ORDER BY queue_record.position,queue_record.id) FILTER(WHERE order_record.order_type='walk_in'),'[]'::jsonb),
    COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'order_id',queue_record.order_id,'service_code',order_record.service_code,'order_type',order_record.order_type
    ) ORDER BY queue_record.position,queue_record.id) FILTER(WHERE order_record.order_type='registered'),'[]'::jsonb)
  INTO v_walkins,v_registered
  FROM public.queue_entries AS queue_record
  JOIN public.orders AS order_record ON order_record.id=queue_record.order_id
  WHERE queue_record.branch_id=v_branch_id AND queue_record.queue_lane='standard'
    AND queue_record.removed_at IS NULL AND order_record.branch_id=v_branch_id
    AND order_record.queue_lane='standard' AND order_record.status='confirmed' AND order_record.closed_at IS NULL
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  v_remaining := pg_catalog.jsonb_array_length(v_walkins)+pg_catalog.jsonb_array_length(v_registered);
  FOR v_position IN 1..v_remaining LOOP
    IF (v_streak>=5 AND v_registered_index<pg_catalog.jsonb_array_length(v_registered))
      OR v_walkin_index>=pg_catalog.jsonb_array_length(v_walkins) THEN
      v_entry:=v_registered->v_registered_index;
      v_registered_index:=v_registered_index+1;
    ELSE
      v_entry:=v_walkins->v_walkin_index;
      v_walkin_index:=v_walkin_index+1;
    END IF;
    IF v_entry->>'order_id' IS NULL THEN
      RAISE EXCEPTION 'SwiftPress Standard queue schedule is incomplete' USING ERRCODE='22023';
    END IF;
    v_items:=v_items||pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'order_id',v_entry->>'order_id','service_code',v_entry->>'service_code','order_type',v_entry->>'order_type',
      'effective_position',v_position,'can_start_now',v_position=1 AND v_in_use<v_capacity,
      'start_block_reason',CASE WHEN v_position>1 THEN 'waiting_turn' WHEN v_in_use>=v_capacity THEN 'capacity_full' ELSE NULL END
    ));
    IF v_entry->>'order_type'='walk_in' THEN v_streak:=v_streak+1; ELSE v_streak:=0; END IF;
  END LOOP;

  RETURN pg_catalog.jsonb_build_object(
    'capacity', v_capacity, 'in_use', v_in_use,
    'available_slots', GREATEST(0, v_capacity - v_in_use),
    'items', v_items
  );
END;
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM schedule_reliability_members) UNION ALL (SELECT * FROM schedule_reliability_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM schedule_reliability_schema)
 OR EXISTS(SELECT 1 FROM schedule_reliability_functions old JOIN pg_proc p USING(oid) WHERE old.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
 THEN RAISE EXCEPTION 'Schedule read changed protected metadata' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
