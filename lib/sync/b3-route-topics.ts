const detail = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
const orderDetail = new RegExp(`^/staff/orders/${detail}$`)
const tarpaulinDetail = new RegExp(`^/staff/tarpaulin/${detail}$`)
const batchDetail = new RegExp(`^/staff/job-batches/${detail}$`)
const manualDetail = new RegExp(`^/staff/orders/create-manual/${detail}$`)

export function staffB3Topics(path: string, branchId: string): string[] {
  const branch = `swiftpress:branch:${branchId}`
  if (path === '/staff/orders/create-manual') return [branch]
  if (manualDetail.test(path)) return [branch, 'swiftpress:configuration']
  if (path === '/staff' || path === '/staff/orders' || orderDetail.test(path)) return [branch]
  if (path === '/staff/reports' || path === '/staff/standard-operations' || path === '/staff/tarpaulin'
    || tarpaulinDetail.test(path)
    || ['/staff/bw-print', '/staff/colored-print', '/staff/book-binding', '/staff/photo-print', '/staff/job-batches'].includes(path)
    || batchDetail.test(path)) return [branch, 'swiftpress:configuration']
  return []
}

export function sameB3Route(expectedPath: string, expectedQuery: string, currentPath: string, currentQuery: string): boolean {
  return expectedPath === currentPath && expectedQuery === new URLSearchParams(currentQuery).toString()
}

export function superB3Topics(path: string, operationalOnly = false): string[] {
  if (path === '/super-admin' || path === '/super-admin/reports') return ['swiftpress:super', 'swiftpress:configuration']
  return !operationalOnly && path === '/super-admin/configuration' ? ['swiftpress:configuration'] : []
}
