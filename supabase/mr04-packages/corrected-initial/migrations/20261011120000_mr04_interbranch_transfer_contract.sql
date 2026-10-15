BEGIN;

ALTER TYPE public.inventory_transaction_type ADD VALUE 'transfer_dispatch';
ALTER TYPE public.inventory_transaction_type ADD VALUE 'transfer_receipt';
ALTER TYPE public.inventory_transaction_type ADD VALUE 'transfer_return';

COMMIT;
