-- Keep enum extension committed before dependent usage in the next migration.
BEGIN;
ALTER TYPE public.inventory_transaction_type ADD VALUE 'system_adjustment';
ALTER TYPE public.inventory_unit ADD VALUE 'bottle';
ALTER TYPE public.inventory_unit ADD VALUE 'pack';
ALTER TYPE public.inventory_unit ADD VALUE 'cartridge';
ALTER TYPE public.cost_item_type ADD VALUE 'folder_long';
ALTER TYPE public.cost_item_type ADD VALUE 'folder_short';
ALTER TYPE public.cost_item_type ADD VALUE 'expanding_envelope_long';
ALTER TYPE public.cost_item_type ADD VALUE 'expanding_envelope_short';
ALTER TYPE public.cost_item_type ADD VALUE 'brown_envelope_long';
ALTER TYPE public.cost_item_type ADD VALUE 'brown_envelope_short';
COMMIT;
