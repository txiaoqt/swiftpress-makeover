BEGIN;

-- DB-1B is additive.  The Registered payment finalizer and the Branch Admin
-- Walk-in cash/counter confirmation boundary remain the existing authorities.
GRANT swiftpress_registered_order_owner, swiftpress_function_owner TO postgres
WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public
TO swiftpress_registered_order_owner, swiftpress_function_owner;

-- The protected Guest payment owner needs the existing session anchor and no
-- direct guest_sessions authority.
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.anchor_guest_session(uuid)
TO swiftpress_registered_order_owner;
RESET ROLE;

-- Guest-only, trusted-server RLS surfaces.  Each predicate retains the four
-- approved Walk-in services and excludes Registered rows and Tarpaulin.
CREATE POLICY order_submissions_guest_payment_owner_select
ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in'
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND status = 'payment_pending'
  AND configuration_locked_at IS NOT NULL
);

CREATE POLICY order_submissions_guest_payment_owner_update
ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND status = 'payment_pending' AND configuration_locked_at IS NOT NULL
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND status = 'payment_pending' AND configuration_locked_at IS NOT NULL
  AND expires_at > pg_catalog.clock_timestamp()
);

CREATE POLICY submission_cost_items_guest_payment_owner_select
ON public.submission_cost_items FOR SELECT TO swiftpress_registered_order_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = submission_cost_items.submission_id
    AND public.swiftpress_is_service_role_request()
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND submission_record.status = 'payment_pending'
    AND submission_record.configuration_locked_at IS NOT NULL
));

CREATE POLICY payments_guest_payment_owner_all
ON public.payments FOR ALL TO swiftpress_registered_order_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = payments.submission_id
    AND public.swiftpress_is_service_role_request()
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND submission_record.status = 'payment_pending'
    AND submission_record.configuration_locked_at IS NOT NULL
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.order_submissions AS submission_record
  WHERE submission_record.id = payments.submission_id
    AND payments.branch_id = submission_record.branch_id
    AND public.swiftpress_is_service_role_request()
    AND submission_record.order_type = 'walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.guest_session_id IS NOT NULL
    AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND submission_record.status = 'payment_pending'
    AND submission_record.configuration_locked_at IS NOT NULL
));

CREATE POLICY orders_guest_payment_owner_select
ON public.orders FOR SELECT TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND queue_lane = 'standard'
  AND status IN ('pending','confirmed','processing','ready_for_claiming','completed')
);

CREATE POLICY orders_guest_payment_owner_insert
ON public.orders FOR INSERT TO swiftpress_registered_order_owner
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND queue_lane = 'standard' AND status = 'pending'
  AND confirmed_at IS NULL
);

CREATE POLICY orders_guest_payment_owner_update
ON public.orders FOR UPDATE TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND queue_lane = 'standard' AND status = 'pending'
)
WITH CHECK (
  public.swiftpress_is_service_role_request()
  AND order_type = 'walk_in' AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND service_code IN ('book_binding','bw_print','colored_print','photo_print')
  AND queue_lane = 'standard' AND status = 'confirmed'
  AND confirmed_at IS NOT NULL
);

CREATE POLICY order_files_guest_payment_owner_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (
  storage_scope = 'walk_in_temporary' AND deleted_at IS NULL
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND public.swiftpress_is_service_role_request()
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
      AND submission_record.status = 'payment_pending'
      AND submission_record.configuration_locked_at IS NOT NULL
  )
);

CREATE POLICY order_files_guest_payment_owner_update
ON public.order_files FOR UPDATE TO swiftpress_registered_order_owner
USING (
  storage_scope = 'walk_in_temporary' AND deleted_at IS NULL
  AND order_id IS NULL
  AND EXISTS (
    SELECT 1 FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND public.swiftpress_is_service_role_request()
      AND submission_record.order_type = 'walk_in'
      AND submission_record.customer_id IS NULL
      AND submission_record.guest_session_id IS NOT NULL
      AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
      AND submission_record.status = 'payment_pending'
      AND submission_record.configuration_locked_at IS NOT NULL
  )
)
WITH CHECK (
  storage_scope = 'walk_in_temporary' AND deleted_at IS NULL
  AND order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_files.order_id
      AND order_record.submission_id = order_files.submission_id
      AND order_record.order_type = 'walk_in'
      AND order_record.customer_id IS NULL
      AND order_record.guest_session_id IS NOT NULL
      AND order_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
      AND order_record.status IN ('pending','confirmed')
      AND order_record.queue_lane = 'standard'
  )
);

CREATE POLICY order_status_history_guest_payment_owner_select
ON public.order_status_history FOR SELECT TO swiftpress_registered_order_owner
USING (EXISTS (
  SELECT 1 FROM public.orders AS order_record
  WHERE order_record.id = order_status_history.order_id
    AND public.swiftpress_is_service_role_request()
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.guest_session_id IS NOT NULL
    AND order_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
));

CREATE POLICY order_status_history_guest_payment_owner_insert
ON public.order_status_history FOR INSERT TO swiftpress_registered_order_owner
WITH CHECK (EXISTS (
  SELECT 1 FROM public.orders AS order_record
  WHERE order_record.id = order_status_history.order_id
    AND public.swiftpress_is_service_role_request()
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.guest_session_id IS NOT NULL
    AND order_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
));

CREATE POLICY queue_entries_guest_payment_owner_all
ON public.queue_entries FOR ALL TO swiftpress_registered_order_owner
USING (EXISTS (
  SELECT 1 FROM public.orders AS order_record
  WHERE order_record.id = queue_entries.order_id
    AND public.swiftpress_is_service_role_request()
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.guest_session_id IS NOT NULL
    AND order_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND order_record.status IN ('pending','confirmed') AND order_record.queue_lane = 'standard'
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.orders AS order_record
  WHERE order_record.id = queue_entries.order_id
    AND public.swiftpress_is_service_role_request()
    AND order_record.order_type = 'walk_in'
    AND order_record.customer_id IS NULL
    AND order_record.guest_session_id IS NOT NULL
    AND order_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND order_record.status = 'confirmed' AND order_record.queue_lane = 'standard'
));

SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.select_guest_payment_engine(
  p_session_id uuid, p_branch_id uuid, p_submission_id uuid,
  p_method public.payment_method
)
RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog SET statement_timeout = '60s'
AS $function$
DECLARE
  v_submission public.order_submissions%ROWTYPE;
  v_payment public.payments%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_service_name text;
  v_pricing_snapshot jsonb;
  v_anchor jsonb;
  v_pending_count integer;
  v_history_count integer;
  v_file_count integer;
BEGIN
  IF p_session_id IS NULL OR p_branch_id IS NULL OR p_submission_id IS NULL
     OR p_method IS NULL OR NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest payment input is invalid' USING ERRCODE='22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('guest-payment:' || p_submission_id::text, 0)
  );

  SELECT submission_record.* INTO v_submission
  FROM public.order_submissions AS submission_record
  JOIN public.services AS service_record ON service_record.code=submission_record.service_code
  WHERE submission_record.id=p_submission_id
    AND submission_record.guest_session_id=p_session_id
    AND submission_record.branch_id=p_branch_id
    AND submission_record.order_type='walk_in'
    AND submission_record.customer_id IS NULL
    AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND submission_record.status='payment_pending'
    AND submission_record.configuration_locked_at IS NOT NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
    AND submission_record.total_amount>0
    AND submission_record.calculation_snapshot->>'locked_total_amount'=submission_record.total_amount::text
    AND service_record.is_active AND service_record.allows_walk_in_orders
  FOR UPDATE OF submission_record;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Guest submission is not eligible for payment' USING ERRCODE='55000';
  END IF;

  SELECT display_name INTO v_service_name FROM public.services
  WHERE code=v_submission.service_code AND is_active AND allows_walk_in_orders;
  v_pricing_snapshot := v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
    'cost_items', COALESCE((
      SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
      FROM public.submission_cost_items AS item
      WHERE item.submission_id=v_submission.id
    ), '[]'::jsonb)
  );
  IF v_service_name IS NULL OR v_pricing_snapshot->'cost_items'='[]'::jsonb THEN
    RAISE EXCEPTION 'SwiftPress Guest order snapshot dependencies are unavailable' USING ERRCODE='55000';
  END IF;

  SELECT * INTO v_order FROM public.orders
  WHERE submission_id=v_submission.id FOR UPDATE;
  IF NOT FOUND THEN
    v_order.id:=pg_catalog.gen_random_uuid();
    v_order.order_reference:='ORD-'||pg_catalog.to_char(pg_catalog.clock_timestamp(),'YYYY')||'-'||
      pg_catalog.upper(pg_catalog.substr(pg_catalog.replace(v_order.id::text,'-',''),1,8));
    INSERT INTO public.orders(
      id,order_reference,submission_id,branch_id,customer_id,guest_session_id,
      service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,
      total_amount,uses_provisional_configuration,customer_display_name_snapshot,
      service_display_name_snapshot,pricing_snapshot
    ) VALUES(
      v_order.id,v_order.order_reference,v_submission.id,v_submission.branch_id,NULL,
      v_submission.guest_session_id,v_submission.service_code,'walk_in','pending','standard',
      v_submission.quantity,v_submission.paper_size,v_submission.total_pages,
      v_submission.total_amount,v_submission.uses_provisional_configuration,
      'Walk-in Customer',v_service_name,v_pricing_snapshot
    ) RETURNING * INTO v_order;
    INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at)
    VALUES(v_order.id,NULL,'pending','system','Guest established canonical Pending Walk-in order',v_order.created_at);
  ELSE
    IF v_order.branch_id IS DISTINCT FROM v_submission.branch_id
       OR v_order.customer_id IS NOT NULL
       OR v_order.guest_session_id IS DISTINCT FROM v_submission.guest_session_id
       OR v_order.service_code IS DISTINCT FROM v_submission.service_code
       OR v_order.order_type<>'walk_in' OR v_order.status<>'pending'
       OR v_order.queue_lane<>'standard'
       OR v_order.quantity IS DISTINCT FROM v_submission.quantity
       OR v_order.paper_size IS DISTINCT FROM v_submission.paper_size
       OR v_order.total_pages IS DISTINCT FROM v_submission.total_pages
       OR v_order.total_amount IS DISTINCT FROM v_submission.total_amount
       OR v_order.uses_provisional_configuration IS DISTINCT FROM v_submission.uses_provisional_configuration
       OR v_order.customer_display_name_snapshot<>'Walk-in Customer'
       OR v_order.service_display_name_snapshot IS DISTINCT FROM v_service_name
       OR v_order.pricing_snapshot IS DISTINCT FROM v_pricing_snapshot
       OR v_order.confirmed_at IS NOT NULL THEN
      RAISE EXCEPTION 'SwiftPress canonical Pending Walk-in order is inconsistent' USING ERRCODE='55000';
    END IF;
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_history_count
  FROM public.order_status_history
  WHERE order_id=v_order.id AND from_status IS NULL AND to_status='pending' AND actor_type='system';
  IF v_history_count<>1 THEN
    RAISE EXCEPTION 'SwiftPress canonical Pending Walk-in order history is inconsistent' USING ERRCODE='55000';
  END IF;
  IF EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=v_order.id) THEN
    RAISE EXCEPTION 'SwiftPress Pending Walk-in order cannot already be queued' USING ERRCODE='55000';
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_file_count FROM public.order_files
  WHERE submission_id=v_submission.id AND deleted_at IS NULL;
  IF v_file_count=0 OR EXISTS(
    SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
      AND deleted_at IS NULL AND order_id IS NOT NULL AND order_id<>v_order.id
  ) THEN
    RAISE EXCEPTION 'SwiftPress canonical production file linkage is inconsistent' USING ERRCODE='55000';
  END IF;
  UPDATE public.order_files SET order_id=v_order.id
  WHERE submission_id=v_submission.id AND deleted_at IS NULL AND order_id IS NULL;
  IF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
    AND deleted_at IS NULL AND order_id IS DISTINCT FROM v_order.id) THEN
    RAISE EXCEPTION 'SwiftPress canonical production file linkage is incomplete' USING ERRCODE='55000';
  END IF;

  SELECT pg_catalog.count(*)::integer INTO v_pending_count
  FROM public.payments WHERE submission_id=v_submission.id AND status='pending';
  IF v_pending_count>1 THEN
    RAISE EXCEPTION 'SwiftPress Guest payment lifecycle is inconsistent' USING ERRCODE='55000';
  END IF;
  SELECT * INTO v_payment FROM public.payments
  WHERE submission_id=v_submission.id AND status='pending'
  ORDER BY created_at DESC LIMIT 1 FOR UPDATE;
  IF FOUND AND v_payment.method<>p_method THEN
    UPDATE public.payments SET status='expired',expires_at=pg_catalog.clock_timestamp(),
      order_id=NULL,metadata=COALESCE(metadata,'{}'::jsonb)||
        pg_catalog.jsonb_build_object('expired_reason','payment_method_changed')
    WHERE id=v_payment.id;
    v_payment:=NULL;
  END IF;
  IF v_payment.id IS NULL THEN
    INSERT INTO public.payments(submission_id,order_id,branch_id,method,amount,provider,idempotency_key,metadata)
    VALUES(v_submission.id,v_order.id,v_submission.branch_id,p_method,v_submission.total_amount,
      CASE WHEN p_method='gcash_online' THEN 'paymongo' END,
      CASE WHEN p_method='gcash_online' THEN 'paymongo-checkout:' ELSE 'guest-payment:' END||
        v_submission.id::text||':'||p_method::text||':'||pg_catalog.gen_random_uuid()::text,
      CASE WHEN p_method='gcash_online' THEN pg_catalog.jsonb_build_object('provider_api_version','v2') ELSE '{}'::jsonb END)
    RETURNING * INTO v_payment;
  ELSIF v_payment.order_id IS DISTINCT FROM v_order.id
     OR v_payment.branch_id IS DISTINCT FROM v_submission.branch_id
     OR v_payment.amount IS DISTINCT FROM v_submission.total_amount
     OR (p_method='gcash_online' AND v_payment.provider IS DISTINCT FROM 'paymongo')
     OR (p_method<>'gcash_online' AND v_payment.provider IS NOT NULL) THEN
    RAISE EXCEPTION 'SwiftPress pending Guest payment is inconsistent' USING ERRCODE='55000';
  END IF;

  v_anchor:=public.anchor_guest_session(v_submission.guest_session_id);
  IF v_anchor->>'status' IS DISTINCT FROM 'anchored' OR v_anchor->>'fallback_expires_at' IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest session could not be anchored' USING ERRCODE='55000';
  END IF;
  UPDATE public.order_submissions
  SET expires_at=(v_anchor->>'fallback_expires_at')::timestamptz
  WHERE id=v_submission.id AND status='payment_pending';

  RETURN pg_catalog.jsonb_build_object(
    'payment_id',v_payment.id,'submission_id',v_submission.id,'submission_status',v_submission.status,
    'service_code',v_submission.service_code,'service_display_name',v_service_name,
    'method',v_payment.method,'payment_status',v_payment.status,'amount',v_payment.amount,
    'amount_centavos',(v_payment.amount*100)::bigint,'currency','PHP','provider',v_payment.provider,
    'provider_reference',v_payment.provider_reference,'idempotency_key',v_payment.idempotency_key,
    'checkout_url',v_payment.metadata->>'checkout_url','order_id',v_order.id,
    'order_reference',v_order.order_reference,'order_status',v_order.status
  );
END;
$function$;

CREATE FUNCTION public.get_guest_payment_state_engine(
  p_session_id uuid,p_branch_id uuid,p_submission_id uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_result jsonb;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest payment state requires the trusted server boundary' USING ERRCODE='42501';
  END IF;
  SELECT pg_catalog.jsonb_build_object(
    'submission_id',s.id,'submission_status',s.status,'service_code',s.service_code,
    'total_amount',s.total_amount,'payment_id',p.id,'payment_method',p.method,
    'payment_status',p.status,'provider_reference',p.provider_reference,
    'checkout_url',p.metadata->>'checkout_url','order_id',o.id,
    'order_reference',o.order_reference,'order_status',o.status
  ) INTO v_result
  FROM public.order_submissions s
  JOIN public.services v ON v.code=s.service_code
  LEFT JOIN public.orders o ON o.submission_id=s.id
  LEFT JOIN LATERAL(
    SELECT x.* FROM public.payments x
    WHERE x.submission_id=s.id AND (x.order_id=o.id OR x.status='pending')
    ORDER BY (x.order_id=o.id) DESC,x.created_at DESC LIMIT 1
  ) p ON true
  WHERE s.id=p_submission_id AND s.guest_session_id=p_session_id AND s.branch_id=p_branch_id
    AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND s.status='payment_pending' AND s.configuration_locked_at IS NOT NULL
    AND s.expires_at>pg_catalog.clock_timestamp() AND v.is_active AND v.allows_walk_in_orders;
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest payment state is unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE FUNCTION public.attach_guest_paymongo_checkout_engine(
  p_session_id uuid,p_branch_id uuid,p_payment_id uuid,
  p_checkout_session_id text,p_checkout_url text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
AS $function$
DECLARE v_payment public.payments%ROWTYPE;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress Guest checkout requires the trusted server boundary' USING ERRCODE='42501';
  END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$'
     OR p_checkout_url!~'^https://checkout[.]paymongo[.]com/' THEN
    RAISE EXCEPTION 'SwiftPress received an invalid PayMongo checkout response' USING ERRCODE='22023';
  END IF;
  SELECT payment_record.* INTO v_payment
  FROM public.payments payment_record
  JOIN public.order_submissions submission_record ON submission_record.id=payment_record.submission_id
  JOIN public.orders order_record ON order_record.id=payment_record.order_id
  WHERE payment_record.id=p_payment_id AND payment_record.status='pending'
    AND payment_record.method='gcash_online' AND payment_record.provider='paymongo'
    AND submission_record.id=order_record.submission_id
    AND submission_record.guest_session_id=p_session_id AND submission_record.branch_id=p_branch_id
    AND submission_record.order_type='walk_in' AND submission_record.customer_id IS NULL
    AND submission_record.service_code IN ('book_binding','bw_print','colored_print','photo_print')
    AND submission_record.status='payment_pending' AND submission_record.configuration_locked_at IS NOT NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp()
    AND order_record.status='pending' AND order_record.queue_lane='standard'
  FOR UPDATE OF payment_record;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  IF v_payment.provider_reference IS NULL THEN
    IF COALESCE(v_payment.metadata,'{}'::jsonb)?'checkout_url'
       OR COALESCE(v_payment.metadata,'{}'::jsonb)?'checkout_attached_at' THEN
      RAISE EXCEPTION 'SwiftPress Guest checkout attachment is inconsistent' USING ERRCODE='55000';
    END IF;
    UPDATE public.payments SET provider_reference=p_checkout_session_id,
      metadata=COALESCE(metadata,'{}'::jsonb)||pg_catalog.jsonb_build_object(
        'checkout_url',p_checkout_url,'checkout_attached_at',pg_catalog.clock_timestamp())
    WHERE id=v_payment.id RETURNING * INTO v_payment;
  ELSIF v_payment.provider_reference=p_checkout_session_id
        AND v_payment.metadata->>'checkout_url'=p_checkout_url
        AND pg_catalog.jsonb_typeof(v_payment.metadata->'checkout_attached_at')='string'
        AND pg_catalog.btrim(v_payment.metadata->>'checkout_attached_at')<>'' THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'SwiftPress Guest checkout attachment is inconsistent' USING ERRCODE='55000';
  END IF;
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,
    'provider_reference',v_payment.provider_reference,
    'checkout_url',v_payment.metadata->>'checkout_url');
END;
$function$;

CREATE FUNCTION public.confirm_guest_paymongo_payment(
  p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,
  p_amount_centavos bigint,p_paid_at timestamptz,p_event_id text,p_livemode boolean
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_submission public.order_submissions%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_queue_position integer;
  v_history_count integer;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation requires the trusted gateway boundary' USING ERRCODE='42501';
  END IF;
  IF p_checkout_session_id!~'^cs_[A-Za-z0-9]+$'
     OR p_provider_payment_id!~'^pay_[A-Za-z0-9]+$'
     OR p_amount_centavos<=0 OR p_paid_at IS NULL
     OR p_event_id IS NULL OR pg_catalog.btrim(p_event_id)='' THEN
    RAISE EXCEPTION 'SwiftPress PayMongo confirmation payload is invalid' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress payment attempt is unavailable' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v_submission FROM public.order_submissions WHERE id=v_payment.submission_id FOR UPDATE;
  IF v_payment.status='successful' THEN
    SELECT * INTO v_order FROM public.orders WHERE id=v_payment.order_id;
  ELSE
    SELECT * INTO v_order FROM public.orders WHERE id=v_payment.order_id FOR UPDATE;
  END IF;

  IF v_submission.id IS NULL OR v_order.id IS NULL
     OR v_submission.order_type<>'walk_in' OR v_submission.customer_id IS NOT NULL
     OR v_submission.guest_session_id IS NULL
     OR v_submission.service_code NOT IN ('book_binding','bw_print','colored_print','photo_print')
     OR v_submission.status<>'payment_pending' OR v_submission.configuration_locked_at IS NULL
     OR v_submission.branch_id IS DISTINCT FROM v_payment.branch_id
     OR v_order.submission_id IS DISTINCT FROM v_submission.id
     OR v_order.branch_id IS DISTINCT FROM v_submission.branch_id
     OR v_order.guest_session_id IS DISTINCT FROM v_submission.guest_session_id
     OR v_order.customer_id IS NOT NULL OR v_order.order_type<>'walk_in'
     OR v_order.service_code IS DISTINCT FROM v_submission.service_code
     OR v_order.queue_lane<>'standard' OR v_order.total_amount IS DISTINCT FROM v_submission.total_amount
     OR v_order.quantity IS DISTINCT FROM v_submission.quantity
     OR v_order.paper_size IS DISTINCT FROM v_submission.paper_size
     OR v_order.total_pages IS DISTINCT FROM v_submission.total_pages
     OR v_order.uses_provisional_configuration IS DISTINCT FROM v_submission.uses_provisional_configuration
     OR v_order.customer_display_name_snapshot<>'Walk-in Customer'
     OR v_order.service_display_name_snapshot IS DISTINCT FROM
       (SELECT display_name FROM public.services WHERE code=v_submission.service_code AND is_active)
     OR v_order.pricing_snapshot IS DISTINCT FROM (
       v_submission.calculation_snapshot || pg_catalog.jsonb_build_object(
         'cost_items', COALESCE((
           SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(item) ORDER BY item.id)
           FROM public.submission_cost_items AS item
           WHERE item.submission_id=v_submission.id
         ),'[]'::jsonb)
       )
     )
     OR v_payment.amount IS DISTINCT FROM v_submission.total_amount
     OR (v_payment.amount*100)::bigint<>p_amount_centavos
     OR v_payment.method<>'gcash_online' OR v_payment.provider<>'paymongo'
     OR v_payment.provider_reference IS DISTINCT FROM p_checkout_session_id THEN
    RAISE EXCEPTION 'SwiftPress locked Guest transaction does not match the provider payment' USING ERRCODE='55000';
  END IF;

  IF v_payment.status='successful' THEN
    SELECT pg_catalog.count(*)::integer INTO v_history_count FROM public.order_status_history
    WHERE order_id=v_order.id AND from_status='pending' AND to_status='confirmed'
      AND actor_type='payment_gateway';
    IF v_order.status NOT IN ('confirmed','processing','ready_for_claiming','completed')
       OR v_order.confirmed_at IS DISTINCT FROM p_paid_at
       OR v_payment.paid_at IS DISTINCT FROM p_paid_at
       OR v_payment.metadata->>'provider_payment_id' IS DISTINCT FROM p_provider_payment_id
       OR v_payment.metadata->>'provider_event_id' IS DISTINCT FROM p_event_id
       OR (v_payment.metadata->>'livemode')::boolean IS DISTINCT FROM p_livemode
       OR v_history_count<>1 THEN
      RAISE EXCEPTION 'SwiftPress finalized Guest payment is inconsistent' USING ERRCODE='55000';
    END IF;
    RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order.id,
      'order_reference',v_order.order_reference,'status','successful','already_finalized',true);
  END IF;
  IF v_payment.status<>'pending' OR v_order.status<>'pending'
     OR v_order.confirmed_at IS NOT NULL OR v_payment.paid_at IS NOT NULL
     OR EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=v_order.id)
     OR EXISTS(SELECT 1 FROM public.order_status_history WHERE order_id=v_order.id
       AND from_status='pending' AND to_status='confirmed')
     OR (SELECT pg_catalog.count(*) FROM public.order_status_history
         WHERE order_id=v_order.id AND from_status IS NULL
           AND to_status='pending' AND actor_type='system')<>1
     OR NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
       AND deleted_at IS NULL AND order_id=v_order.id)
     OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_submission.id
       AND deleted_at IS NULL AND order_id IS DISTINCT FROM v_order.id) THEN
    RAISE EXCEPTION 'SwiftPress pending Guest transaction is inconsistent' USING ERRCODE='55000';
  END IF;

  UPDATE public.orders SET status='confirmed',confirmed_at=p_paid_at
  WHERE id=v_order.id AND status='pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest order changed concurrently' USING ERRCODE='40001'; END IF;
  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,reason,changed_at)
  VALUES(v_order.id,'pending','confirmed','payment_gateway','Authoritative PayMongo payment confirmation',p_paid_at);
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_submission.branch_id::text||':standard',0));
  SELECT COALESCE(pg_catalog.max(position),0)+1 INTO v_queue_position
  FROM public.queue_entries WHERE branch_id=v_submission.branch_id
    AND queue_lane='standard' AND removed_at IS NULL;
  INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
  VALUES(v_order.id,v_submission.branch_id,'standard',v_queue_position,p_paid_at);
  UPDATE public.payments SET status='successful',paid_at=p_paid_at,
    metadata=COALESCE(metadata,'{}'::jsonb)||pg_catalog.jsonb_build_object(
      'provider_payment_id',p_provider_payment_id,'provider_event_id',p_event_id,
      'livemode',p_livemode,'verified_at',pg_catalog.clock_timestamp())
  WHERE id=v_payment.id AND status='pending';
  PERFORM public.swiftpress_recalculate_standard_estimates(v_submission.branch_id);
  RETURN pg_catalog.jsonb_build_object('payment_id',v_payment.id,'order_id',v_order.id,
    'order_reference',v_order.order_reference,'status','successful','already_finalized',false);
END;
$function$;

CREATE FUNCTION public.confirm_paymongo_payment(
  p_payment_id uuid,p_checkout_session_id text,p_provider_payment_id text,
  p_amount_centavos bigint,p_paid_at timestamptz,p_event_id text,p_livemode boolean
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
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
    RETURN public.confirm_guest_paymongo_payment(p_payment_id,p_checkout_session_id,
      p_provider_payment_id,p_amount_centavos,p_paid_at,p_event_id,p_livemode);
  END IF;
  RAISE EXCEPTION 'SwiftPress payment actor identity is inconsistent' USING ERRCODE='55000';
END;
$function$;

REVOKE ALL ON FUNCTION
  public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method),
  public.get_guest_payment_state_engine(uuid,uuid,uuid),
  public.attach_guest_paymongo_checkout_engine(uuid,uuid,uuid,text,text),
  public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean),
  public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION
  public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method),
  public.get_guest_payment_state_engine(uuid,uuid,uuid),
  public.attach_guest_paymongo_checkout_engine(uuid,uuid,uuid,text,text)
TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION
  public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean),
  public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)
TO service_role;

RESET ROLE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.select_guest_payment(
  p_session_id uuid,p_access_token text,p_submission_id uuid,p_method public.payment_method
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
AS $function$
DECLARE v_access jsonb;v_branch_id uuid;
BEGIN
  v_access:=public.validate_guest_access_token(p_session_id,p_access_token);
  v_branch_id:=(v_access->>'branch_id')::uuid;
  RETURN public.select_guest_payment_engine(p_session_id,v_branch_id,p_submission_id,p_method);
END;
$function$;

CREATE FUNCTION public.get_guest_payment_state(
  p_session_id uuid,p_access_token text,p_submission_id uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $function$
DECLARE v_access jsonb;v_branch_id uuid;
BEGIN
  v_access:=public.validate_guest_access_token(p_session_id,p_access_token);
  v_branch_id:=(v_access->>'branch_id')::uuid;
  RETURN public.get_guest_payment_state_engine(p_session_id,v_branch_id,p_submission_id);
END;
$function$;

CREATE FUNCTION public.attach_guest_paymongo_checkout(
  p_session_id uuid,p_access_token text,p_payment_id uuid,
  p_checkout_session_id text,p_checkout_url text
)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path=pg_catalog SET statement_timeout='60s'
AS $function$
DECLARE v_access jsonb;v_branch_id uuid;
BEGIN
  v_access:=public.validate_guest_access_token(p_session_id,p_access_token);
  v_branch_id:=(v_access->>'branch_id')::uuid;
  RETURN public.attach_guest_paymongo_checkout_engine(p_session_id,v_branch_id,p_payment_id,
    p_checkout_session_id,p_checkout_url);
END;
$function$;

REVOKE ALL ON FUNCTION
  public.select_guest_payment(uuid,text,uuid,public.payment_method),
  public.get_guest_payment_state(uuid,text,uuid),
  public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)
FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION
  public.select_guest_payment(uuid,text,uuid,public.payment_method),
  public.get_guest_payment_state(uuid,text,uuid),
  public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)
TO service_role;

RESET ROLE;
REVOKE ALL PRIVILEGES ON TABLE
  public.order_submissions,
  public.order_files,
  public.submission_cost_items,
  public.payments,
  public.orders,
  public.order_status_history,
  public.queue_entries
FROM PUBLIC,anon,authenticated,service_role;
REVOKE CREATE ON SCHEMA public
FROM swiftpress_registered_order_owner,swiftpress_function_owner;
REVOKE swiftpress_registered_order_owner,swiftpress_function_owner FROM postgres;

NOTIFY pgrst,'reload schema';
COMMIT;
