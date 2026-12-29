import type { StaffNotificationRefresh } from '@/lib/notifications/staff-refresh'
import type { StaffActionState } from '@/app/super-admin/staff/actions'
import type { SignOutResult } from '@/lib/auth/sign-out-result'
import { client, leave, refresh, request } from './transport'

function directoryAction(action: string) {
  return async (_previous: StaffActionState, form: FormData): Promise<StaffActionState> => {
    try {
      const result = await request<StaffActionState>('action=' + action, form)
      if (result.status !== 'error') refresh()
      return result
    } catch {
      refresh()
      return { status: 'reconcile', message: 'The outcome is uncertain. Check the directory before trying again.' }
    }
  }
}

export const createBranchAction = directoryAction('create-branch')
export const activateBranchAction = directoryAction('activate-branch')
export const deactivateBranchAction = directoryAction('deactivate-branch')
export const createStaffAction = directoryAction('create-staff')
export const activateExistingStaffAction = directoryAction('activate-staff')
export const deactivateStaffAction = directoryAction('deactivate-staff')
export const reconcileStaffOnboardingAction = directoryAction('reconcile-staff')

function post<T>(name: string, fields: Record<string, string | boolean> = {}) {
  const body = new FormData()
  for (const [key, value] of Object.entries(fields)) body.set(key, String(value))
  return request<T>('action=' + name, body)
}

export async function logout(): Promise<SignOutResult> {
  const result = await post<{ signedOut: boolean }>('logout')
  if (!result.signedOut) return { message: 'Sign-out could not be confirmed.' }
  leave('/login')
}

export const verifySuperBroadcastScope = () => request<boolean>('view=scope')
export const loadStaffNotificationRefreshAction = () => request<StaffNotificationRefresh>('view=notifications')
export const markNotificationReadAction = (_role: string, id: string) => post('read-one', { id })
export const markAllNotificationsReadAction = () => post('read-all')
export const readSuperAdminOrderFinancialState = (reference: string) => post('lookup', { reference })
export const closeOrder = (orderId: string, reason: string, safeStop: boolean) =>
  post('close', { orderId, reason, safeStop })
export const resolveProviderAttempt = (orderId: string, paymentId: string, reference: string, confirmed: boolean) =>
  post('resolve', { orderId, paymentId, reference, confirmed })

// Shared components also contain customer and Branch Admin controls. They must
// never dispatch a request from this Super Admin-only entry point.
function unsupported(): never {
  client.clear()
  throw new Error('This operation requires the original role-specific application.')
}
export {
  unsupported as collectCounterBalance, unsupported as startPayMongoCheckout,
  unsupported as refreshOrderSettlement, unsupported as loadCustomerNotificationRefreshAction,
  unsupported as verifyStaffBroadcastScope,
}
