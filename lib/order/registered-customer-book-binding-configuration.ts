const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

export const postgresSmallintMaximum = 32767
export const postgresIntegerMaximum = 2147483647

export type BookBindingPaperSize = 'short' | 'a4' | 'long'

export type RegisteredCustomerBookBindingConfiguration = {
  submission_id: string
  service_code: 'book_binding'
  paper_size: BookBindingPaperSize | null
  quantity: number
  book_title_line_count: number
  book_name_count: number
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function hasExactlyKeys(value: Record<string, unknown>, expected: string[]) {
  const keys = Object.keys(value).sort()
  return keys.length === expected.length && keys.every((key, index) => key === expected[index])
}

export function isBookBindingPaperSize(
  value: unknown,
): value is BookBindingPaperSize {
  return value === 'short' || value === 'a4' || value === 'long'
}

function isPositiveInteger(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0
}

function isSmallintCount(value: unknown): value is number {
  return (
    typeof value === 'number' &&
    Number.isSafeInteger(value) &&
    value >= 0 &&
    value <= postgresSmallintMaximum
  )
}

export function parseRegisteredCustomerBookBindingConfiguration(
  value: unknown,
): RegisteredCustomerBookBindingConfiguration | null {
  if (
    !isRecord(value) ||
    !hasExactlyKeys(value, [
      'book_name_count',
      'book_title_line_count',
      'paper_size',
      'quantity',
      'service_code',
      'submission_id',
    ]) ||
    typeof value.submission_id !== 'string' ||
    !uuidPattern.test(value.submission_id) ||
    value.service_code !== 'book_binding' ||
    (value.paper_size !== null && !isBookBindingPaperSize(value.paper_size)) ||
    !isPositiveInteger(value.quantity) ||
    !isSmallintCount(value.book_title_line_count) ||
    !isSmallintCount(value.book_name_count)
  ) {
    return null
  }

  return value as RegisteredCustomerBookBindingConfiguration
}
