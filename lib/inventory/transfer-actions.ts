import 'server-only'

import { randomUUID } from 'node:crypto'
import { revalidatePath } from 'next/cache'

export type TransferActionState = { status: 'idle' | 'error' | 'success'; message: string; key: string }
type Role = 'branch' | 'super'
type Rpc = (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { code?: string } | null }>

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const whole = /^[1-9]\d{0,9}$/
const baseQuantity = /^(?:[1-9]\d{0,9})(?:\.\d{1,4})?$/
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
  const evidence = get(form, 'evidence_reference')
  const quantity = get(form, 'quantity')
  if (!uuid.test(key) || key !== state.key) return error('Invalid request. Refresh and retry.', state.key)
  if (reason.length > 200 || evidence.length > 200) return error('Reason and evidence must be 200 characters or fewer.', key)
  if (action !== 'request' && !uuid.test(transferId)) return error('Invalid transfer. Refresh and retry.', key)

  let name: string
  let args: Record<string, unknown>
  if (role === 'branch' && action === 'request') {
    const source = get(form, 'source_branch_id')
    const item = get(form, 'inventory_item_id')
    const unit = get(form, 'unit')
    if (!uuid.test(source) || !uuid.test(item) || !unit || !whole.test(quantity))
      return error('Choose a source, item, and positive whole quantity.', key)
    name = 'request_interbranch_stock'
    args = { p_source_branch_id: source, p_item_id: item, p_unit: unit, p_quantity: quantity, p_request_id: key }
  } else if (role === 'branch' && ['cancel', 'dispatch', 'receive'].includes(action)) {
    name = action === 'cancel' ? 'cancel_interbranch_stock' : action === 'dispatch' ? 'dispatch_interbranch_stock' : 'receive_interbranch_stock'
    args = { p_transfer_id: transferId, p_operation_id: key }
    if (action === 'cancel') args.p_reason = reason || null
  } else if (role === 'super' && action === 'decide') {
    const decision = get(form, 'decision')
    if (!['approve', 'reject'].includes(decision) || (decision === 'approve' && !whole.test(quantity)))
      return error('Choose approval or rejection and a valid whole quantity.', key)
    name = 'decide_interbranch_stock'
    args = { p_transfer_id: transferId, p_action: decision,
      p_selected_quantity: decision === 'approve' ? quantity : null, p_operation_id: key, p_reason: reason || null }
  } else if (role === 'super' && action === 'cancel') {
    if (!reason) return error('A cancellation reason is required.', key)
    name = 'cancel_interbranch_stock'
    args = { p_transfer_id: transferId, p_operation_id: key, p_reason: reason }
  } else if (role === 'super' && action === 'settle') {
    const resolution = get(form, 'resolution')
    if (!['note', 'writeoff', 'return', 'receive'].includes(resolution) || !reason ||
      (resolution !== 'note' && !baseQuantity.test(quantity)) ||
      (['return', 'receive'].includes(resolution) && !evidence))
      return error('Enter a valid resolution, base quantity, reason, and required physical evidence.', key)
    name = 'settle_interbranch_stock_exception'
    args = { p_transfer_id: transferId, p_action: resolution, p_quantity_base: resolution === 'note' ? null : quantity,
      p_operation_id: key, p_reason: reason, p_evidence_reference: evidence || null }
  } else return error('This operation is unavailable.', key)

  let response: Awaited<ReturnType<Rpc>>
  try {
    response = await rpc(name, args)
  } catch {
    return error('The outcome could not be confirmed. Retry with the same operation identifier.', key)
  }
  const { data, error: rpcError } = response
  if (rpcError) {
    const message = rpcError.code === '42501' ? 'You are no longer authorized for this transfer.'
      : rpcError.code === 'PT409' ? 'Transfer state changed. Refresh and retry.'
        : rpcError.code === 'P0002' ? 'A branch, item, or transfer is unavailable.'
          : rpcError.code === '22003' ? 'Insufficient stock or balance outside the supported range.'
            : rpcError.code === '22023' ? 'Check the quantity, unit, and required details.'
              : rpcError.code === '23505' ? 'This operation identifier was used for a different action.'
                : 'The outcome could not be confirmed. Retry with the same operation identifier.'
    return error(message, rpcError.code === '23505' ? randomUUID() : key)
  }
  if (!data || typeof data !== 'object' || Array.isArray(data) || (data as Record<string, unknown>).id === undefined)
    return error('The result could not be confirmed. Retry this operation.', key)
  revalidatePath('/staff/inventory/transfers')
  revalidatePath('/super-admin/inventory/transfers')
  revalidatePath('/staff/inventory')
  revalidatePath('/super-admin/inventory')
  return { status: 'success', message: 'Transfer action recorded. Review the updated status and history.', key: randomUUID() }
}
