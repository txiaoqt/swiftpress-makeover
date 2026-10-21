import 'server-only'
import { requireRegisteredCustomer } from '../auth/registered-customer'
import { requireBranchAdmin } from '../auth/branch-admin'
import { requireSuperAdmin } from '../auth/super-admin'
import { parseNotificationSnapshot, uuidPattern, type NotificationRole, type NotificationSnapshot } from './types'
import { staffNotificationError, type StaffNotificationRefresh, type StaffNotificationScope } from './staff-refresh'
export async function notificationClient(role: NotificationRole) {
  if (role === 'customer') return requireRegisteredCustomer()
  if (role === 'branch_admin') return requireBranchAdmin()
  return requireSuperAdmin()
}
export async function getNotifications(role: NotificationRole, limit = 20): Promise<NotificationSnapshot> {
  const { supabase } = await notificationClient(role)
  const { data, error } = await supabase.rpc(role === 'customer' ? 'get_my_notifications' : 'get_my_staff_notifications', { p_limit: limit })
  if (error) return { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' : 'error', notifications: [], unreadCount: 0 }
  return parseNotificationSnapshot(data, role, limit)
}

export async function getStaffNotificationRefresh(
  role: StaffNotificationScope['role'],
): Promise<StaffNotificationRefresh> {
  if (role !== 'branch_admin' && role !== 'super_admin') throw new Error('Invalid staff notification role.')
  let supabase: Awaited<ReturnType<typeof requireSuperAdmin>>['supabase']
  let branchId: string | null = null
  if (role === 'branch_admin') {
    const authorization = await requireBranchAdmin()
    supabase = authorization.supabase
    branchId = authorization.branchId
  } else {
    supabase = (await requireSuperAdmin()).supabase
  }
  const [{ data: claims, error: claimsError }, { data: profileId, error: profileError }] = await Promise.all([
    supabase.auth.getClaims(),
    supabase.rpc('current_profile_id'),
  ])
  const subject = claims?.claims?.sub
  if (claimsError || profileError || typeof subject !== 'string' || !uuidPattern.test(subject) ||
      typeof profileId !== 'string' || !uuidPattern.test(profileId) ||
      subject.toLowerCase() !== profileId.toLowerCase()) {
    throw new Error('Staff notification identity is unavailable.')
  }
  if (role === 'branch_admin' && (typeof branchId !== 'string' || !uuidPattern.test(branchId))) {
    throw new Error('Staff notification branch is unavailable.')
  }
  const scope: StaffNotificationScope = { role, profileId: profileId.toLowerCase(), branchId }
  const { data, error } = await supabase.rpc('get_my_staff_notifications', { p_limit: 20 })
  const snapshot = error
    ? { ...staffNotificationError, status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' as const : 'error' as const }
    : parseNotificationSnapshot(data, role, 20)
  const [{ data: currentRole, error: roleError }, { data: currentBranch, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'),
    role === 'branch_admin' ? supabase.rpc('current_branch_id') : Promise.resolve({ data: null, error: null }),
  ])
  if (roleError || branchError || currentRole !== role || currentBranch !== branchId) {
    throw new Error('Staff notification authorization changed during refresh.')
  }
  return { scope, snapshot }
}
