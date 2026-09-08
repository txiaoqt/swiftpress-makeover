BEGIN;

CREATE FUNCTION public.enforce_branch_admin_walk_in_payment_transition_integrity()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR OLD.order_id IS NULL
     OR OLD.method NOT IN ('cash', 'gcash_counter') THEN
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.submission_id IS DISTINCT FROM OLD.submission_id
     OR NEW.order_id IS DISTINCT FROM OLD.order_id
     OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
     OR NEW.method IS DISTINCT FROM OLD.method
     OR NEW.amount IS DISTINCT FROM OLD.amount
     OR NEW.provider IS DISTINCT FROM OLD.provider
     OR NEW.provider_reference IS DISTINCT FROM OLD.provider_reference
     OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
     OR NEW.failed_at IS DISTINCT FROM OLD.failed_at
     OR NEW.expires_at IS DISTINCT FROM OLD.expires_at
     OR NEW.metadata IS DISTINCT FROM OLD.metadata
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'SwiftPress Walk-in payment identity is immutable'
      USING ERRCODE = '55000';
  END IF;

  IF OLD.status IS DISTINCT FROM 'pending'
     OR OLD.paid_at IS NOT NULL
     OR NEW.status IS DISTINCT FROM 'successful'
     OR NEW.paid_at IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Walk-in payment transition is invalid'
      USING ERRCODE = '55000';
  END IF;

  IF NEW.paid_at < pg_catalog.statement_timestamp()
     OR NEW.paid_at > pg_catalog.clock_timestamp() THEN
    RAISE EXCEPTION 'SwiftPress Walk-in payment completion time is invalid'
      USING ERRCODE = '55000';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_branch_admin_walk_in_payment_transition_integrity()
FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER enforce_branch_admin_walk_in_payment_transition_integrity
BEFORE UPDATE ON public.payments
FOR EACH ROW
EXECUTE FUNCTION public.enforce_branch_admin_walk_in_payment_transition_integrity();

COMMIT;
