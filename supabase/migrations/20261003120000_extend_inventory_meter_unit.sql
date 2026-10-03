-- Enum values must commit before the dependent physical-unit correction.
ALTER TYPE public.inventory_unit ADD VALUE IF NOT EXISTS 'meter';
