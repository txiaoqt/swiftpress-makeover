BEGIN;
CREATE TEMP TABLE mr08_proc_before ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p WHERE oid IN ('public.confirm_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure,'public.get_branch_tarpaulin_queue()'::regprocedure,'public.start_next_tarpaulin_order(uuid)'::regprocedure,'public.swiftpress_tarpaulin_refresh_estimate(uuid)'::regprocedure);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.confirm_paymongo_payment(uuid,text,text,bigint,timestamp with time zone,text,boolean)'::regprocedure),chr(13),''))<>'c5f3819d62f67af335ff373806d2a2b5' THEN RAISE EXCEPTION 'Unexpected protected baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.confirm_paymongo_payment(p_payment_id uuid, p_checkout_session_id text, p_provider_payment_id text, p_amount_centavos bigint, p_paid_at timestamp with time zone, p_event_id text, p_livemode boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '60s'
AS $function$
DECLARE v_order_type public.order_type;v_customer_id uuid;v_guest_session_id uuid;v_service_code text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501';
  END IF;
  SELECT s.order_type,s.customer_id,s.guest_session_id,s.service_code
  INTO v_order_type,v_customer_id,v_guest_session_id,v_service_code
  FROM public.payments p JOIN public.order_submissions s ON s.id=p.submission_id
  WHERE p.id=p_payment_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_order_type='registered' AND v_customer_id IS NOT NULL AND v_guest_session_id IS NULL THEN
    RETURN public.confirm_registered_customer_paymongo_payment(p_payment_id,p_checkout_session_id,
      p_provider_payment_id,p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  ELSIF v_order_type='walk_in' AND v_customer_id IS NULL AND v_guest_session_id IS NOT NULL
        AND v_service_code IN ('book_binding','bw_print','colored_print','photo_print') THEN
    PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM public.payments WHERE id=p_payment_id) FOR UPDATE;
    IF EXISTS(SELECT 1 FROM public.payments WHERE id=p_payment_id AND status='successful') THEN
      RETURN public.swiftpress_mr08_record_excess(p_payment_id,p_checkout_session_id,p_provider_payment_id,
        p_amount_centavos,p_paid_at,p_event_id,p_livemode);
    END IF;
    RETURN public.confirm_guest_paymongo_payment(p_payment_id,p_checkout_session_id,
      p_provider_payment_id,p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;
  RAISE EXCEPTION 'SwiftPress payment actor identity is inconsistent' USING ERRCODE='55000';
END;
$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.get_branch_tarpaulin_queue()'::regprocedure),chr(13),''))<>'9f26fb6c787ef18ebd66200c3916b9d9' THEN RAISE EXCEPTION 'Unexpected protected baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.get_branch_tarpaulin_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
     AND waiting.status='confirmed' AND waiting.closed_at IS NULL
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
 WHERE o.closed_at IS NULL AND o.branch_id=branch AND o.service_code='tarpaulin_printing' AND o.queue_lane='tarpaulin' AND o.status IN ('confirmed','processing','ready_for_claiming');
 RETURN result;
END;$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.start_next_tarpaulin_order(uuid)'::regprocedure),chr(13),''))<>'f1b93c336ce273b1dd325637ff927777' THEN RAISE EXCEPTION 'Unexpected protected baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.start_next_tarpaulin_order(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE branch uuid; expected uuid; current_time_value timestamptz:=clock_timestamp();
BEGIN
 branch:=public.current_branch_id();
 IF branch IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN RAISE EXCEPTION 'Assigned Branch Admin required' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(branch::text||':tarpaulin',0));
 IF EXISTS(SELECT 1 FROM public.branches WHERE id=branch AND queue_paused) THEN RAISE EXCEPTION 'Branch queue is paused' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM public.orders WHERE branch_id=branch AND queue_lane='tarpaulin' AND status='processing' AND closed_at IS NULL) THEN
  RAISE EXCEPTION 'Tarpaulin lane already has a Processing order' USING ERRCODE='55000'; END IF;
 SELECT o.id INTO expected FROM public.orders o JOIN public.queue_entries q ON q.order_id=o.id
 WHERE o.branch_id=branch AND o.service_code='tarpaulin_printing' AND o.queue_lane='tarpaulin'
  AND o.status='confirmed' AND o.closed_at IS NULL AND q.removed_at IS NULL AND public.swiftpress_tarpaulin_production_ready(o.id)
 ORDER BY q.position,o.confirmed_at LIMIT 1 FOR UPDATE OF o,q;
 IF expected IS NULL OR expected<>p_order_id THEN RAISE EXCEPTION 'Only the next eligible Tarpaulin order may start Processing' USING ERRCODE='55000'; END IF;
 IF NOT public.swiftpress_tarpaulin_production_ready(expected) THEN RAISE EXCEPTION 'Approved production artwork unavailable' USING ERRCODE='55000'; END IF;
 PERFORM public.swiftpress_tarpaulin_inventory(expected);
 UPDATE public.orders SET status='processing',processing_started_at=current_time_value WHERE id=expected;
 UPDATE public.queue_entries SET removed_at=current_time_value,removal_reason='processing_started' WHERE order_id=expected AND removed_at IS NULL;
 INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
 VALUES(expected,'confirmed','processing','admin',public.current_profile_id(),'Tarpaulin production started',current_time_value);
 RETURN jsonb_build_object('order_id',expected,'status','processing');
END;$function$
;
DO $guard$ BEGIN IF md5(replace(pg_get_functiondef('public.swiftpress_tarpaulin_refresh_estimate(uuid)'::regprocedure),chr(13),''))<>'d82326bbf0adf2bc4bacae3ebf9adbd9' THEN RAISE EXCEPTION 'Unexpected protected baseline' USING ERRCODE='55000'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION public.swiftpress_tarpaulin_refresh_estimate(p_order_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE o public.orders%ROWTYPE; anchor timestamptz; reason text; seconds_min integer; seconds_max integer; win jsonb;
BEGIN
 SELECT * INTO o FROM public.orders WHERE closed_at IS NULL AND id=p_order_id AND service_code='tarpaulin_printing' AND status IN ('confirmed','processing');
 IF NOT FOUND THEN RETURN; END IF;
 win:=o.pricing_snapshot->'production_window';
 seconds_min:=(win->>'minimum_seconds')::integer;seconds_max:=(win->>'maximum_seconds')::integer;
 anchor:=o.confirmed_at;
 IF o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true' THEN
  SELECT tarpaulin_layout_revision_approved_at INTO anchor FROM public.order_files WHERE order_id=o.id AND deleted_at IS NULL;
  IF anchor IS NULL THEN reason:='Awaiting customer approval of revised artwork'; END IF;
 END IF;
 IF reason IS NULL AND EXISTS(SELECT 1 FROM public.branches WHERE id=o.branch_id AND queue_paused) THEN reason:='branch_queue_paused'; END IF;
 IF seconds_min IS NULL OR seconds_min<0 OR seconds_max IS NULL OR seconds_max<seconds_min THEN reason:='Tarpaulin production-window configuration unavailable'; END IF;
 INSERT INTO public.order_estimates(order_id,branch_id,queue_lane,calculation_mode,status,job_duration_seconds,earliest_ready_at,latest_ready_at,unavailable_reason,calculation_snapshot)
 VALUES(o.id,o.branch_id,'tarpaulin','production_window',CASE WHEN reason IS NULL THEN 'available'::public.estimate_status ELSE 'unavailable'::public.estimate_status END,
  coalesce(seconds_max,0),CASE WHEN reason IS NULL THEN anchor+make_interval(secs=>seconds_min) END,
  CASE WHEN reason IS NULL THEN anchor+make_interval(secs=>seconds_max) END,reason,win||jsonb_build_object('anchor',anchor))
 ON CONFLICT(order_id) DO UPDATE SET status=EXCLUDED.status,job_duration_seconds=EXCLUDED.job_duration_seconds,
  earliest_ready_at=EXCLUDED.earliest_ready_at,latest_ready_at=EXCLUDED.latest_ready_at,unavailable_reason=EXCLUDED.unavailable_reason,
  calculation_snapshot=EXCLUDED.calculation_snapshot,calculated_at=clock_timestamp();
END;$function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN IF EXISTS(SELECT 1 FROM mr08_proc_before b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata) THEN RAISE EXCEPTION 'Protected metadata changed' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
