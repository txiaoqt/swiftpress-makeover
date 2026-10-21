import 'server-only'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from 'next/cache'

export type TransferActionState = { status: 'idle' | 'error' | 'success'; message: string; key: string }
type Role = 'branch' | 'super'
type Rpc = (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { code?: string } | null }>

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const whole = /^[1-9]\d{0,9}$/
const get = (form: FormData, key: string) => {
  const value = form.get(key)
  return typeof value === 'string' ? value.trim() : ''
}
const error = (message: string, key: string): TransferActionState => ({ status: 'error', message, key })

export async function submitTransfer(role: Role, state: TransferActionState, form: FormData, rpc: Rpc): Promise<TransferActionState> {
  const action = get(form, 'operation')
  const key = get(form, 'operation_id')
  const transferId = get(form, 'transfer_id')
  const reason = get(form, 'reason')
  const quantity = get(form, 'quantity')
  if (!uuid.test(key) || key !== state.key) return error('Invalid request. Refresh and retry.', state.key)
  if (reason.length > 200) return error('Reason must be 200 characters or fewer.', key)
  if (action !== 'request' && !uuid.test(transferId)) return error('Invalid transfer. Refresh and retry.', key)

  let name: string
  let args: Record<string, unknown>
  if (role === 'branch' && action === 'request') {
    if (!reason) return error('Reason / Remarks is required.', key)
    const source = get(form, 'source_branch_id')
    const item = get(form, 'inventory_item_id')
    const unit = get(form, 'unit')
    if (!uuid.test(source) || !uuid.test(item) || !unit || !whole.test(quantity))
      return error('Choose a source, item, and positive whole quantity.', key)
    name = 'request_interbranch_stock'
    args = { p_source_branch_id: source, p_item_id: item, p_unit: unit, p_quantity: quantity, p_request_id: key, p_reason: reason }
  } else if (role === 'branch' && action === 'cancel') {
    name = 'cancel_interbranch_stock'
    args = { p_transfer_id: transferId, p_operation_id: key, p_reason: reason || null }
  } else if (role === 'branch' && action === 'decide') {
    const decision = get(form, 'decision')
    if (!['approve', 'reject'].includes(decision))
      return error('Choose approval or rejection.', key)
    if (decision === 'approve' && !whole.test(quantity))
      return error('A valid full requested quantity is required.', key)
    name = 'decide_interbranch_stock'
    args = { p_transfer_id: transferId, p_action: decision,
      p_selected_quantity: decision === 'approve' ? quantity : null, p_operation_id: key, p_reason: reason || null }
  } else return error('This operation is unavailable.', key)

  let response: Awaited<ReturnType<Rpc>>
  try {
    response = await rpc(name, args)
  } catch {
    return error('The outcome could not be confirmed. Retry with the same operation identifier.', key)
  }
  const { data, error: rpcError } = response
  if (rpcError) {
    const message = action === 'request' && ['PGRST202', '42883'].includes(rpcError.code ?? '')
      ? 'Stock requests are temporarily unavailable until the approved request contract is installed.'
      : rpcError.code === '42501' ? 'You are no longer authorized for this transfer.'
      : rpcError.code === 'PT409' ? 'Transfer state changed. Refresh and retry.'
        : rpcError.code === 'P0002' ? 'A branch, item, or transfer is unavailable.'
          : rpcError.code === '22003' ? 'The destination balance is outside the supported range.'
            : rpcError.code === '22023' ? 'Check the quantity, unit, and required details.'
              : rpcError.code === '23505' ? 'This operation identifier was used for a different action.'
                : 'The outcome could not be confirmed. Retry with the same operation identifier.'
    return error(message, rpcError.code === '23505' ? randomUUID() : key)
  }
  if (!data || typeof data !== 'object' || Array.isArray(data) || (data as Record<string, unknown>).id === undefined)
    return error('The result could not be confirmed. Retry this operation.', key)
  if (action === 'decide') {
    const result = data as Record<string, unknown>
    const requestedAction = get(form, 'decision')
    const fullApproval = requestedAction === 'approve' && result.status === 'settled' &&
      result.requested_action === 'approve'
    const explicitRejection = requestedAction === 'reject' && result.status === 'rejected' &&
      result.requested_action === 'reject'
    const insufficientStockRejection = requestedAction === 'approve' && result.status === 'rejected' &&
      result.requested_action === 'approve' && result.rejection_code === 'INSUFFICIENT_STOCK'
    if (result.id !== transferId || result.contract_version !== 'atomic-v1' ||
      !(fullApproval || explicitRejection || insufficientStockRejection))
      return error('The atomic transfer contract is unavailable. Refresh and retry.', key)
  }
  revalidatePath('/staff/inventory/transfers')
  revalidatePath('/super-admin/inventory/transfers')
  revalidatePath('/staff/inventory')
  revalidatePath('/super-admin/inventory')
  if (action === 'decide' && (data as Record<string, unknown>).rejection_code === 'INSUFFICIENT_STOCK')
    return { status: 'success', message: 'Request rejected because the fulfilling branch has insufficient stock. No stock was transferred.', key: randomUUID() }
  return { status: 'success', message: 'Transfer action recorded. Review the updated status and history.', key: randomUUID() }
}
