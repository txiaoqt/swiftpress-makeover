import 'server-only'

import { cache } from 'react'

import { requireBranchAdmin } from '../auth/branch-admin'
import { getStandardQueueSchedule, parseStandardQueueSchedule, parseStandardQueueItem, serviceLabels, type StaffOrderType, type StaffStatus, type StandardQueueScheduleItem } from './branch-admin-workspace'

type JsonRecord = Record<string, unknown>
export const standardServices = ['bw_print', 'colored_print', 'book_binding', 'photo_print'] as const
export type StandardService = typeof standardServices[number]

export type StandardOperationOrder = {
  id: string
  orderReference: string
  customerDisplayName: string
  orderType: StaffOrderType
  serviceCode: StandardService
  serviceDisplayName: string
  status: Extract<StaffStatus, 'confirmed' | 'processing' | 'ready_for_claiming'>
  quantity: number
  totalPages: number | null
  printablePages: number | null
  blankPages: number | null
  paperSize: string | null
  paperStockDisplayName: string | null
  position: number | null
  standardQueue: StandardQueueScheduleItem | null
  earliestReadyAt: string | null
  createdAt: string
  finishingItems: JsonRecord[]
}

export type SuggestedBatch = {
  id: string
  label: string
  orders: StandardOperationOrder[]
  workload: number | null
  workloadUnit: 'printed pages' | 'pages' | 'pieces' | null
}

export type StandardCapacity = { capacity: number; inUse: number }

function record(value: unknown): value is JsonRecord { return typeof value === 'object' && value !== null && !Array.isArray(value) }
function text(value: unknown): value is string { return typeof value === 'string' }
function integer(value: unknown): value is number { return Number.isSafeInteger(value) }
function nullableText(value: unknown): value is string | null { return value === null || text(value) }
function nullableInteger(value: unknown): value is number | null { return value === null || integer(value) }
function standardService(value: unknown): value is StandardService { return text(value) && standardServices.includes(value as StandardService) }

function parseQueueRow(value: unknown, serviceCode: StandardService) {
  if (!record(value) || !text(value.id) || !text(value.order_reference) || !text(value.customer_name) ||
      !['confirmed', 'processing', 'ready_for_claiming'].includes(String(value.status)) || !integer(value.quantity) ||
      !nullableInteger(value.position) || !nullableText(value.earliest_ready_at)) return null
  return {
    id: value.id,
    orderReference: value.order_reference,
    customerDisplayName: value.customer_name,
    status: value.status as StandardOperationOrder['status'],
    serviceCode,
    position: value.position,
    earliestReadyAt: value.earliest_ready_at,
  }
}

function canonical(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonical).sort().join(',')}]`
  if (record(value)) return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`).join(',')}}`
  return JSON.stringify(value)
}

function finishingLabel(items: JsonRecord[]) {
  if (!items.length) return 'No Finishing'
  const labels = items.map((item) => {
    const candidate = item.finishing_display_name ?? item.display_name ?? item.finishing_code
    return text(candidate) ? candidate.replaceAll('_', ' ') : 'Locked Finishing'
  })
  return [...new Set(labels)].sort((a, b) => a.localeCompare(b)).join(', ')
}

async function getLegacyStandardOperations(): Promise<StandardOperationOrder[]> {
  const { supabase } = await requireBranchAdmin()
  const schedule = await getStandardQueueSchedule()
  const scheduleById = new Map(schedule.items.map((item) => [item.orderId, item]))
  const rpcNames = {
    bw_print: 'get_branch_bw_print_queue', colored_print: 'get_branch_colored_print_queue',
    book_binding: 'get_branch_book_binding_queue', photo_print: 'get_branch_photo_print_queue',
  } as const
  const queueResults = await Promise.all(standardServices.map(async (serviceCode) => ({
    serviceCode,
    result: await supabase.rpc(rpcNames[serviceCode]),
  })))

  const queueRows: Array<ReturnType<typeof parseQueueRow> & {}> = []
  for (const { serviceCode, result } of queueResults) {
    if (result.error || !Array.isArray(result.data)) {
      console.error({
        operation: 'getStandardOperations',
        context: result.error ? 'Standard queue RPC failed' : 'Standard queue RPC returned an invalid projection',
        serviceCode,
        errorCode: result.error?.code ?? null,
        errorMessage: result.error?.message ?? null,
        errorDetails: result.error?.details ?? null,
        errorHint: result.error?.hint ?? null,
      })
      throw new Error('SwiftPress could not load the complete Standard queue.')
    }
    for (const value of result.data) {
      const parsed = parseQueueRow(value, serviceCode)
      if (!parsed) {
        console.error({
          operation: 'getStandardOperations',
          context: 'Standard queue row failed projection validation',
          serviceCode,
          orderId: record(value) && text(value.id) ? value.id : null,
          errorCode: null,
          errorMessage: null,
          errorDetails: null,
          errorHint: null,
        })
        throw new Error('SwiftPress received an invalid Standard queue projection.')
      }
      queueRows.push(parsed)
    }
  }

  const orders: StandardOperationOrder[] = []
  const detailConcurrency = 3
  for (let offset = 0; offset < queueRows.length; offset += detailConcurrency) {
    const chunk = await Promise.all(queueRows.slice(offset, offset + detailConcurrency).map(async (queueRow) => {
      const { data, error } = await supabase.rpc('get_branch_admin_order_detail', { p_order_id: queueRow.id })
      if (error || !record(data) || data.id !== queueRow.id || !standardService(data.service_code) ||
          data.service_code !== queueRow.serviceCode || !['registered', 'walk_in'].includes(String(data.order_type)) ||
          !integer(data.quantity) || !nullableInteger(data.total_pages) || !nullableInteger(data.printable_pages) ||
          !nullableInteger(data.blank_pages) || !nullableText(data.paper_size) || !nullableText(data.paper_stock_display_name) ||
          !text(data.created_at) || !Array.isArray(data.finishing_items) || !data.finishing_items.every(record)) {
        console.error({
          operation: 'getStandardOperations',
          context: error ? 'Standard order detail RPC failed' : 'Standard order detail RPC returned an invalid projection',
          serviceCode: queueRow.serviceCode,
          orderId: queueRow.id,
          errorCode: error?.code ?? null,
          errorMessage: error?.message ?? null,
          errorDetails: error?.details ?? null,
          errorHint: error?.hint ?? null,
        })
        throw new Error('SwiftPress could not load the complete locked Standard order details.')
      }
      const standardQueue = queueRow.status === 'confirmed' ? scheduleById.get(queueRow.id) ?? null : null
      if (queueRow.status === 'confirmed' && (!standardQueue || standardQueue.serviceCode !== queueRow.serviceCode || standardQueue.orderType !== data.order_type)) {
        throw new Error('SwiftPress Standard order is missing from the authoritative schedule.')
      }
      return {
        ...queueRow,
        position: standardQueue?.effectivePosition ?? queueRow.position,
        standardQueue,
        orderType: data.order_type as StaffOrderType,
        serviceDisplayName: serviceLabels[data.service_code],
        quantity: data.quantity,
        totalPages: data.total_pages,
        printablePages: data.printable_pages,
        blankPages: data.blank_pages,
        paperSize: data.paper_size,
        paperStockDisplayName: data.paper_stock_display_name,
        createdAt: data.created_at,
        finishingItems: data.finishing_items,
      }
    }))
    orders.push(...chunk)
  }
  const confirmedIds = new Set(orders.filter((order) => order.status === 'confirmed').map((order) => order.id))
  if (confirmedIds.size !== orders.filter((order) => order.status === 'confirmed').length ||
      confirmedIds.size !== schedule.items.length || schedule.items.some((item) => !confirmedIds.has(item.orderId))) {
    throw new Error('SwiftPress Standard queue schedule has an unmatched order.')
  }
  return orders
}

const workspaceOrderKeys = ['id', 'order_reference', 'customer_name', 'order_type', 'service_code', 'status',
  'quantity', 'total_pages', 'printable_pages', 'blank_pages', 'paper_size', 'paper_stock_display_name',
  'position', 'earliest_ready_at', 'created_at', 'finishing_items', 'standard_queue']
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function parseStandardWorkspace(data: unknown): { orders: StandardOperationOrder[]; capacity: StandardCapacity } {
  if (!record(data) || data.contract_version !== 1 || Object.keys(data).length !== 3 || !Array.isArray(data.orders)) {
    throw new Error('SwiftPress received an invalid Standard workspace contract.')
  }
  const schedule = parseStandardQueueSchedule(data.schedule)
  const byId = new Map(schedule.items.map((item) => [item.orderId, item]))
  const seenIds = new Set<string>()
  const confirmedIds = new Set<string>()
  const orders = data.orders.map((value: unknown): StandardOperationOrder => {
    if (!record(value) || Object.keys(value).length !== workspaceOrderKeys.length ||
        !workspaceOrderKeys.every((key) => key in value) || !text(value.id) || !uuidPattern.test(value.id) ||
        seenIds.has(value.id) || !standardService(value.service_code) || !['registered', 'walk_in'].includes(String(value.order_type)) ||
        !['confirmed', 'processing', 'ready_for_claiming'].includes(String(value.status)) ||
        !text(value.order_reference) || !text(value.customer_name) || !integer(value.quantity) || value.quantity < 1 ||
        ![value.total_pages, value.printable_pages, value.blank_pages].every((count) => nullableInteger(count) && (count === null || count >= 0)) ||
        !nullableText(value.paper_size) || !nullableText(value.paper_stock_display_name) || !nullableInteger(value.position) ||
        !nullableText(value.earliest_ready_at) || !text(value.created_at) ||
        !Array.isArray(value.finishing_items) || !value.finishing_items.every(record)) {
      throw new Error('SwiftPress received an invalid Standard workspace order.')
    }
    seenIds.add(value.id)
    const standardQueue = value.standard_queue === null ? null : parseStandardQueueItem(value.standard_queue)
    const expected = byId.get(value.id)
    if (value.status === 'confirmed') {
      if (!standardQueue || !expected || standardQueue.orderId !== value.id ||
          standardQueue.serviceCode !== value.service_code || standardQueue.orderType !== value.order_type ||
          value.position !== expected.effectivePosition || JSON.stringify(standardQueue) !== JSON.stringify(expected)) {
        throw new Error('SwiftPress Standard order is missing from the authoritative schedule.')
      }
      confirmedIds.add(value.id)
    } else if (standardQueue !== null || value.position !== null) {
      throw new Error('SwiftPress received a queue position for nonwaiting Standard work.')
    }
    return { id: value.id, orderReference: value.order_reference, customerDisplayName: value.customer_name,
      orderType: value.order_type as StaffOrderType, serviceCode: value.service_code, serviceDisplayName: serviceLabels[value.service_code],
      status: value.status as StandardOperationOrder['status'], quantity: value.quantity,
      totalPages: value.total_pages as number | null, printablePages: value.printable_pages as number | null,
      blankPages: value.blank_pages as number | null, paperSize: value.paper_size, paperStockDisplayName: value.paper_stock_display_name,
      position: value.position, standardQueue, earliestReadyAt: value.earliest_ready_at, createdAt: value.created_at,
      finishingItems: value.finishing_items }
  })
  if (confirmedIds.size !== schedule.items.length || schedule.items.some((item) => !confirmedIds.has(item.orderId))) {
    throw new Error('SwiftPress Standard queue schedule has an unmatched order.')
  }
  return { orders, capacity: { capacity: schedule.capacity, inUse: schedule.inUse } }
}

// React cache deduplicates within the server render request, never across users.
const getStandardWorkspace = cache(async () => {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_standard_operations_workspace')
  if (error?.code === 'PGRST202' || error?.code === '42883') {
    const orders = await getLegacyStandardOperations()
    const schedule = await getStandardQueueSchedule()
    return { orders, capacity: { capacity: schedule.capacity, inUse: schedule.inUse } }
  }
  if (error) {
    console.error({ operation: 'getStandardOperations', context: 'Standard workspace RPC failed',
      errorCode: error.code, errorMessage: error.message, errorDetails: error.details, errorHint: error.hint })
    throw new Error('SwiftPress could not load the complete Standard workspace.')
  }
  try {
    return parseStandardWorkspace(data)
  } catch (error) {
    console.error({ operation: 'getStandardOperations', context: 'Standard workspace projection failed validation',
      errorCode: null, errorMessage: null, errorDetails: null, errorHint: null })
    throw error
  }
})

export async function getStandardOperations(): Promise<StandardOperationOrder[]> {
  return (await getStandardWorkspace()).orders
}

export async function getStandardCapacity(): Promise<StandardCapacity> {
  return (await getStandardWorkspace()).capacity
}

export function buildSuggestedBatches(orders: StandardOperationOrder[]): SuggestedBatch[] {
  const groups = new Map<string, { label: string; orders: StandardOperationOrder[] }>()
  for (const order of orders.filter((item) => item.status === 'confirmed')) {
    const paper = order.serviceCode === 'photo_print' ? null : order.paperSize
    const finishing = order.serviceCode === 'photo_print' ? [] : order.finishingItems
    const key = `${order.serviceCode}|${paper ?? ''}|${canonical(finishing)}`
    const label = [order.serviceDisplayName, paper ? paper.toUpperCase() : null, finishingLabel(finishing)].filter(Boolean).join(' + ')
    const group = groups.get(key) ?? { label, orders: [] }
    group.orders.push(order)
    groups.set(key, group)
  }
  return [...groups.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([key, group], index) => {
    const first = group.orders[0]
    let workload: number | null = null
    let workloadUnit: SuggestedBatch['workloadUnit'] = null
    if (first.serviceCode === 'bw_print' || first.serviceCode === 'colored_print') {
      if (group.orders.every((order) => order.printablePages !== null)) workload = group.orders.reduce((sum, order) => sum + (order.printablePages ?? 0) * order.quantity, 0)
      workloadUnit = workload === null ? null : 'printed pages'
    } else if (first.serviceCode === 'book_binding') {
      if (group.orders.every((order) => order.totalPages !== null)) workload = group.orders.reduce((sum, order) => sum + (order.totalPages ?? 0) * order.quantity, 0)
      workloadUnit = workload === null ? null : 'pages'
    } else {
      workload = group.orders.reduce((sum, order) => sum + order.quantity, 0)
      workloadUnit = 'pieces'
    }
    return { id: `batch-${index + 1}-${key}`, label: group.label, orders: group.orders.sort((a, b) => (a.position ?? Number.MAX_SAFE_INTEGER) - (b.position ?? Number.MAX_SAFE_INTEGER)), workload, workloadUnit }
  })
}
