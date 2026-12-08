/** Render the recorded instant in Philippine time on both server and browser. */
const orderDate = new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'medium', timeZone: 'Asia/Manila' })
export function formatOrderDate(value: string | null | undefined): string {
  if (!value || !/T.*(?:Z|[+-]\d{2}:\d{2})$/.test(value) || !Number.isFinite(Date.parse(value))) return 'Not available'
  return orderDate.format(new Date(value))
}
