BEGIN;

CREATE POLICY order_files_operations_owner_select
ON public.order_files FOR SELECT TO swiftpress_registered_order_owner
USING (
  order_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.orders AS order_record
    WHERE order_record.id = order_files.order_id
      AND public.is_branch_admin_for(order_record.branch_id)
  )
);

COMMIT;
