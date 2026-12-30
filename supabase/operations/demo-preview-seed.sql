-- SwiftPress UI preview fixtures for the dedicated non-production Supabase project.
-- Run only through scripts/demo-preview-data.ps1. These rows are display fixtures,
-- not evidence of real customer payments, printing, release, or inventory activity.
BEGIN;
SELECT pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('swiftpress-demo-preview-v1'));

DO $seed$
DECLARE
  v_fixture constant text := 'swiftpress-demo-preview-v1';
  v_customer uuid;
  v_branch_admin uuid;
  v_super_admin uuid;
  v_branch uuid;
  v_inventory_item uuid;
  v_inventory_name text;
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_event uuid := 'a0000000-2026-4000-8000-000000000099';
BEGIN
  IF (SELECT count(*) FROM public.profiles WHERE role = 'customer' AND is_active AND full_name = 'Test Customer') <> 1
     OR (SELECT count(*) FROM public.profiles WHERE role = 'branch_admin' AND is_active AND full_name = 'Test Branch Admin') <> 1
     OR (SELECT count(*) FROM public.profiles WHERE role = 'super_admin' AND is_active AND full_name = 'Test Super Admin') <> 1 THEN
    RAISE EXCEPTION 'Demo fixture stopped: expected exactly one active test profile for each role.';
  END IF;
  SELECT id INTO v_customer FROM public.profiles
    WHERE role = 'customer' AND is_active AND full_name = 'Test Customer';
  SELECT id, branch_id INTO v_branch_admin, v_branch FROM public.profiles
    WHERE role = 'branch_admin' AND is_active AND full_name = 'Test Branch Admin';
  SELECT id INTO v_super_admin FROM public.profiles
    WHERE role = 'super_admin' AND is_active AND full_name = 'Test Super Admin';

  IF v_customer IS NULL OR v_branch_admin IS NULL OR v_super_admin IS NULL OR v_branch IS NULL THEN
    RAISE EXCEPTION 'Demo fixture stopped: expected the existing active Test Customer, Test Branch Admin, and Test Super Admin accounts.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.branches WHERE id = v_branch AND is_active) THEN
    RAISE EXCEPTION 'Demo fixture stopped: the test administrator branch is not active.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.orders
    WHERE order_reference LIKE 'SWP-DEMO-2026-%'
       OR id IN (
         'f0000000-2026-4000-8000-000000000001'::uuid,
         'f0000000-2026-4000-8000-000000000002'::uuid,
         'f0000000-2026-4000-8000-000000000003'::uuid,
         'f0000000-2026-4000-8000-000000000004'::uuid,
         'f0000000-2026-4000-8000-000000000005'::uuid
       )
  ) OR EXISTS (
    SELECT 1 FROM public.order_submissions
    WHERE id IN (
      'e0000000-2026-4000-8000-000000000001'::uuid,
      'e0000000-2026-4000-8000-000000000002'::uuid,
      'e0000000-2026-4000-8000-000000000003'::uuid,
      'e0000000-2026-4000-8000-000000000004'::uuid,
      'e0000000-2026-4000-8000-000000000005'::uuid
    )
  ) OR EXISTS (
    SELECT 1 FROM public.payments WHERE id IN (
      'c0000000-2026-4000-8000-000000000001'::uuid,
      'c0000000-2026-4000-8000-000000000002'::uuid,
      'c0000000-2026-4000-8000-000000000003'::uuid,
      'c0000000-2026-4000-8000-000000000004'::uuid,
      'c0000000-2026-4000-8000-000000000005'::uuid
    )
  ) OR EXISTS (
    SELECT 1 FROM public.notifications WHERE id IN (
      'b0000000-2026-4000-8000-000000000001'::uuid,
      'b0000000-2026-4000-8000-000000000002'::uuid,
      'b0000000-2026-4000-8000-000000000003'::uuid
    )
  ) THEN
    RAISE EXCEPTION 'Demo fixture already exists or its reserved IDs are occupied. Run the matching remover before reseeding.';
  END IF;

  SELECT id, display_name INTO v_inventory_item, v_inventory_name
  FROM public.inventory_items WHERE is_active ORDER BY display_name LIMIT 1;
  IF v_inventory_item IS NULL THEN
    RAISE EXCEPTION 'Demo fixture stopped: no active inventory catalog item is available for the notification preview.';
  END IF;

  -- Match the established rollback fixture convention. Triggers are disabled only
  -- for this transaction's synthetic rows and are restored before it commits.
  ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
  ALTER TABLE public.orders DISABLE TRIGGER USER;
  ALTER TABLE public.payments DISABLE TRIGGER USER;
  ALTER TABLE public.queue_entries DISABLE TRIGGER USER;

  INSERT INTO public.order_submissions (
    id, branch_id, customer_id, service_code, order_type, status, paper_size,
    quantity, total_pages, subtotal_amount, total_amount, calculation_snapshot,
    configuration_locked_at
  ) VALUES
    ('e0000000-2026-4000-8000-000000000001',v_branch,v_customer,'bw_print','registered','converted','a4',1,4,24,24,
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'service_code','bw_print','preview_only',true),v_now),
    ('e0000000-2026-4000-8000-000000000002',v_branch,v_customer,'colored_print','registered','converted','a4',1,8,160,160,
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'service_code','colored_print','preview_only',true),v_now),
    ('e0000000-2026-4000-8000-000000000003',v_branch,v_customer,'book_binding','registered','converted','a4',1,40,860,860,
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'service_code','book_binding','preview_only',true),v_now),
    ('e0000000-2026-4000-8000-000000000004',v_branch,v_customer,'photo_print','registered','converted',NULL,8,NULL,320,320,
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'service_code','photo_print','preview_only',true),v_now),
    ('e0000000-2026-4000-8000-000000000005',v_branch,v_customer,'tarpaulin_printing','registered','converted',NULL,1,1,2150,2150,
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'service_code','tarpaulin_printing','preview_only',true),v_now);

  INSERT INTO public.orders (
    id, order_reference, submission_id, branch_id, customer_id, service_code,
    order_type, status, queue_lane, quantity, paper_size, total_pages, total_amount,
    customer_display_name_snapshot, service_display_name_snapshot, pricing_snapshot,
    created_at, confirmed_at, processing_started_at, ready_at, completed_at
  ) VALUES
    ('f0000000-2026-4000-8000-000000000001','SWP-DEMO-2026-001','e0000000-2026-4000-8000-000000000001',v_branch,v_customer,'bw_print',
      'registered','confirmed','standard',1,'a4',4,24,'Test Customer','B&W Print',
      pg_catalog.jsonb_build_object('version',1,'swiftpress_demo_fixture',v_fixture,'service_code','bw_print','preview_only',true,
        'cost_items',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('description','DEMO B&W print','quantity',4,'unit_amount',6,'line_amount',24))),
      v_now-interval '30 minutes',v_now-interval '29 minutes',NULL,NULL,NULL),
    ('f0000000-2026-4000-8000-000000000002','SWP-DEMO-2026-002','e0000000-2026-4000-8000-000000000002',v_branch,v_customer,'colored_print',
      'registered','processing','standard',1,'a4',8,160,'Test Customer','Colored Print',
      pg_catalog.jsonb_build_object('version',1,'swiftpress_demo_fixture',v_fixture,'service_code','colored_print','preview_only',true,
        'cost_items',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('description','DEMO Colored print','quantity',8,'unit_amount',20,'line_amount',160))),
      v_now-interval '4 hours',v_now-interval '3 hours 50 minutes',v_now-interval '3 hours',NULL,NULL),
    ('f0000000-2026-4000-8000-000000000003','SWP-DEMO-2026-003','e0000000-2026-4000-8000-000000000003',v_branch,v_customer,'book_binding',
      'registered','ready_for_claiming','standard',1,'a4',40,860,'Test Customer','Book Binding',
      pg_catalog.jsonb_build_object('version',1,'swiftpress_demo_fixture',v_fixture,'service_code','book_binding','preview_only',true,
        'cost_items',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('description','DEMO Book Binding','quantity',1,'unit_amount',860,'line_amount',860))),
      v_now-interval '1 day',v_now-interval '23 hours 50 minutes',v_now-interval '23 hours',v_now-interval '22 hours',NULL),
    ('f0000000-2026-4000-8000-000000000004','SWP-DEMO-2026-004','e0000000-2026-4000-8000-000000000004',v_branch,v_customer,'photo_print',
      'registered','completed','standard',8,NULL,NULL,320,'Test Customer','Photo Print',
      pg_catalog.jsonb_build_object('version',1,'swiftpress_demo_fixture',v_fixture,'service_code','photo_print','preview_only',true,
        'photo_configuration',pg_catalog.jsonb_build_object('mode','loose_print','material','glossy'),
        'cost_items',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('description','DEMO Photo Print','quantity',8,'unit_amount',40,'line_amount',320))),
      v_now-interval '4 days',v_now-interval '3 days 23 hours 50 minutes',v_now-interval '3 days 23 hours',v_now-interval '3 days 22 hours',v_now-interval '3 days 21 hours');

  -- Fileless previews must never enter the production artwork queue.
  INSERT INTO public.orders (
    id, order_reference, submission_id, branch_id, customer_id, service_code,
    order_type, status, queue_lane, quantity, paper_size, total_pages, total_amount,
    customer_display_name_snapshot, service_display_name_snapshot, pricing_snapshot,
    created_at, confirmed_at, processing_started_at, ready_at, completed_at, closed_at, closure_actor, closure_reason
  ) VALUES
    ('f0000000-2026-4000-8000-000000000005','SWP-DEMO-2026-005','e0000000-2026-4000-8000-000000000005',v_branch,v_customer,'tarpaulin_printing',
      'registered','confirmed','tarpaulin',1,NULL,1,2150,'Test Customer','Tarpaulin Printing',
      pg_catalog.jsonb_build_object('version',1,'swiftpress_demo_fixture',v_fixture,'service_code','tarpaulin_printing','preview_only',true,
        'cost_items',pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('description','DEMO Tarpaulin Printing','quantity',1,'unit_amount',2150,'line_amount',2150))),
      v_now-interval '1 hour',v_now-interval '59 minutes',NULL,NULL,NULL,
      v_now-interval '58 minutes',v_branch_admin,'Demo preview only. No artwork supplied for production.');

  INSERT INTO public.payments (
    id, submission_id, order_id, branch_id, method, status, amount, provider,
    provider_reference, idempotency_key, paid_at, metadata
  ) VALUES
    ('c0000000-2026-4000-8000-000000000001','e0000000-2026-4000-8000-000000000001','f0000000-2026-4000-8000-000000000001',v_branch,'gcash_online','successful',24,'paymongo','SWP-DEMO-PAY-001','swiftpress-demo-preview-v1-pay-001',v_now-interval '29 minutes',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture)),
    ('c0000000-2026-4000-8000-000000000002','e0000000-2026-4000-8000-000000000002','f0000000-2026-4000-8000-000000000002',v_branch,'gcash_online','successful',160,'paymongo','SWP-DEMO-PAY-002','swiftpress-demo-preview-v1-pay-002',v_now-interval '3 hours 50 minutes',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture)),
    ('c0000000-2026-4000-8000-000000000003','e0000000-2026-4000-8000-000000000003','f0000000-2026-4000-8000-000000000003',v_branch,'gcash_online','successful',860,'paymongo','SWP-DEMO-PAY-003','swiftpress-demo-preview-v1-pay-003',v_now-interval '23 hours 50 minutes',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture)),
    ('c0000000-2026-4000-8000-000000000004','e0000000-2026-4000-8000-000000000004','f0000000-2026-4000-8000-000000000004',v_branch,'gcash_online','successful',320,'paymongo','SWP-DEMO-PAY-004','swiftpress-demo-preview-v1-pay-004',v_now-interval '3 days 23 hours 50 minutes',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture)),
    ('c0000000-2026-4000-8000-000000000005','e0000000-2026-4000-8000-000000000005','f0000000-2026-4000-8000-000000000005',v_branch,'gcash_online','successful',2150,'paymongo','SWP-DEMO-PAY-005','swiftpress-demo-preview-v1-pay-005',v_now-interval '59 minutes',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture));

  INSERT INTO public.queue_entries(id,order_id,branch_id,queue_lane,position,enqueued_at) VALUES
    ('d0000000-2026-4000-8000-000000000001','f0000000-2026-4000-8000-000000000001',v_branch,'standard',1,v_now-interval '29 minutes');

  INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at) VALUES
    ('f0000000-2026-4000-8000-000000000001',NULL,'confirmed','payment_gateway',NULL,'DEMO preview fixture',v_now-interval '29 minutes'),
    ('f0000000-2026-4000-8000-000000000002',NULL,'confirmed','payment_gateway',NULL,'DEMO preview fixture',v_now-interval '3 hours 50 minutes'),
    ('f0000000-2026-4000-8000-000000000002','confirmed','processing','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '3 hours'),
    ('f0000000-2026-4000-8000-000000000003',NULL,'confirmed','payment_gateway',NULL,'DEMO preview fixture',v_now-interval '23 hours 50 minutes'),
    ('f0000000-2026-4000-8000-000000000003','confirmed','processing','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '23 hours'),
    ('f0000000-2026-4000-8000-000000000003','processing','ready_for_claiming','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '22 hours'),
    ('f0000000-2026-4000-8000-000000000004',NULL,'confirmed','payment_gateway',NULL,'DEMO preview fixture',v_now-interval '3 days 23 hours 50 minutes'),
    ('f0000000-2026-4000-8000-000000000004','confirmed','processing','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '3 days 23 hours'),
    ('f0000000-2026-4000-8000-000000000004','processing','ready_for_claiming','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '3 days 22 hours'),
    ('f0000000-2026-4000-8000-000000000004','ready_for_claiming','completed','admin',v_branch_admin,'DEMO preview fixture',v_now-interval '3 days 21 hours'),
    ('f0000000-2026-4000-8000-000000000005',NULL,'confirmed','payment_gateway',NULL,'DEMO preview fixture',v_now-interval '59 minutes'),
    ('f0000000-2026-4000-8000-000000000005','confirmed','confirmed','admin',v_branch_admin,
      'Cancelled — Not Fulfilled; reason: Demo preview only. No artwork supplied for production.',v_now-interval '58 minutes');

  INSERT INTO public.notifications(id,customer_id,order_id,type,title,body,data,created_at) VALUES
    ('b0000000-2026-4000-8000-000000000001',v_customer,'f0000000-2026-4000-8000-000000000001','confirmed','DEMO: Order confirmed','Preview notice for SWP-DEMO-2026-001. This is sample data, not a real order.',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'order_reference','SWP-DEMO-2026-001'),v_now-interval '29 minutes'),
    ('b0000000-2026-4000-8000-000000000002',v_customer,'f0000000-2026-4000-8000-000000000003','ready_for_claiming','DEMO: Ready for claiming','Preview notice for SWP-DEMO-2026-003. This is sample data, not a real order.',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'order_reference','SWP-DEMO-2026-003'),v_now-interval '22 hours'),
    ('b0000000-2026-4000-8000-000000000003',v_customer,'f0000000-2026-4000-8000-000000000004','completed','DEMO: Order completed','Preview notice for SWP-DEMO-2026-004. This is sample data, not a real order.',pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'order_reference','SWP-DEMO-2026-004'),v_now-interval '3 days 21 hours');

  INSERT INTO public.staff_notifications(
    id,event_id,recipient_profile_id,branch_id,event_type,inventory_item_id,title,body,data,created_at
  ) VALUES
    ('a0000000-2026-4000-8000-000000000001',v_event,v_branch_admin,v_branch,'inventory_out_of_stock',v_inventory_item,
      'DEMO: Out-of-stock alert',v_inventory_name||' — preview notification only; no stock count was changed.',
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'inventory_item_name',v_inventory_name,'preview_only',true),v_now),
    ('a0000000-2026-4000-8000-000000000002',v_event,v_super_admin,v_branch,'inventory_out_of_stock',v_inventory_item,
      'DEMO: Out-of-stock alert',v_inventory_name||' — preview notification only; no stock count was changed.',
      pg_catalog.jsonb_build_object('swiftpress_demo_fixture',v_fixture,'inventory_item_name',v_inventory_name,'preview_only',true),v_now);

  ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
  ALTER TABLE public.payments ENABLE TRIGGER USER;
  ALTER TABLE public.orders ENABLE TRIGGER USER;
  ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
END;
$seed$;

COMMIT;
