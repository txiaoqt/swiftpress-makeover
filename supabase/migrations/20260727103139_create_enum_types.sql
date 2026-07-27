BEGIN;

-- ============================================================
-- SWIFTPRESS ENUM TYPES
-- Phase 2 - Database Architecture
-- These values represent fixed system states and classifications.
-- ============================================================

-- ------------------------------------------------------------
-- USER AND ORGANIZATION
-- ------------------------------------------------------------

CREATE TYPE public.user_role AS ENUM (
  'customer',
  'super_admin',
  'branch_admin'
);

-- ------------------------------------------------------------
-- PRINTING AND ORDER CLASSIFICATION
-- ------------------------------------------------------------

CREATE TYPE public.paper_size AS ENUM (
  'short',
  'long',
  'a4'
);

CREATE TYPE public.order_type AS ENUM (
  'registered',
  'walk_in'
);

CREATE TYPE public.order_status AS ENUM (
  'pending',
  'confirmed',
  'processing',
  'ready_for_claiming',
  'completed'
);

-- ------------------------------------------------------------
-- WALK-IN GUEST SESSION
-- ------------------------------------------------------------

CREATE TYPE public.guest_session_status AS ENUM (
  'open',
  'anchored',
  'terminated'
);

CREATE TYPE public.guest_session_termination_reason AS ENUM (
  'submission_timeout',
  'order_completed',
  'fallback_timeout'
);

-- ------------------------------------------------------------
-- PRE-ORDER SUBMISSION
-- ------------------------------------------------------------

CREATE TYPE public.submission_status AS ENUM (
  'draft',
  'processing',
  'ready_for_review',
  'payment_pending',
  'converted',
  'expired'
);

-- ------------------------------------------------------------
-- PHOTO PRINT
-- ------------------------------------------------------------

CREATE TYPE public.photo_option_category AS ENUM (
  'package',
  'loose_print',
  'studio_display_only'
);

CREATE TYPE public.photo_material AS ENUM (
  'glossy',
  'matte'
);

-- ------------------------------------------------------------
-- FINISHING OPTIONS
-- ------------------------------------------------------------

CREATE TYPE public.finishing_charging_basis AS ENUM (
  'per_copy',
  'manual_quantity',
  'per_selected_piece'
);

-- ------------------------------------------------------------
-- ETC CONFIGURATION
-- ------------------------------------------------------------

CREATE TYPE public.etc_baseline_type AS ENUM (
  'service_per_page',
  'service_setup',
  'finishing'
);

-- ------------------------------------------------------------
-- BOOK BINDING
-- ------------------------------------------------------------

CREATE TYPE public.book_binding_block_policy AS ENUM (
  'started_block',
  'completed_block'
);

-- ------------------------------------------------------------
-- FILE STORAGE AND AUTOMATED FILE ANALYSIS
-- ------------------------------------------------------------

CREATE TYPE public.storage_scope AS ENUM (
  'registered',
  'walk_in_temporary'
);

CREATE TYPE public.file_validation_status AS ENUM (
  'pending',
  'valid',
  'invalid'
);

CREATE TYPE public.analysis_status AS ENUM (
  'queued',
  'processing',
  'completed',
  'failed'
);

-- ------------------------------------------------------------
-- COST BREAKDOWN
-- ------------------------------------------------------------

CREATE TYPE public.cost_item_type AS ENUM (
  'document_page',
  'book_binding_base',
  'book_binding_additional_pages',
  'book_binding_cover_surcharge',
  'photo_package',
  'photo_loose_print',
  'staple',
  'folder',
  'lamination'
);

-- ------------------------------------------------------------
-- PAYMENT
-- ------------------------------------------------------------

CREATE TYPE public.payment_method AS ENUM (
  'cash',
  'gcash_counter',
  'gcash_online'
);

CREATE TYPE public.payment_status AS ENUM (
  'pending',
  'successful',
  'failed',
  'expired'
);

-- ------------------------------------------------------------
-- ESTIMATED TIME OF COMPLETION
-- ------------------------------------------------------------

CREATE TYPE public.estimate_status AS ENUM (
  'available',
  'unavailable'
);

-- ------------------------------------------------------------
-- CLAIM TOKEN
-- ------------------------------------------------------------

CREATE TYPE public.claim_token_status AS ENUM (
  'active',
  'invalidated'
);

CREATE TYPE public.claim_token_invalidation_reason AS ENUM (
  'regenerated',
  'order_completed'
);

-- ------------------------------------------------------------
-- ORDER RELEASE
-- ------------------------------------------------------------

CREATE TYPE public.release_action_type AS ENUM (
  'order_released',
  'token_regenerated'
);

CREATE TYPE public.verification_method AS ENUM (
  'qr_scan',
  'pin_entry'
);

-- ------------------------------------------------------------
-- CUSTOMER NOTIFICATIONS
-- ------------------------------------------------------------

CREATE TYPE public.notification_type AS ENUM (
  'confirmed',
  'ready_for_claiming',
  'completed'
);

-- ------------------------------------------------------------
-- INVENTORY
-- ------------------------------------------------------------

CREATE TYPE public.inventory_unit AS ENUM (
  'sheet',
  'ream',
  'piece',
  'set',
  'page_yield_unit',
  'unit'
);

CREATE TYPE public.inventory_consumption_basis AS ENUM (
  'per_printed_page',
  'per_printed_piece',
  'per_copy',
  'per_order',
  'per_selected_item',
  'per_package'
);

CREATE TYPE public.inventory_transaction_type AS ENUM (
  'automatic_deduction',
  'manual_restock',
  'manual_adjustment'
);

COMMIT;