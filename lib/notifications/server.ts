import 'server-only'
import { requireRegisteredCustomer } from '../auth/registered-customer'
import { requireBranchAdmin } from '../auth/branch-admin'
import { requireSuperAdmin } from '../auth/super-admin'
import { parseNotificationSnapshot, type NotificationRole, type NotificationSnapshot } from './types'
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
