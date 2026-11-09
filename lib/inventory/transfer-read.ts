import type { Catalog, Transfer } from '../../components/inventory-transfer-workspace'

const record = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
const str = (value: unknown): value is string => typeof value === 'string' && value.length > 0
const nonnegative = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value)
  && value >= 0 && value <= 9999999999.9999

export function parseTransferCatalog(value: unknown): Catalog {
  if (!record(value) || !Array.isArray(value.branches) || !Array.isArray(value.items)) throw new Error('Invalid transfer catalog.')
  const branches = value.branches.map(entry => {
    if (!record(entry) || !str(entry.id) || !str(entry.name)) throw new Error('Invalid transfer branch.')
    return { id: entry.id, name: entry.name }
  })
  const items = value.items.map(entry => {
    if (!record(entry) || !str(entry.id) || !str(entry.name) || !str(entry.base_unit)
      || (entry.reporting_unit !== null && !str(entry.reporting_unit)) || !nonnegative(entry.conversion)
      || entry.conversion <= 0) throw new Error('Invalid transfer item.')
    if (entry.min_request_quantity !== undefined &&
      (!Number.isSafeInteger(entry.min_request_quantity) || Number(entry.min_request_quantity) < 1 ||
        Number(entry.min_request_quantity) > 9999999999)) throw new Error('Invalid global minimum request quantity.')
    return { id: entry.id, name: entry.name, base_unit: entry.base_unit,
      reporting_unit: entry.reporting_unit, conversion: entry.conversion,
      ...(entry.min_request_quantity === undefined ? {} : { min_request_quantity: Number(entry.min_request_quantity) }) }
  })
  return { branches, items }
}

export function parseTransfers(value: unknown): Transfer[] {
  if (!Array.isArray(value)) throw new Error('Invalid transfer list.')
  return value.map(entry => {
    if (!record(entry) || !str(entry.id) || !str(entry.source_branch_id) || !str(entry.source_branch_name)
      || !str(entry.destination_branch_id) || !str(entry.destination_branch_name)
      || !str(entry.inventory_item_id) || !str(entry.item_name) || !str(entry.selected_unit)
      || !str(entry.base_unit) || !str(entry.status) || !str(entry.created_at)
      || !Array.isArray(entry.events) ||
      ![entry.selected_quantity,entry.conversion,entry.requested_base,entry.approved_base,
        entry.dispatched_base,entry.received_base,entry.returned_base,entry.written_off_base,
        entry.in_transit_base].every(nonnegative))
      throw new Error('Invalid transfer record.')
    const events = entry.events.map(event => {
      if (!record(event) || !str(event.operation_id) || !str(event.event_type)
        || !nonnegative(event.quantity_base) || !str(event.created_at)
        || (event.reason !== null && typeof event.reason !== 'string')
        || (event.evidence_reference !== null && typeof event.evidence_reference !== 'string'))
        throw new Error('Invalid transfer audit event.')
      return { operation_id: event.operation_id, event_type: event.event_type,
        quantity_base: event.quantity_base, reason: event.reason,
        evidence_reference: event.evidence_reference, created_at: event.created_at } as Transfer['events'][number]
    })
    if (entry.batch_id !== undefined && entry.batch_id !== null && !str(entry.batch_id))
      throw new Error('Invalid batch grouping identifier.')
    return { id: entry.id, batch_id: entry.batch_id ?? null, source_branch_id: entry.source_branch_id, source_branch_name: entry.source_branch_name,
      destination_branch_id: entry.destination_branch_id, destination_branch_name: entry.destination_branch_name,
      inventory_item_id: entry.inventory_item_id, item_name: entry.item_name, selected_unit: entry.selected_unit,
      selected_quantity: entry.selected_quantity, base_unit: entry.base_unit, conversion: entry.conversion,
      requested_base: entry.requested_base, approved_base: entry.approved_base,
      dispatched_base: entry.dispatched_base, received_base: entry.received_base,
      returned_base: entry.returned_base, written_off_base: entry.written_off_base,
      in_transit_base: entry.in_transit_base, status: entry.status, created_at: entry.created_at, events } as Transfer
  })
}
