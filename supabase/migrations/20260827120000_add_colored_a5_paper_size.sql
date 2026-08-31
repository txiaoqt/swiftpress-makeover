-- A5 is a service-gated capability for approved optional Colored paper stocks.
-- Service-specific configuration functions continue to reject A5 elsewhere.
ALTER TYPE public.paper_size ADD VALUE IF NOT EXISTS 'a5';
