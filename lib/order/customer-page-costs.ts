type RecordValue = Record<string, unknown>
const record = (value: unknown): value is RecordValue => typeof value === 'object' && value !== null && !Array.isArray(value)
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const positiveInteger = (value: unknown): value is number => typeof value === 'number' && Number.isSafeInteger(value) && value > 0

/** Convert supplied line amounts, never quantity × current rates. */
export function amountCentavos(value: unknown): number | null {
  if (typeof value !== 'number' && typeof value !== 'string') return null
  const match = /^(\d+)(?:\.(\d+))?$/.exec(String(value))
  if (!match || (match[2]?.slice(2).replace(/0/g, '') ?? '') !== '') return null
  const cents = BigInt(match[1]) * BigInt(100) + BigInt((match[2] ?? '').slice(0, 2).padEnd(2, '0'))
  return cents <= BigInt(Number.MAX_SAFE_INTEGER) ? Number(cents) : null
}

export type CustomerPageCosts = {
  state: 'consolidated'
  files: Array<{ id: string; name: string; pages: Array<{ pageNumber: number; description: string; quantity: number; amountCentavos: number }> }>
  otherCharges: Array<{ id: number; description: string; quantity: number; amountCentavos: number }>
} | { state: 'legacy' } | { state: 'invalid' }

/** Pure display adapter. Missing capability is legacy; malformed present evidence fails closed. */
export function consolidateCustomerPageCosts(value: unknown): CustomerPageCosts {
  const invalid: CustomerPageCosts = { state: 'invalid' }
  if (!record(value) || !Array.isArray(value.cost_items)) return invalid
  const total = amountCentavos(value.total_amount)
  const subtotal = amountCentavos(value.subtotal_amount)
  const finishing = amountCentavos(value.finishing_amount)
  if (total === null || subtotal === null || finishing === null || subtotal + finishing !== total) return invalid
  const costs = new Map<number, { id: number; description: string; quantity: number; amountCentavos: number; itemType: string }>()
  let sum = 0
  for (const item of value.cost_items) {
    if (!record(item) || !positiveInteger(item.id) || costs.has(item.id) || typeof item.description !== 'string' || typeof item.item_type !== 'string' || !positiveInteger(item.quantity)) return invalid
    const cents = amountCentavos(item.line_amount)
    if (cents === null) return invalid
    sum += cents
    if (!Number.isSafeInteger(sum)) return invalid
    costs.set(item.id, { id: item.id, description: item.description, quantity: item.quantity, amountCentavos: cents, itemType: item.item_type })
  }
  if (sum !== total) return invalid
  if (!Object.hasOwn(value, 'page_cost_contract')) return { state: 'legacy' }
  const contract = value.page_cost_contract
  if (!record(contract) || contract.version !== 1 || !Array.isArray(contract.pages) || !Array.isArray(contract.items) || !Array.isArray(value.files) || !positiveInteger(value.quantity) || !positiveInteger(value.total_pages)) return invalid
  const copies = value.quantity
  const files = new Map<string, { id: string; name: string; sequence: number; count: number; pages: Map<number, { pageNumber: number; quantity: number; amountCentavos: number; labels: string[]; blank: boolean; charged: boolean }> }>()
  const sequences = new Set<number>()
  for (const file of value.files) {
    if (!record(file) || typeof file.id !== 'string' || !uuid.test(file.id) || files.has(file.id) || typeof file.original_file_name !== 'string' || !positiveInteger(file.file_sequence) || sequences.has(file.file_sequence) || !positiveInteger(file.page_count)) return invalid
    sequences.add(file.file_sequence)
    files.set(file.id, { id: file.id, name: file.original_file_name, sequence: file.file_sequence, count: file.page_count, pages: new Map() })
  }
  const pages = new Map<number, { fileId: string; pageNumber: number }>()
  for (const page of contract.pages) {
    if (!record(page) || !positiveInteger(page.file_page_analysis_id) || pages.has(page.file_page_analysis_id) || typeof page.file_id !== 'string' || !positiveInteger(page.page_number) || typeof page.is_blank !== 'boolean') return invalid
    const file = files.get(page.file_id)
    if (!file || page.page_number > file.count || file.pages.has(page.page_number)) return invalid
    file.pages.set(page.page_number, { pageNumber: page.page_number, quantity: copies, amountCentavos: 0, labels: [], blank: page.is_blank, charged: false })
    pages.set(page.file_page_analysis_id, { fileId: file.id, pageNumber: page.page_number })
  }
  if (pages.size !== value.total_pages || [...files.values()].some(file => file.pages.size !== file.count)) return invalid
  const otherCharges: Extract<CustomerPageCosts, { state: 'consolidated' }>['otherCharges'] = []
  const seen = new Set<number>()
  for (const mapping of contract.items) {
    if (!record(mapping) || !positiveInteger(mapping.cost_item_id) || seen.has(mapping.cost_item_id)) return invalid
    const cost = costs.get(mapping.cost_item_id)
    if (!cost) return invalid
    seen.add(cost.id)
    let target: { fileId: string; pageNumber: number } | undefined
    if (mapping.file_page_analysis_id !== null) {
      if (!positiveInteger(mapping.file_page_analysis_id)) return invalid
      target = pages.get(mapping.file_page_analysis_id)
      if (!target || cost.quantity !== copies) return invalid
    } else if (cost.itemType === 'document_page') return invalid
    // A file-only finishing target belongs in Other Charges. A page target must resolve exactly.
    if (mapping.target_file_id !== null) {
      if (typeof mapping.target_file_id !== 'string' || !files.has(mapping.target_file_id)) return invalid
      if (mapping.target_page_number !== null) {
        if (!positiveInteger(mapping.target_page_number) || !files.get(mapping.target_file_id)?.pages.has(mapping.target_page_number)) return invalid
        if (target && (target.fileId !== mapping.target_file_id || target.pageNumber !== mapping.target_page_number)) return invalid
        target = { fileId: mapping.target_file_id, pageNumber: mapping.target_page_number }
      }
    } else if (mapping.target_page_number !== null) return invalid
    if (target) {
      const file = files.get(target.fileId)!
      const page = file.pages.get(target.pageNumber)!
      if (page.blank && cost.amountCentavos !== 0) return invalid
      const prefix = `${file.name} - Page ${page.pageNumber} - `
      const label = cost.itemType === 'lamination' ? 'Laminated'
        : (cost.description.startsWith(prefix) ? cost.description.slice(prefix.length) : cost.description).trim()
      if (!label) return invalid
      page.labels.push(label)
      page.amountCentavos += cost.amountCentavos
      page.charged = true
    } else otherCharges.push(cost)
  }
  if (seen.size !== costs.size || [...files.values()].some(file => [...file.pages.values()].some(page => !page.blank && !page.charged))) return invalid
  const groups = [...files.values()].sort((a, b) => a.sequence - b.sequence).map(file => ({ id: file.id, name: file.name,
    pages: [...file.pages.values()].sort((a, b) => a.pageNumber - b.pageNumber).map(page => ({ pageNumber: page.pageNumber,
      description: `${file.name} - Page ${page.pageNumber} - ${page.labels.length ? page.labels.join(' + ') : 'Blank'}`,
      quantity: page.quantity, amountCentavos: page.amountCentavos })) }))
  const displayed = groups.reduce((sum, file) => sum + file.pages.reduce((sum, page) => sum + page.amountCentavos, 0), 0) + otherCharges.reduce((sum, item) => sum + item.amountCentavos, 0)
  return displayed === total ? { state: 'consolidated', files: groups, otherCharges } : invalid
}
