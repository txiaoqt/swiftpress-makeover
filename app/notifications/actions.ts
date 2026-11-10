'use server'
import { getNotifications, getStaffNotificationRefresh, notificationClient } from '../../lib/notifications/server'
import { parseNotificationSnapshot, uuidPattern, type NotificationRole, type NotificationSnapshot } from '../../lib/notifications/types'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import type { CustomerNotificationRefresh } from '../../lib/notifications/customer-refresh'
import type { StaffNotificationRefresh, StaffNotificationScope } from '../../lib/notifications/staff-refresh'
function validRole(role: unknown): role is NotificationRole { return role === 'customer' || role === 'branch_admin' || role === 'super_admin' }
export async function loadNotificationsAction(role: NotificationRole) {
  if (!validRole(role)) return { status: 'error' as const, notifications: [], unreadCount: 0 }
  return getNotifications(role)
}
export async function loadCustomerNotificationRefreshAction(): Promise<CustomerNotificationRefresh> {
  const { supabase, customerId } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_my_notifications', { p_limit: 20 })
  const snapshot: NotificationSnapshot = error
    ? { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' : 'error', notifications: [], unreadCount: 0 }
    : parseNotificationSnapshot(data, 'customer', 20)
  return { customerId, snapshot }
}
export async function loadStaffNotificationRefreshAction(role: StaffNotificationScope['role']): Promise<StaffNotificationRefresh> {
  return getStaffNotificationRefresh(role)
}
export async function markNotificationReadAction(role: NotificationRole, id: string): Promise<{ status: 'success' | 'missing' | 'error' }> {
  if (!validRole(role) || typeof id !== 'string' || !uuidPattern.test(id)) return { status: 'error' }
  const { supabase } = await notificationClient(role)
  const { data, error } = await supabase.rpc(role === 'customer' ? 'mark_my_notification_read' : 'mark_my_staff_notification_read', { p_notification_id: id })
  if (error) return { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' : 'error' }
  return { status: data === true ? 'success' : 'error' }
}

export async function markAllNotificationsReadAction(role: NotificationRole): Promise<{ status: 'success' | 'missing' | 'error' }> {
  if (!validRole(role)) return { status: 'error' }
  const { supabase } = await notificationClient(role)
  const { data, error } = await supabase.rpc(role === 'customer'
    ? 'mark_all_my_notifications_read'
    : 'mark_all_my_staff_notifications_read')
  if (error) return { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' : 'error' }
  return { status: data === true ? 'success' : 'error' }
}
