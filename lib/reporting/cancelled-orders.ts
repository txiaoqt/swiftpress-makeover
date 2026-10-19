export type CancelledOrdersReport = {
  cancellation_history_version: 1
  branch_id: string | null
  start_date: string
  end_date: string
  total_count: number
  items: Array<{
    order_id: string; order_reference: string; customer_display_name: string
    closed_at: string; closure_reason: string; branch_id: string; branch_name: string
  }>
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const manilaDate = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit' })
function dateOf(value: string) {
  const parts = Object.fromEntries(manilaDate.formatToParts(new Date(value)).map(part => [part.type, part.value]))
  return `${parts.year}-${parts.month}-${parts.day}`
}
function instant(value: string): bigint {
  const fractional = /\.(\d{1,6})(?:Z|[+-])/.exec(value)?.[1] ?? ''
  return BigInt(Date.parse(value)) * BigInt(1000) + BigInt(fractional.padEnd(6, '0').slice(3))
}
function object(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}
function keys(value: Record<string, unknown>, expected: string[]) {
  return Object.keys(value).length === expected.length && expected.every(key => Object.hasOwn(value, key))
}

export function parseCancelledOrdersReport(value: unknown, branch: string | null, start: string, end: string): CancelledOrdersReport {
  if (!object(value) || !keys(value, ['cancellation_history_version','branch_id','start_date','end_date','total_count','items']) ||
      value.cancellation_history_version !== 1 || value.branch_id !== branch || value.start_date !== start || value.end_date !== end ||
      !Number.isSafeInteger(value.total_count) || Number(value.total_count) < 0 || !Array.isArray(value.items) ||
      value.items.length !== Math.min(Number(value.total_count), 10)) throw new Error('Invalid cancellation history contract.')
  const ids = new Set<string>()
  let previous: { at: bigint; id: string } | null = null
  for (const row of value.items) {
    if (!object(row) || !keys(row, ['order_id','order_reference','customer_display_name','closed_at','closure_reason','branch_id','branch_name']) ||
        !['order_id','order_reference','customer_display_name','closed_at','closure_reason','branch_id','branch_name'].every(key => typeof row[key] === 'string') ||
        !uuid.test(String(row.order_id)) || !uuid.test(String(row.branch_id)) || (branch !== null && row.branch_id !== branch) ||
        !String(row.closure_reason).trim() || !Number.isFinite(Date.parse(String(row.closed_at))) ||
        dateOf(String(row.closed_at)) < start || dateOf(String(row.closed_at)) > end || ids.has(String(row.order_id))) throw new Error('Invalid cancellation history row.')
    const current = { at: instant(String(row.closed_at)), id: String(row.order_id) }
    if (previous && (current.at > previous.at || current.at === previous.at && current.id <= previous.id)) throw new Error('Invalid cancellation history ordering.')
    previous = current
    ids.add(current.id)
  }
  return value as CancelledOrdersReport
}

export async function readCancelledOrdersReport(
  supabase: { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { code?: string } | null }> },
  branch: string | null, start: string, end: string,
): Promise<CancelledOrdersReport | null> {
  const { data, error } = await supabase.rpc('get_admin_cancelled_orders_report', { p_branch_id: branch, p_start_date: start, p_end_date: end })
  if (error) {
    if (error.code === 'PGRST202' || error.code === '42883') return null
    throw new Error('SwiftPress could not load protected cancellation history.')
  }
  return parseCancelledOrdersReport(data, branch, start, end)
}
