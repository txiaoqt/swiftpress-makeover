BEGIN;

-- Re-establish only the legacy shared owner's pre-existing column contracts.
GRANT SELECT (id, default_minimum_threshold, is_active)
ON public.inventory_items TO swiftpress_function_owner;

GRANT INSERT (branch_id, inventory_item_id, minimum_threshold)
ON public.branch_inventory TO swiftpress_function_owner;

GRANT SELECT (
  id, submission_id, file_sequence, original_file_name,
  mime_type, extension, size_bytes, validation_status, deleted_at
)
ON public.order_files TO swiftpress_function_owner;

GRANT SELECT (id, role, branch_id, is_active)
ON public.profiles TO swiftpress_function_owner;
REVOKE SELECT (full_name)
ON public.profiles FROM swiftpress_function_owner;

COMMIT;
