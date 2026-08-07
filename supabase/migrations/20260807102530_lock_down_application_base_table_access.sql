BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Authentication-safe application base-table access lockdown.
--
-- This migration establishes a fail-closed direct-access
-- boundary for the exact 40 approved SwiftPress application
-- tables before browser authentication is connected.
--
-- PUBLIC, anon, and authenticated receive no direct table
-- privilege on any SwiftPress application base table.
--
-- This migration intentionally does not:
--   - enable or disable Row Level Security
--   - create or modify RLS policies
--   - modify function EXECUTE privileges
--   - modify swiftpress_function_owner privileges
--   - modify service_role privileges
--   - modify sequence privileges
--   - alter default privileges
--   - create, alter, or drop database objects
--   - modify any committed migration or permanent test
-- ============================================================

REVOKE ALL PRIVILEGES
ON TABLE
  public.branches,
  public.profiles,
  public.shop_settings,
  public.services,
  public.coverage_tiers,
  public.photo_print_options,
  public.finishing_options,
  public.inventory_items,
  public.document_print_rates,
  public.book_binding_rates,
  public.photo_print_rates,
  public.finishing_rates,
  public.tarpaulin_settings,
  public.tarpaulin_sizes,
  public.tarpaulin_materials,
  public.tarpaulin_rates,
  public.tarpaulin_addon_options,
  public.tarpaulin_addon_rates,
  public.etc_baselines,
  public.guest_sessions,
  public.order_submissions,
  public.orders,
  public.order_files,
  public.submission_finishing_items,
  public.submission_tarpaulin_details,
  public.submission_tarpaulin_addons,
  public.file_analyses,
  public.file_page_analyses,
  public.submission_cost_items,
  public.payments,
  public.queue_entries,
  public.order_estimates,
  public.order_status_history,
  public.claim_tokens,
  public.release_records,
  public.notifications,
  public.push_subscriptions,
  public.branch_inventory,
  public.inventory_usage_rules,
  public.inventory_transactions
FROM PUBLIC, anon, authenticated;

COMMIT;