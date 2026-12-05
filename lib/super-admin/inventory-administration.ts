import 'server-only'

import { requireSuperAdmin } from '../auth/super-admin'
import { parseBottleAccounting, parsePackageAccounting, parseThresholdIntent, type PackageAccounting, type BottleAccounting, type ThresholdIntent } from '../inventory/unit-presentation'
import { parsePhotoPaperAccounting, type PhotoPaperAccounting } from '../inventory/photo-paper'
import { parsePhysicalPackageDetails, type PhysicalPackageDetails } from '../inventory/stock-presentation'

export type InventoryBranch = { id: string; name: string; address: string; is_active: boolean }
export type StockStatus = 'in_stock' | 'low_stock' | 'out_of_stock'
export type InventoryBalance = {
  branch_id: string; branch_name: string; branch_is_active: boolean
  inventory_item_id: string; code: string; display_name: string; category: string
  base_unit: string; reporting_unit: string | null; units_per_reporting_unit: number
  unit_contract_version?: 1; item_is_active: boolean; item_is_provisional: boolean
  quantity_on_hand: number; minimum_threshold: number; is_low_stock: boolean; stock_status: StockStatus
  logical_bottles?: BottleAccounting; logical_packages?: PackageAccounting | null; threshold_intent?: ThresholdIntent
  logical_photo_paper?: PhotoPaperAccounting; physical_package_details?: PhysicalPackageDetails
}
export type InventorySummary = {
  branch_count: number; balance_row_count: number; active_item_balance_count: number
  low_stock_count: number; out_of_stock_count: number
}
export type InventorySnapshot = {
  selected_branch_id: string | null; branches: InventoryBranch[]
  items: InventoryBalance[]; summary: InventorySummary
}
export type InventoryTransaction = {
  id: number; branch_id: string; branch_name: string; inventory_item_id: string
  item_display_name: string; item_code: string; base_unit: string
  transaction_type: 'automatic_deduction' | 'manual_restock' | 'manual_adjustment' | 'system_adjustment'
    | 'transfer_dispatch' | 'transfer_receipt' | 'transfer_return'
  quantity_delta: number; quantity_before: number; quantity_after: number
  performed_by: string | null; actor_display_name: string | null
  actor_source: 'Release engine' | 'Branch Admin' | 'Super Admin' | 'System' | 'Unknown actor'
  order_id: string | null; release_record_id: number | null; reason: string | null; created_at: string
}
export type TransactionPage = {
  items: InventoryTransaction[]; total_count: number; current_page: number; page_size: 25; total_pages: number
}
export type ReconciliationIssue = 'nonzero_balance_without_ledger' | 'nonzero_ledger_start' | 'ledger_chain_break' | 'current_balance_mismatch'
export type ReconciliationRow = {
  branch_id: string; branch_name: string; inventory_item_id: string; item_display_name: string
  item_code: string; base_unit: string; item_is_active: boolean; quantity_on_hand: number
  transaction_count: number; first_quantity_before: number | null; latest_quantity_after: number | null
  chain_break_count: number; status: 'consistent' | 'discrepancy'; issues: ReconciliationIssue[]
}
export type InventoryReconciliation = {
  selected_branch_id: string | null
  summary: { total_checked: number; consistent_count: number; discrepancy_count: number }
  items: ReconciliationRow[]
}
export type InventoryWorkspace = {
  inventory: InventorySnapshot; transactions: TransactionPage; reconciliation: InventoryReconciliation
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const timestamp = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/
const issues: ReconciliationIssue[] = ['nonzero_balance_without_ledger', 'nonzero_ledger_start', 'ledger_chain_break', 'current_balance_mismatch']
const transactionTypes = ['automatic_deduction', 'manual_restock', 'manual_adjustment', 'system_adjustment',
  'transfer_dispatch', 'transfer_receipt', 'transfer_return']
const actorSources = ['Release engine', 'Branch Admin', 'Super Admin', 'System', 'Unknown actor']
const statuses = ['in_stock', 'low_stock', 'out_of_stock']
const obj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)
const id = (v: unknown): v is string => typeof v === 'string' && uuid.test(v)
const optionalId = (v: unknown) => v === null || id(v)
const str = (v: unknown): v is string => typeof v === 'string' && v.trim().length > 0
const optionalStr = (v: unknown) => v === null || typeof v === 'string'
const bool = (v: unknown): v is boolean => typeof v === 'boolean'
const integer = (v: unknown): v is number => Number.isSafeInteger(v) && (v as number) >= 0
const quantity = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 9999999999.9999 && /^\d+(?:\.\d{1,4})?$/.test(String(v))
const signedQuantity = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v) && Math.abs(v) <= 9999999999.9999 && /^-?\d+(?:\.\d{1,4})?$/.test(String(v))
const date = (v: unknown): v is string => typeof v === 'string' && timestamp.test(v) && !Number.isNaN(Date.parse(v))
function array<T>(v: unknown, f: (x: unknown) => x is T): v is T[]
function array(v: unknown, f: (x: unknown) => boolean): v is unknown[]
function array(v: unknown, f: (x: unknown) => boolean): v is unknown[] { return Array.isArray(v) && v.every(f) }

function isBranch(v: unknown): v is InventoryBranch {
  return obj(v) && id(v.id) && str(v.name) && str(v.address) && bool(v.is_active)
}
function isBalance(v: unknown): v is InventoryBalance {
  if (obj(v)) { parseBottleAccounting(v.logical_bottles, typeof v.quantity_on_hand === 'number' ? v.quantity_on_hand : undefined); parsePackageAccounting(v.logical_packages, String(v.code), Number(v.quantity_on_hand)); parseThresholdIntent(v.threshold_intent); parsePhotoPaperAccounting(v.logical_photo_paper, String(v.code), Number(v.quantity_on_hand)); parsePhysicalPackageDetails(v.physical_package_details) }
  if (!obj(v) || !id(v.branch_id) || !str(v.branch_name) || !bool(v.branch_is_active) ||
    (Object.prototype.hasOwnProperty.call(v, 'unit_contract_version') && v.unit_contract_version !== 1) ||
    !id(v.inventory_item_id) || !str(v.code) || !str(v.display_name) || !str(v.category) ||
    !str(v.base_unit) || (v.reporting_unit !== null && !str(v.reporting_unit)) ||
    !quantity(v.units_per_reporting_unit) || v.units_per_reporting_unit <= 0 ||
    !bool(v.item_is_active) || !bool(v.item_is_provisional) ||
    !quantity(v.quantity_on_hand) || !quantity(v.minimum_threshold) || !bool(v.is_low_stock) ||
    !statuses.includes(String(v.stock_status))) return false
  return v.is_low_stock === (v.quantity_on_hand <= v.minimum_threshold) &&
    v.stock_status === (v.quantity_on_hand === 0 ? 'out_of_stock' : v.is_low_stock ? 'low_stock' : 'in_stock')
}
function isSnapshot(v: unknown): v is InventorySnapshot {
  if (!obj(v) || !optionalId(v.selected_branch_id) || !array(v.branches, isBranch) ||
    !array(v.items, isBalance) || !obj(v.summary)) return false
  const s = v.summary
  if (!integer(s.branch_count) || !integer(s.balance_row_count) || !integer(s.active_item_balance_count) ||
    !integer(s.low_stock_count) || !integer(s.out_of_stock_count)) return false
  const branches = v.branches as InventoryBranch[]
  const items = v.items as InventoryBalance[]
  return s.branch_count === (v.selected_branch_id === null ? branches.length : 1) &&
    s.balance_row_count === items.length &&
    s.active_item_balance_count === items.filter(x => x.item_is_active).length &&
    s.low_stock_count === items.filter(x => x.item_is_active && x.is_low_stock).length &&
    s.out_of_stock_count === items.filter(x => x.item_is_active && x.stock_status === 'out_of_stock').length &&
    items.every(x => branches.some(b => b.id === x.branch_id && b.name === x.branch_name && b.is_active === x.branch_is_active))
}
function isTransaction(v: unknown): v is InventoryTransaction {
  return obj(v) && integer(v.id) && id(v.branch_id) && str(v.branch_name) && id(v.inventory_item_id) &&
    str(v.item_display_name) && str(v.item_code) && str(v.base_unit) && transactionTypes.includes(String(v.transaction_type)) &&
    signedQuantity(v.quantity_delta) && v.quantity_delta !== 0 && quantity(v.quantity_before) && quantity(v.quantity_after) &&
    Math.abs((v.quantity_before + v.quantity_delta) - v.quantity_after) < 0.00005 &&
    optionalId(v.performed_by) && optionalStr(v.actor_display_name) && actorSources.includes(String(v.actor_source)) &&
    optionalId(v.order_id) && (v.release_record_id === null || integer(v.release_record_id)) && optionalStr(v.reason) && date(v.created_at)
}
function isTransactionPage(v: unknown): v is TransactionPage {
  return obj(v) && array(v.items, isTransaction) && integer(v.total_count) && integer(v.current_page) && v.current_page >= 1 &&
    v.page_size === 25 && integer(v.total_pages) && v.total_pages === Math.ceil(v.total_count / 25) && v.items.length <= 25
}
function isReconciliationRow(v: unknown): v is ReconciliationRow {
  if (!obj(v) || !id(v.branch_id) || !str(v.branch_name) || !id(v.inventory_item_id) ||
    !str(v.item_display_name) || !str(v.item_code) || !str(v.base_unit) || !bool(v.item_is_active) ||
    !quantity(v.quantity_on_hand) || !integer(v.transaction_count) ||
    !(v.first_quantity_before === null || quantity(v.first_quantity_before)) ||
    !(v.latest_quantity_after === null || quantity(v.latest_quantity_after)) ||
    !integer(v.chain_break_count) || !array(v.issues, x => issues.includes(x as ReconciliationIssue)) ||
    !['consistent', 'discrepancy'].includes(String(v.status))) return false
  return (v.status === 'consistent') === (v.issues.length === 0) &&
    (v.transaction_count === 0 ? v.first_quantity_before === null && v.latest_quantity_after === null :
      v.first_quantity_before !== null && v.latest_quantity_after !== null)
}
function isReconciliation(v: unknown): v is InventoryReconciliation {
  if (!obj(v) || !optionalId(v.selected_branch_id) || !obj(v.summary) || !array(v.items, isReconciliationRow)) return false
  const s = v.summary
  return integer(s.total_checked) && integer(s.consistent_count) && integer(s.discrepancy_count) &&
    s.total_checked === v.items.length && s.consistent_count === v.items.filter(x => x.status === 'consistent').length &&
    s.discrepancy_count === v.items.filter(x => x.status === 'discrepancy').length
}

export async function getInventoryAdministration(branchId: string | null, page: number): Promise<InventoryWorkspace> {
  if (branchId !== null && !id(branchId)) throw new Error('Invalid branch selection.')
  if (!integer(page) || page < 1) throw new Error('Invalid transaction page.')
  const { supabase } = await requireSuperAdmin()
  // One protected statement snapshot prevents contradictory stock/ledger views.
  // App-first compatibility accepts only an actually absent additive contract.
  const workspace = await supabase.rpc('get_super_admin_inventory_workspace', { p_branch_id: branchId, p_page: page })
  let inventory, transactions, reconciliation
  if (workspace.error?.code === 'PGRST202' || workspace.error?.code === '42883') {
    [inventory, transactions, reconciliation] = await Promise.all([
      supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId }),
      supabase.rpc('get_super_admin_inventory_transactions', { p_branch_id: branchId, p_page: page }),
      supabase.rpc('get_super_admin_inventory_reconciliation', { p_branch_id: branchId }),
    ])
  } else {
    if (workspace.error || !obj(workspace.data)) throw new Error('Unable to load inventory administration.')
    inventory = { data: workspace.data.inventory, error: null }
    transactions = { data: workspace.data.transactions, error: null }
    reconciliation = { data: workspace.data.reconciliation, error: null }
  }
  if (inventory.error || transactions.error || reconciliation.error) throw new Error('Unable to load inventory administration.')
  if (!isSnapshot(inventory.data) || !isTransactionPage(transactions.data) || !isReconciliation(reconciliation.data) ||
    inventory.data.selected_branch_id !== branchId || reconciliation.data.selected_branch_id !== branchId ||
    transactions.data.current_page !== page) throw new Error('Invalid inventory administration response.')
  return { inventory: inventory.data, transactions: transactions.data, reconciliation: reconciliation.data }
}

export async function getInventorySnapshot(branchId: string): Promise<InventorySnapshot> {
  if (!id(branchId)) throw new Error('Invalid branch selection.')
  const { supabase } = await requireSuperAdmin()
  const { data, error } = await supabase.rpc('get_super_admin_inventory', { p_branch_id: branchId })
  if (error || !isSnapshot(data) || data.selected_branch_id !== branchId) throw new Error('Unable to load selected inventory.')
  return data
}

export function parseInventorySnapshot(data: unknown, branchId: string): InventorySnapshot {
  if (!id(branchId) || !isSnapshot(data) || data.selected_branch_id !== branchId) {
    throw new Error('Invalid selected inventory response.')
  }
  return data
}
