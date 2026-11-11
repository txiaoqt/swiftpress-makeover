'use server'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { submitTransfer, type TransferActionState } from '../../../../lib/inventory/transfer-actions'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export async function readBranchTransfers() {
  const { supabase } = await requireBranchAdmin()
  const [list, requestCatalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'), supabase.rpc('get_interbranch_stock_request_catalog'),
  ])
  const catalog = requestCatalog.error && ['PGRST202', '42883'].includes(requestCatalog.error.code)
    ? await supabase.rpc('get_interbranch_stock_catalog') : requestCatalog
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  return { transfers: parseTransfers(list.data), catalog: parseTransferCatalog(catalog.data) }
}

export async function branchTransferAction(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const { supabase } = await requireBranchAdmin()
  // Correction 02: no legacy quantity-only approval for tracked physical items.
  // An already Unverified source must not bypass the manifest requirement.
  // This protected lookup determines applicability using the database's item
  // identity, never browser-provided unit labels or requested package sizes.
  if (form.get('operation') === 'decide' && form.get('decision') === 'approve') {
    const transferId = form.get('transfer_id')
    if (typeof transferId !== 'string' ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(transferId)) {
      return { status: 'error', message: 'Invalid transfer identifier.', key: state.key }
    }
    const capability = await supabase.rpc('get_interbranch_package_source_choices', { p_transfer: transferId })
    if (capability.error || !capability.data || typeof capability.data !== 'object' ||
        Array.isArray(capability.data) ||
        typeof (capability.data as Record<string, unknown>).package_tracked !== 'boolean') {
      return { status: 'error', message: 'Protected package tracking could not be checked. No approval was recorded.', key: state.key }
    }
    if ((capability.data as Record<string, unknown>).package_tracked === true) {
      return { status: 'error',
        message: 'This item tracks physical packages. Use Approve with verified physical packages. If Unverified, first reconcile the source packages. Stock-only approval is not permitted.',
        key: state.key }
    }
  }
  return submitTransfer('branch', state, form, async (name, args) => supabase.rpc(name, args))
}

export type SourceStockAvailability = {
  source_branch_id: string
  items: {
    item_id: string
    source_stock: number
    max_request_quantity: number
    min_request_quantity: number
    source_status: 'in_stock' | 'low_stock' | 'out_of_stock'
  }[]
}

const finiteAmount = (v: unknown): v is number =>
  typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 9999999999.9999

export async function readStockRequestAvailability(sourceId: string): Promise<SourceStockAvailability> {
  const { supabase, branchId } = await requireBranchAdmin()
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
  if (!uuid.test(sourceId) || sourceId === branchId) throw new Error('Choose another active source branch.')
  const { data, error } = await supabase.rpc('get_interbranch_stock_request_availability', {
    p_source_branch_id: sourceId,
  })
  if (error) throw new Error('Unable to verify current source stock. Refresh and try again.')
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new Error('Invalid stock availability.')
  const result = data as Record<string, unknown>
  if (result.source_branch_id !== sourceId || !Array.isArray(result.items)) throw new Error('Invalid stock availability.')
  const seen = new Set<string>()
  const items = result.items.map(value => {
    if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Invalid stock availability.')
    const item = value as Record<string, unknown>
    if (typeof item.item_id !== 'string' || !uuid.test(item.item_id) || seen.has(item.item_id) ||
      !finiteAmount(item.source_stock) ||
      !Number.isSafeInteger(item.max_request_quantity) || Number(item.max_request_quantity) < 0 ||
      !Number.isSafeInteger(item.min_request_quantity) || Number(item.min_request_quantity) < 1 ||
      !['in_stock', 'low_stock', 'out_of_stock'].includes(String(item.source_status))) {
      throw new Error('Invalid stock availability.')
    }
    seen.add(item.item_id)
    return {
      item_id: item.item_id as string,
      source_stock: item.source_stock as number,
      max_request_quantity: item.max_request_quantity as number,
      min_request_quantity: item.min_request_quantity as number,
      source_status: item.source_status as SourceStockAvailability['items'][number]['source_status'],
    }
  })
  return { source_branch_id: sourceId, items }
}
