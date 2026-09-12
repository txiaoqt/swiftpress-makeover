-- Recalculate Standard estimates when an assigned branch pauses or resumes its queue.
-- Tarpaulin pause handling remains independent and unchanged.

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.refresh_standard_estimates_after_queue_pause_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.queue_paused IS DISTINCT FROM OLD.queue_paused THEN
    PERFORM public.swiftpress_recalculate_standard_estimates(NEW.id);
  END IF;
  RETURN NEW;
END;
$function$;

RESET ROLE;

ALTER FUNCTION public.refresh_standard_estimates_after_queue_pause_change()
  OWNER TO swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_queue_pause_change()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER refresh_standard_estimates_after_queue_pause_change
AFTER UPDATE OF queue_paused ON public.branches
FOR EACH ROW
EXECUTE FUNCTION public.refresh_standard_estimates_after_queue_pause_change();

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst, 'reload schema';
