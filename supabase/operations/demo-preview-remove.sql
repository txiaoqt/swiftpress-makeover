-- Remove only the rows created by demo-preview-seed.sql.
-- Do not run this against any project other than the dedicated non-production target.
BEGIN;
SELECT pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('swiftpress-demo-preview-v1'));

DO $remove$
DECLARE
  v_orders uuid[] := ARRAY[
    'f0000000-2026-4000-8000-000000000001'::uuid,
    'f0000000-2026-4000-8000-000000000002'::uuid,
    'f0000000-2026-4000-8000-000000000003'::uuid,
    'f0000000-2026-4000-8000-000000000004'::uuid,
    'f0000000-2026-4000-8000-000000000005'::uuid
  ];
  v_submissions uuid[] := ARRAY[
    'e0000000-2026-4000-8000-000000000001'::uuid,
    'e0000000-2026-4000-8000-000000000002'::uuid,
    'e0000000-2026-4000-8000-000000000003'::uuid,
    'e0000000-2026-4000-8000-000000000004'::uuid,
    'e0000000-2026-4000-8000-000000000005'::uuid
  ];
  v_payments uuid[] := ARRAY[
    'c0000000-2026-4000-8000-000000000001'::uuid,
    'c0000000-2026-4000-8000-000000000002'::uuid,
    'c0000000-2026-4000-8000-000000000003'::uuid,
    'c0000000-2026-4000-8000-000000000004'::uuid,
    'c0000000-2026-4000-8000-000000000005'::uuid
  ];
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.orders
  WHERE id = ANY(v_orders)
    AND order_reference LIKE 'SWP-DEMO-2026-%'
    AND pricing_snapshot->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1';
  IF v_count NOT IN (0,5) THEN
    RAISE EXCEPTION 'Demo cleanup stopped: the fixture order set is incomplete or has changed. No rows were removed.';
  END IF;
  IF v_count = 0 THEN
    IF EXISTS (SELECT 1 FROM public.order_submissions WHERE id = ANY(v_submissions))
       OR EXISTS (SELECT 1 FROM public.order_status_history WHERE order_id = ANY(v_orders))
       OR EXISTS (SELECT 1 FROM public.payments WHERE id = ANY(v_payments)) THEN
      RAISE EXCEPTION 'Demo cleanup stopped: orphaned fixture rows remain without the complete marked order set.';
    END IF;
    RAISE NOTICE 'Demo fixture is already absent.';
    RETURN;
  END IF;
  IF EXISTS (SELECT 1 FROM public.inventory_transactions WHERE order_id = ANY(v_orders)) THEN
    RAISE EXCEPTION 'Demo cleanup stopped: a demo order has an inventory-ledger movement. The ledger and stock were preserved for review.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.release_records WHERE order_id = ANY(v_orders)) THEN
    RAISE EXCEPTION 'Demo cleanup stopped: a demo order has a release record. The release audit was preserved for review.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files WHERE order_id = ANY(v_orders) OR submission_id = ANY(v_submissions)) THEN
    RAISE EXCEPTION 'Demo cleanup stopped: demo orders now have file records. Remove their private Storage objects first, then review the fixture before retrying.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.orders WHERE id = ANY(v_orders)
      AND pricing_snapshot->>'swiftpress_demo_fixture' IS DISTINCT FROM 'swiftpress-demo-preview-v1'
  ) THEN
    RAISE EXCEPTION 'Demo cleanup stopped: one of the reserved orders no longer carries the fixture marker.';
  END IF;
  IF (SELECT count(*) FROM public.order_submissions
      WHERE id = ANY(v_submissions)
        AND calculation_snapshot->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1') <> 5 THEN
    RAISE EXCEPTION 'Demo cleanup stopped: the five source submissions are not all marked preview rows.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.payments
    WHERE (order_id = ANY(v_orders) OR submission_id = ANY(v_submissions))
      AND NOT (
        id = ANY(v_payments)
        AND metadata->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1'
        AND provider_reference LIKE 'SWP-DEMO-PAY-%'
      )
  ) OR (SELECT count(*) FROM public.payments
        WHERE id = ANY(v_payments)
          AND metadata->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1'
          AND provider_reference LIKE 'SWP-DEMO-PAY-%') <> 5 THEN
    RAISE EXCEPTION 'Demo cleanup stopped: payment evidence does not match all five marked preview payments.';
  END IF;

  DELETE FROM public.notifications
    WHERE order_id = ANY(v_orders)
       OR id IN (
         'b0000000-2026-4000-8000-000000000001'::uuid,
         'b0000000-2026-4000-8000-000000000002'::uuid,
         'b0000000-2026-4000-8000-000000000003'::uuid
       );
  DELETE FROM public.staff_notifications
    WHERE event_id = 'a0000000-2026-4000-8000-000000000099'::uuid
      AND data->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1';
  DELETE FROM public.queue_entries WHERE order_id = ANY(v_orders);

  -- Only the five explicitly marked preview orders are affected. Restore the
  -- append-only triggers before commit so normal application protections remain on.
  ALTER TABLE public.order_status_history DISABLE TRIGGER prevent_append_only_mutation;
  DELETE FROM public.order_status_history WHERE order_id = ANY(v_orders);
  ALTER TABLE public.order_status_history ENABLE TRIGGER prevent_append_only_mutation;

  DELETE FROM public.claim_tokens WHERE order_id = ANY(v_orders);
  DELETE FROM public.order_estimates WHERE order_id = ANY(v_orders);
  ALTER TABLE public.payments DISABLE TRIGGER USER;
  DELETE FROM public.payments
    WHERE id = ANY(v_payments)
      AND metadata->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1'
      AND provider_reference LIKE 'SWP-DEMO-PAY-%';
  ALTER TABLE public.payments ENABLE TRIGGER USER;
  DELETE FROM public.orders WHERE id = ANY(v_orders)
    AND order_reference LIKE 'SWP-DEMO-2026-%'
    AND pricing_snapshot->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1';
  DELETE FROM public.order_submissions WHERE id = ANY(v_submissions)
    AND calculation_snapshot->>'swiftpress_demo_fixture' = 'swiftpress-demo-preview-v1';
END;
$remove$;

COMMIT;
