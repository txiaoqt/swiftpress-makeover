export const portals = [
  { role: 'customer', dev: 5173, preview: 4173, worker: 5181, functionName: 'swiftpress' },
  { role: 'branch_admin', dev: 5174, preview: 4174, worker: 5182, functionName: 'swiftpress-staff' },
  { role: 'super_admin', dev: 5175, preview: 4175, worker: 5183, functionName: 'swiftpress-admin' },
]

const common = /^\/(login|forgot-password|reset-password|auth\/(error|recovery|session))$/
const productionFiles = /^\/(files\/|api\/(files|photo-original|tarpaulin)\/)/

export function allowsRoute(role, path) {
  if (path === '/' || common.test(path)) return true
  if (/^\/(staff|api\/staff|manual-intake)(\/|$)|^\/auth\/staff-/.test(path)) {
    return role === 'branch_admin'
  }
  if (/^\/(api\/)?super-admin(\/|$)/.test(path)) return role === 'super_admin'
  if (productionFiles.test(path)) return role === 'customer' || role === 'branch_admin'
  return role === 'customer'
}

export function allowsAction(role, file) {
  if (file === 'app/notifications/actions.ts' || file === 'lib/payments/mr08-actions.ts') return true
  if (/^app\/(login|forgot-password|reset-password|auth\/recovery)\//.test(file)) return true
  if (/^app\/(staff\/|auth\/staff-)/.test(file)) return role === 'branch_admin'
  if (file.startsWith('app/super-admin/')) return role === 'super_admin'
  return role === 'customer'
}
