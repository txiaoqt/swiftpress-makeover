-- Run with scripts/demo-finishing-stock.ps1 only. No ledger deletion.
BEGIN;
SET LOCAL lock_timeout = '5s';
DO $fixture$
DECLARE
  action constant text := '__ACTION__';
  branch constant uuid := '3a03a01f-1d96-45b3-911b-17788043f920';
  marker constant text := 'SwiftPress demo finishing v1';
  amount constant integer := 25;
  actor uuid;
  item record;
  last_entry public.inventory_transactions%ROWTYPE;
  request uuid;
  seen integer := 0;
  changed integer := 0;
BEGIN
  IF action NOT IN ('seed','remove') OR NOT EXISTS (
    SELECT FROM public.branches WHERE id=branch AND name='SwiftPress Test Branch' AND is_active
  ) THEN RAISE EXCEPTION 'Invalid action or test branch'; END IF;
  SELECT u.id INTO STRICT actor FROM auth.users u JOIN public.profiles p ON p.id=u.id
    WHERE u.email='swiftpress.superadmin@example.com' AND p.is_active AND p.role='super_admin';
  PERFORM set_config('request.jwt.claim.sub',actor::text,true);
  FOR item IN
    SELECT i.id,i.code,b.quantity_on_hand FROM public.inventory_items i
    JOIN public.branch_inventory b ON b.inventory_item_id=i.id AND b.branch_id=branch
    WHERE i.code IN ('folder_short','folder_long','expanding_envelope_short','expanding_envelope_long',
                     'brown_envelope_short','brown_envelope_long')
      AND i.is_active AND i.base_unit='piece'
    ORDER BY i.id FOR UPDATE OF b
  LOOP
    seen := seen + 1;
    SELECT * INTO last_entry FROM public.inventory_transactions
      WHERE branch_id=branch AND inventory_item_id=item.id
      ORDER BY created_at DESC,id DESC LIMIT 1;
    IF last_entry.reason = marker || ' seed' AND last_entry.performed_by=actor
       AND last_entry.transaction_type='manual_restock' AND last_entry.quantity_before=0
       AND last_entry.quantity_delta=amount AND item.quantity_on_hand=amount THEN
      IF action='seed' THEN CONTINUE; END IF;
    ELSE
      IF EXISTS (SELECT FROM public.inventory_transactions t
        WHERE t.branch_id=branch AND t.inventory_item_id=item.id AND t.reason=marker || ' seed'
        AND NOT EXISTS (SELECT FROM public.inventory_transactions r
          WHERE r.branch_id=branch AND r.inventory_item_id=item.id AND r.created_at>t.created_at
          AND r.reason=marker || ' remove' AND r.performed_by=actor AND r.quantity_delta=-amount))
      THEN RAISE EXCEPTION 'Stock changed after demo seed for %. Reconcile before removal.',item.code; END IF;
      IF action='remove' THEN CONTINUE; END IF;
      IF item.quantity_on_hand<>0 THEN RAISE EXCEPTION 'Expected empty test balance for %',item.code; END IF;
    END IF;
    request := gen_random_uuid();
    SET LOCAL ROLE authenticated;
    IF action='seed' THEN
      PERFORM public.restock_physical_inventory_unit(branch,item.id,'piece',amount,request,marker || ' seed');
    ELSE
      PERFORM public.adjust_physical_inventory_unit(branch,item.id,'piece',amount,request,marker || ' remove','decrease');
    END IF;
    RESET ROLE;
    IF NOT EXISTS (SELECT FROM public.inventory_transactions WHERE branch_id=branch AND inventory_item_id=item.id
      AND performed_by=actor AND idempotency_key=request::text AND reason=marker || ' ' || action
      AND quantity_after=(CASE WHEN action='seed' THEN amount ELSE 0 END))
    THEN RAISE EXCEPTION 'Unexpected demo movement for %',item.code; END IF;
    changed := changed+1;
  END LOOP;
  IF seen<>6 OR changed NOT IN (0,6) THEN RAISE EXCEPTION 'Incomplete demo batch. Nothing applied.'; END IF;
END
$fixture$;
SELECT i.code,b.quantity_on_hand FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
 WHERE b.branch_id='3a03a01f-1d96-45b3-911b-17788043f920'
 AND i.code ~ '^(folder|expanding_envelope|brown_envelope)_(short|long)$' ORDER BY i.code;
COMMIT;
