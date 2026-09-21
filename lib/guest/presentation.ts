const serviceLabels: Record<string, string> = {
  bw_print: 'B&W Print', colored_print: 'Colored Print', book_binding: 'Book Binding', photo_print: 'Photo Print',
}
export function guestServiceLabel(code: unknown, catalogName?: unknown) {
  return typeof catalogName === 'string' && catalogName.trim() ? catalogName : serviceLabels[String(code)] ?? 'Printing'
}
const labels: Record<string, string> = {
  pending: 'Checking file', valid: 'Validated', invalid: 'Needs replacement', queued: 'Queued', processing: 'Processing',
  completed: 'Completed', failed: 'Needs attention', ready_for_claiming: 'Ready for Claiming', confirmed: 'Confirmed',
  cash: 'Cash at Counter', gcash_counter: 'GCash at Counter', counter_gcash: 'GCash at Counter', gcash_online: 'Online GCash',
  with_name: 'With Name', formal_attire: 'Formal Attire', toga: 'Toga',
}
export function guestDisplayLabel(code: string) { return labels[code] ?? 'Awaiting an update' }

export async function readGuestJson(response: Response): Promise<Record<string, unknown>> {
  if (!/^application\/(?:[a-z0-9.+-]+\+)?json(?:\s*;|$)/i.test(response.headers.get('content-type') ?? '')) return {}
  try {
    const value: unknown = await response.json()
    return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : {}
  } catch { return {} }
}
export function safeGuestMessage(value: unknown, fallback: string) {
  return typeof value === 'string' && value.length <= 300 && !/[<>]|JSON\.parse|Unexpected token|DOCTYPE/i.test(value) ? value : fallback
}
