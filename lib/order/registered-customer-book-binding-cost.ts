const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

type JsonRecord = Record<string, unknown>

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function money(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value) && value >= 0) return value
  if (typeof value === 'string' && /^\d+(?:\.\d{1,2})?$/.test(value)) return Number(value)
  return null
}

export type BookBindingCostPreview = {
  submission_id: string
  status: 'draft' | 'payment_pending'
  is_locked: boolean
  branch: { id: string; name: string; address: string }
  service: { code: 'book_binding'; display_name: string }
  paper_size: 'short' | 'long' | 'a4'
  quantity: number
  book_title_line_count: number
  book_name_count: number
  total_pages: number
  uses_provisional_configuration: boolean
  files: Array<{
    id: string
    file_sequence: number
    original_file_name: string
    mime_type: string
    page_count: number
    has_preview: boolean
  }>
  cost_items: Array<{
    id: number
    item_type: string
    description: string
    quantity: number
    unit_amount: number
    line_amount: number
    is_provisional_snapshot: boolean
  }>
  subtotal_amount: number
  total_amount: number
}

export function parseBookBindingCostPreview(value: unknown): BookBindingCostPreview | null {
  if (!isRecord(value) || !uuidPattern.test(String(value.submission_id))) return null
  if (value.status !== 'draft' && value.status !== 'payment_pending') return null
  if (typeof value.is_locked !== 'boolean' || !isRecord(value.branch) || !isRecord(value.service)) return null
  if (!uuidPattern.test(String(value.branch.id)) || typeof value.branch.name !== 'string' || typeof value.branch.address !== 'string') return null
  if (value.service.code !== 'book_binding' || typeof value.service.display_name !== 'string') return null
  if (value.paper_size !== 'short' && value.paper_size !== 'long' && value.paper_size !== 'a4') return null
  if (!Number.isSafeInteger(value.quantity) || Number(value.quantity) <= 0) return null
  if (!Number.isSafeInteger(value.total_pages) || Number(value.total_pages) <= 0) return null
  if (!Number.isSafeInteger(value.book_title_line_count) || Number(value.book_title_line_count) < 0) return null
  if (!Number.isSafeInteger(value.book_name_count) || Number(value.book_name_count) < 0) return null
  if (typeof value.uses_provisional_configuration !== 'boolean' || !Array.isArray(value.files) || !Array.isArray(value.cost_items)) return null

  const files = value.files.map((file) => {
    if (!isRecord(file) || !uuidPattern.test(String(file.id)) || typeof file.original_file_name !== 'string' || typeof file.mime_type !== 'string' || typeof file.has_preview !== 'boolean' || !Number.isSafeInteger(file.file_sequence) || !Number.isSafeInteger(file.page_count)) return null
    return file as BookBindingCostPreview['files'][number]
  })
  const costItems = value.cost_items.map((item) => {
    if (!isRecord(item) || !Number.isSafeInteger(item.id) || typeof item.item_type !== 'string' || typeof item.description !== 'string' || typeof item.is_provisional_snapshot !== 'boolean') return null
    const quantity = money(item.quantity)
    const unitAmount = money(item.unit_amount)
    const lineAmount = money(item.line_amount)
    if (quantity === null || unitAmount === null || lineAmount === null) return null
    return { ...item, quantity, unit_amount: unitAmount, line_amount: lineAmount } as BookBindingCostPreview['cost_items'][number]
  })
  const subtotal = money(value.subtotal_amount)
  const total = money(value.total_amount)
  if (files.some((file) => !file) || costItems.some((item) => !item) || subtotal === null || total === null) return null

  return {
    ...value,
    quantity: Number(value.quantity),
    total_pages: Number(value.total_pages),
    book_title_line_count: Number(value.book_title_line_count),
    book_name_count: Number(value.book_name_count),
    files: files as BookBindingCostPreview['files'],
    cost_items: costItems as BookBindingCostPreview['cost_items'],
    subtotal_amount: subtotal,
    total_amount: total,
  } as BookBindingCostPreview
}

export function formatPhp(value: number) {
  return new Intl.NumberFormat('en-PH', {
    style: 'currency',
    currency: 'PHP',
    minimumFractionDigits: 2,
  }).format(value)
}
