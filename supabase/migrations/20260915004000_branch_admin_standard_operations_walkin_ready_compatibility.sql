BEGIN;

CREATE FUNCTION public.suppress_registered_notification_for_walk_in_ready()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.customer_id IS NULL
     AND NEW.order_id IS NOT NULL
     AND NEW.type = 'ready_for_claiming'
     AND public.current_user_role() = 'branch_admin'
     AND EXISTS (
       SELECT 1
       FROM public.orders AS order_record
       WHERE order_record.id = NEW.order_id
         AND order_record.branch_id = public.current_branch_id()
         AND order_record.order_type = 'walk_in'
         AND order_record.customer_id IS NULL
         AND order_record.guest_session_id IS NOT NULL
         AND order_record.queue_lane = 'standard'
         AND order_record.status = 'ready_for_claiming'
         AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     ) THEN
    RETURN NULL;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.suppress_registered_notification_for_walk_in_ready()
FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER suppress_registered_notification_for_walk_in_ready
BEFORE INSERT ON public.notifications
FOR EACH ROW
EXECUTE FUNCTION public.suppress_registered_notification_for_walk_in_ready();

COMMENT ON FUNCTION public.suppress_registered_notification_for_walk_in_ready() IS
  'Suppresses only the impossible Registered-customer Ready notification for canonical assigned-branch Walk-in Standard orders.';

NOTIFY pgrst, 'reload schema';

COMMIT;
