import 'server-only'

import { cache } from 'react'

import { requireBranchAdmin } from '../auth/branch-admin'

type JsonRecord = Record<string, unknown>

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export const staffStatuses = ['pending', 'confirmed', 'processing', 'ready_for_claiming', 'completed'] as const
export const staffServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print', 'tarpaulin_printing'] as const
export const staffOrderTypes = ['registered', 'walk_in'] as const

export type StaffStatus = typeof staffStatuses[number]
export const staffOrderFilters = [...staffStatuses, 'closed'] as const
export type StaffOrderFilter = typeof staffOrderFilters[number]
export class CancellationContractUnavailableError extends Error {}
export type StaffService = typeof staffServices[number]
export type StaffOrderType = typeof staffOrderTypes[number]
export const standardQueueServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print'] as const
export type StandardQueueService = typeof standardQueueServices[number]
export type StandardQueueScheduleItem = {
  orderId: string
  serviceCode: StandardQueueService
  orderType: StaffOrderType
  effectivePosition: number
  canStartNow: boolean
  startBlockReason: 'capacity_full' | 'waiting_turn' | null
}
export type StandardQueueSchedule = {
  capacity: number
  inUse: number
  availableSlots: number
  items: StandardQueueScheduleItem[]
}

export const serviceLabels: Record<StaffService, string> = {
  bw_print: 'B&W Print',
  colored_print: 'Colored Print',
  book_binding: 'Book Binding',
  photo_print: 'Photo Print',
  tarpaulin_printing: 'Tarpaulin Printing',
}

export const serviceOperationRoutes: Record<StaffService, string> = {
  bw_print: '/staff/standard-operations',
  colored_print: '/staff/standard-operations',
  book_binding: '/staff/standard-operations',
  photo_print: '/staff/standard-operations',
  tarpaulin_printing: '/staff/tarpaulin',
}

export type BranchAdminContext = {
  displayName: string
  branch: { name: string; address: string }
}

export type BranchOrderSummary = {
  closedAt: string | null
  id: string
  orderReference: string
  customerDisplayName: string
  orderType: StaffOrderType
  serviceCode: StaffService
  serviceDisplayName: string
  totalAmount: number
  quantity: number
  totalPages: number | null
  paperSize: string | null
  createdAt: string
  status: StaffStatus
  queueLane: 'standard' | 'tarpaulin' | null
  queuePosition: number | null
}

export type BranchDashboard = {
  counts: { active: number; pending: number; confirmed: number; processing: number; readyForClaiming: number }
  recentActiveOrders: BranchOrderSummary[]
}

export type BranchOrdersPage = {
  items: BranchOrderSummary[]
  totalCount: number
  currentPage: number
  pageSize: 25
  totalPages: number
}

export type BranchOrderDetail = BranchOrderSummary & {
  standardQueue: StandardQueueScheduleItem | null
  branchName: string
  printablePages: number | null
  blankPages: number | null
  paperStockDisplayName: string | null
  confirmedAt: string | null
  processingStartedAt: string | null
  readyAt: string | null
  completedAt: string | null
  estimate: null | {
    mode: string
    status: string
    queueWaitSeconds: number
    jobDurationSeconds: number
    earliestReadyAt: string | null
    latestReadyAt: string | null
    unavailableReason: string | null
  }
  payment: null | { method: string; status: string; amount: number; paidAt: string | null }
  files: Array<{ id: string; originalFileName: string; mimeType: string; extension: string; pageCount: number | null; createdAt: string }>
  history: Array<{ fromStatus: string | null; toStatus: string; changedAt: string; reason: string | null }>
  costItems: JsonRecord[]
  pageAnalyses: JsonRecord[]
  finishingItems: JsonRecord[]
  photoConfiguration: JsonRecord | null
  tarpaulinConfiguration: JsonRecord | null
}

function record(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function string(value: unknown): value is string { return typeof value === 'string' }
function nullableString(value: unknown): value is string | null { return value === null || string(value) }
function finiteNumber(value: unknown): value is number { return typeof value === 'number' && Number.isFinite(value) }
function integer(value: unknown): value is number { return Number.isSafeInteger(value) }
function nullableInteger(value: unknown): value is number | null { return value === null || integer(value) }
function money(value: unknown): number | null {
  const parsed = typeof value === 'number' ? value : typeof value === 'string' ? Number(value) : Number.NaN
  return Number.isFinite(parsed) ? parsed : null
}
function isOneOf<T extends readonly string[]>(value: unknown, choices: T): value is T[number] {
  return typeof value === 'string' && choices.includes(value)
}

export function parseStandardQueueItem(value: unknown): StandardQueueScheduleItem {
  if (!record(value) || !string(value.order_id) || !uuidPattern.test(value.order_id) ||
      !isOneOf(value.service_code, standardQueueServices) || !isOneOf(value.order_type, staffOrderTypes) ||
      !integer(value.effective_position) || value.effective_position < 1 || typeof value.can_start_now !== 'boolean' ||
      !(value.start_block_reason === null || value.start_block_reason === 'capacity_full' || value.start_block_reason === 'waiting_turn') ||
      (value.effective_position > 1) !== (value.start_block_reason === 'waiting_turn') ||
      value.can_start_now !== (value.start_block_reason === null)) {
    throw new Error('SwiftPress received an invalid Standard queue item.')
  }
  return { orderId: value.order_id, serviceCode: value.service_code, orderType: value.order_type,
    effectivePosition: value.effective_position, canStartNow: value.can_start_now, startBlockReason: value.start_block_reason }
}

export function parseStandardQueueSchedule(data: unknown): StandardQueueSchedule {
  if (!record(data) || !integer(data.capacity) || data.capacity < 1 ||
      !integer(data.in_use) || data.in_use < 0 || !integer(data.available_slots) ||
      data.available_slots !== Math.max(0, data.capacity - data.in_use) || !Array.isArray(data.items)) {
    throw new Error('SwiftPress could not load the authoritative Standard queue schedule.')
  }
  const capacity = data.capacity
  const inUse = data.in_use
  const seenIds = new Set<string>()
  const seenPositions = new Set<number>()
  const items: StandardQueueScheduleItem[] = data.items.map((value: unknown) => {
    if (!record(value) || !string(value.order_id) || !uuidPattern.test(value.order_id) ||
        !isOneOf(value.service_code, standardQueueServices) || !isOneOf(value.order_type, staffOrderTypes) ||
        !integer(value.effective_position) || value.effective_position < 1 ||
        typeof value.can_start_now !== 'boolean' ||
        !(value.start_block_reason === null || value.start_block_reason === 'capacity_full' || value.start_block_reason === 'waiting_turn') ||
        seenIds.has(value.order_id) || seenPositions.has(value.effective_position)) {
      throw new Error('SwiftPress received an invalid Standard queue schedule.')
    }
    const expectedReason = value.effective_position > 1 ? 'waiting_turn' : inUse >= capacity ? 'capacity_full' : null
    if (value.start_block_reason !== expectedReason || value.can_start_now !== (expectedReason === null)) {
      throw new Error('SwiftPress received inconsistent Standard queue eligibility.')
    }
    seenIds.add(value.order_id)
    seenPositions.add(value.effective_position)
    return { orderId: value.order_id, serviceCode: value.service_code, orderType: value.order_type,
      effectivePosition: value.effective_position, canStartNow: value.can_start_now,
      startBlockReason: value.start_block_reason }
  })
  if (seenPositions.size !== items.length || items.some((item) => item.effectivePosition > items.length)) {
    throw new Error('SwiftPress received noncontiguous Standard queue positions.')
  }
  return { capacity, inUse, availableSlots: data.available_slots, items }
}

export const getStandardQueueSchedule = cache(async (): Promise<StandardQueueSchedule> => {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_standard_queue_schedule')
  if (error) throw new Error('SwiftPress could not load the authoritative Standard queue schedule.')
  return parseStandardQueueSchedule(data)
})

function hasCoherentStandardContract(data: JsonRecord): boolean {
  if (!('standard_queue_contract_version' in data)) return false
  if (data.standard_queue_contract_version !== 1) throw new Error('SwiftPress received an invalid Standard queue contract version.')
  return true
}

function applyStandardSchedule(orders: BranchOrderSummary[], schedule: StandardQueueSchedule): BranchOrderSummary[] {
  const byId = new Map(schedule.items.map((item) => [item.orderId, item]))
  return orders.map((order) => {
    if (order.closedAt || order.status !== 'confirmed' || order.queueLane !== 'standard') return order
    const item = byId.get(order.id)
    if (!item || item.serviceCode !== order.serviceCode || item.orderType !== order.orderType) {
      throw new Error('SwiftPress Standard order is missing from the authoritative schedule.')
    }
    return { ...order, queuePosition: item.effectivePosition }
  })
}

function parseSummary(value: unknown): BranchOrderSummary | null {
  if (!record(value) || !string(value.id) || !uuidPattern.test(value.id) || !string(value.order_reference) ||
      !string(value.customer_display_name) || !isOneOf(value.order_type, staffOrderTypes) ||
      !isOneOf(value.service_code, staffServices) || !string(value.service_display_name) ||
      !string(value.created_at) || !isOneOf(value.status, staffStatuses)) return null
  const totalAmount = money(value.total_amount)
  const queueLane = value.queue_lane === undefined ? null : value.queue_lane
  const queuePosition = value.queue_position === undefined ? null : value.queue_position
  if (totalAmount === null || !integer(value.quantity) || !nullableInteger(value.total_pages) || !nullableString(value.paper_size) ||
      !nullableInteger(queuePosition) ||
      !(queueLane === null || queueLane === 'standard' || queueLane === 'tarpaulin')) return null
  if ('closed_at' in value && (!nullableString(value.closed_at) || typeof value.closed_at === 'string' && !Number.isFinite(Date.parse(value.closed_at)))) return null
  return {
    closedAt: typeof value.closed_at==='string' ? value.closed_at : null,
    id: value.id, orderReference: value.order_reference, customerDisplayName: value.customer_display_name,
    orderType: value.order_type, serviceCode: value.service_code, serviceDisplayName: value.service_display_name,
    totalAmount, quantity: value.quantity, totalPages: value.total_pages, paperSize: value.paper_size,
    createdAt: value.created_at, status: value.status,
    queueLane, queuePosition,
  }
}

export function normalizeStatus(value: string | string[] | undefined): StaffOrderFilter {
  return isOneOf(Array.isArray(value) ? value[0] : value, staffOrderFilters) ? (Array.isArray(value) ? value[0] : value) as StaffOrderFilter : 'pending'
}
export function normalizeService(value: string | string[] | undefined): StaffService | null {
  const candidate = Array.isArray(value) ? value[0] : value
  return isOneOf(candidate, staffServices) ? candidate : null
}
export function normalizeOrderType(value: string | string[] | undefined): StaffOrderType | null {
  const candidate = Array.isArray(value) ? value[0] : value
  return isOneOf(candidate, staffOrderTypes) ? candidate : null
}
export function normalizeSearch(value: string | string[] | undefined) {
  const candidate = (Array.isArray(value) ? value[0] : value)?.trim() ?? ''
  return candidate.slice(0, 100)
}
export function normalizePage(value: string | string[] | undefined) {
  const candidate = Number(Array.isArray(value) ? value[0] : value)
  return Number.isSafeInteger(candidate) && candidate > 0 ? candidate : 1
}

export const getBranchAdminContext = cache(async (): Promise<BranchAdminContext> => {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_context')
  if (error || !record(data) || !string(data.display_name) || !record(data.branch) ||
      !string(data.branch.name) || !string(data.branch.address)) {
    throw new Error('SwiftPress could not load the assigned Branch Admin context.')
  }
  return { displayName: data.display_name, branch: { name: data.branch.name, address: data.branch.address } }
})

export const getBranchDashboard = cache(async (): Promise<BranchDashboard> => {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_dashboard')
  if (error || !record(data) || !record(data.counts) || !integer(data.counts.active) || !integer(data.counts.pending) ||
      !integer(data.counts.confirmed) || !integer(data.counts.processing) || !integer(data.counts.ready_for_claiming) ||
      !Array.isArray(data.recent_active_orders)) throw new Error('SwiftPress could not load the Branch Dashboard.')
  const orders = data.recent_active_orders.map(parseSummary)
  if (orders.some((order) => order === null)) throw new Error('SwiftPress received an invalid Branch Dashboard projection.')
  const schedule = hasCoherentStandardContract(data) ? parseStandardQueueSchedule(data.standard_queue) : await getStandardQueueSchedule()
  return { counts: { active: data.counts.active, pending: data.counts.pending, confirmed: data.counts.confirmed, processing: data.counts.processing, readyForClaiming: data.counts.ready_for_claiming }, recentActiveOrders: applyStandardSchedule(orders as BranchOrderSummary[], schedule) }
})

export async function getBranchOrders(filters: { status: StaffOrderFilter; service: StaffService | null; orderType: StaffOrderType | null; search: string; page: number }): Promise<BranchOrdersPage> {
  const { supabase } = await requireBranchAdmin()
  if (filters.status === 'closed') {
    const probe = await supabase.rpc('get_branch_admin_orders', { p_status: 'pending', p_page: 1 })
    if (probe.error || !record(probe.data)) throw new Error('SwiftPress could not verify the Orders contract.')
    if (!Object.hasOwn(probe.data, 'cancellation_contract_version')) throw new CancellationContractUnavailableError('Cancelled Orders history is temporarily unavailable until the cancellation update is applied.')
    if (probe.data.cancellation_contract_version !== 1) throw new Error('Invalid cancellation list contract.')
  }
  const { data, error } = await supabase.rpc('get_branch_admin_orders', {
    p_status: filters.status, p_service: filters.service, p_order_type: filters.orderType,
    p_search: filters.search || null, p_page: filters.page,
  })
  if (error || !record(data) || !Array.isArray(data.items) || !integer(data.total_count) || !integer(data.current_page) ||
      data.page_size !== 25 || !integer(data.total_pages) || data.total_count < 0 || data.total_pages < 0 || data.current_page < 1) throw new Error('SwiftPress could not load Branch Orders.')
  const items = data.items.map(parseSummary)
  if (items.some((item) => item === null)) throw new Error('SwiftPress received an invalid Branch Orders projection.')
  const coherent = hasCoherentStandardContract(data)
  const cancellationVersion = data.cancellation_contract_version
  if (cancellationVersion !== undefined && cancellationVersion !== 1) throw new Error('Invalid cancellation list contract.')
  // Legacy counts can include cancellations outside this page, even when every returned row is open.
  if (cancellationVersion === undefined && filters.status !== 'closed') throw new CancellationContractUnavailableError('This order list is temporarily unavailable until the cancellation update is applied.')
  if (cancellationVersion === 1 && data.items.some(item => !record(item) || !Object.hasOwn(item, 'closed_at'))) throw new Error('Missing cancellation history projection.')
  if (cancellationVersion === 1 && filters.status !== 'closed' && items.some(item => item?.status !== filters.status)) throw new Error('Order status does not match its active filter.')
  if (filters.status !== 'closed' && items.some(item => item?.closedAt)) {
    throw new Error('Cancelled order returned in an active list.')
  }
  if (filters.status === 'closed' && items.some(item => !item?.closedAt || item.queuePosition !== null)) throw new Error('Invalid cancelled order history projection.')
  if (coherent && items.some((item) => !item?.closedAt && item?.status === 'confirmed' && item.queueLane === 'standard' &&
      (item.queuePosition === null || item.queuePosition < 1))) throw new Error('SwiftPress received an invalid effective Standard position.')
  return { items: coherent ? items as BranchOrderSummary[] : applyStandardSchedule(items as BranchOrderSummary[], await getStandardQueueSchedule()), totalCount: data.total_count, currentPage: data.current_page, pageSize: 25, totalPages: data.total_pages }
}

export async function getBranchOrderDetail(orderId: string): Promise<BranchOrderDetail | null> {
  if (!uuidPattern.test(orderId)) return null
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_order_detail', { p_order_id: orderId })
  if (error) return error.code === 'P0002' ? null : Promise.reject(new Error('SwiftPress could not load Order Details.'))
  const summary = parseSummary(data)
  if (!summary || !record(data) || !string(data.branch_name) || !nullableInteger(data.printable_pages) || !nullableInteger(data.blank_pages) ||
      !nullableString(data.paper_stock_display_name) || !nullableString(data.confirmed_at) || !nullableString(data.processing_started_at) ||
      !nullableString(data.ready_at) || !nullableString(data.completed_at) || !Array.isArray(data.files) || !Array.isArray(data.history) ||
      !Array.isArray(data.cost_items) || !Array.isArray(data.page_analyses) || !Array.isArray(data.finishing_items)) {
    throw new Error('SwiftPress received an invalid Order Details projection.')
  }
  const files = data.files.map((file) => record(file) && string(file.id) && string(file.original_file_name) && string(file.mime_type) && string(file.extension) && nullableInteger(file.page_count) && string(file.created_at) ? {
    id: file.id, originalFileName: file.original_file_name, mimeType: file.mime_type, extension: file.extension, pageCount: file.page_count, createdAt: file.created_at,
  } : null)
  const history = data.history.map((entry) => record(entry) && nullableString(entry.from_status) && string(entry.to_status) && string(entry.changed_at) && nullableString(entry.reason) ? {
    fromStatus: entry.from_status, toStatus: entry.to_status, changedAt: entry.changed_at, reason: entry.reason,
  } : null)
  if (files.some((file) => file === null) || history.some((entry) => entry === null) ||
      !data.cost_items.every(record) || !data.page_analyses.every(record) || !data.finishing_items.every(record)) throw new Error('SwiftPress received unsafe Order Details items.')
  let estimate: BranchOrderDetail['estimate'] = null
  if (data.estimate !== null) {
    if (!record(data.estimate) || !string(data.estimate.mode) || !string(data.estimate.status) || !finiteNumber(data.estimate.queue_wait_seconds) ||
        !finiteNumber(data.estimate.job_duration_seconds) || !nullableString(data.estimate.earliest_ready_at) ||
        !nullableString(data.estimate.latest_ready_at) || !nullableString(data.estimate.unavailable_reason)) throw new Error('SwiftPress received an invalid order estimate.')
    estimate = { mode: data.estimate.mode, status: data.estimate.status, queueWaitSeconds: data.estimate.queue_wait_seconds, jobDurationSeconds: data.estimate.job_duration_seconds, earliestReadyAt: data.estimate.earliest_ready_at, latestReadyAt: data.estimate.latest_ready_at, unavailableReason: data.estimate.unavailable_reason }
  }
  let payment: BranchOrderDetail['payment'] = null
  if (data.payment !== null) {
    if (!record(data.payment) || !string(data.payment.method) || !string(data.payment.status) || !nullableString(data.payment.paid_at)) throw new Error('SwiftPress received an invalid payment summary.')
    const amount = money(data.payment.amount)
    if (amount === null) throw new Error('SwiftPress received an invalid payment amount.')
    payment = { method: data.payment.method, status: data.payment.status, amount, paidAt: data.payment.paid_at }
  }
  const coherent = hasCoherentStandardContract(data)
  const waiting = !summary.closedAt && summary.status === 'confirmed' && summary.queueLane === 'standard'
  const standardQueue = coherent
    ? data.standard_queue === null ? null : parseStandardQueueItem(data.standard_queue)
    : waiting ? (await getStandardQueueSchedule()).items.find((item) => item.orderId === summary.id) ?? null : null
  if (coherent && !waiting && standardQueue !== null) throw new Error('SwiftPress received an unexpected Standard queue item.')
  if (!summary.closedAt && summary.status === 'confirmed' && summary.queueLane === 'standard' &&
      (!standardQueue || standardQueue.orderId !== summary.id || standardQueue.serviceCode !== summary.serviceCode || standardQueue.orderType !== summary.orderType)) {
    throw new Error('SwiftPress Standard order is missing from the authoritative schedule.')
  }
  return { ...summary, queuePosition: standardQueue?.effectivePosition ?? summary.queuePosition, standardQueue,
    branchName: data.branch_name, printablePages: data.printable_pages, blankPages: data.blank_pages,
    paperStockDisplayName: data.paper_stock_display_name, confirmedAt: data.confirmed_at, processingStartedAt: data.processing_started_at,
    readyAt: data.ready_at, completedAt: data.completed_at, estimate, payment, files: files as BranchOrderDetail['files'],
    history: history as BranchOrderDetail['history'], costItems: data.cost_items, pageAnalyses: data.page_analyses,
    finishingItems: data.finishing_items, photoConfiguration: record(data.photo_configuration) ? data.photo_configuration : null,
    tarpaulinConfiguration: record(data.tarpaulin_configuration) ? data.tarpaulin_configuration : null }
}

export function formatMoney(amount: number) {
  return new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' }).format(amount)
}

export function formatStaffDate(value: string | null) {
  if (!value) return 'Not available'
  return new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'medium', timeZone: 'Asia/Manila' }).format(new Date(value))
}

export function humanize(value: string) {
  return value.split('_').map((part) => part ? part[0].toUpperCase() + part.slice(1) : part).join(' ')
}
