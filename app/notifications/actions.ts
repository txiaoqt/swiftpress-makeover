'use server'
import { getNotifications, notificationClient } from '../../lib/notifications/server'
import { uuidPattern, type NotificationRole } from '../../lib/notifications/types'
function validRole(role: unknown): role is NotificationRole { return role === 'customer' || role === 'branch_admin' || role === 'super_admin' }
export async function loadNotificationsAction(role: NotificationRole) {
  if (!validRole(role)) return { status: 'error' as const, notifications: [], unreadCount: 0 }
  return getNotifications(role)
}
export async function markNotificationReadAction(role: NotificationRole, id: string): Promise<{ status: 'success' | 'missing' | 'error' }> {
  if (!validRole(role) || typeof id !== 'string' || !uuidPattern.test(id)) return { status: 'error' }
  const { supabase } = await notificationClient(role)
  const { data, error } = await supabase.rpc(role === 'customer' ? 'mark_my_notification_read' : 'mark_my_staff_notification_read', { p_notification_id: id })
  if (error) return { status: error.code === 'PGRST202' || error.code === '42883' ? 'missing' : 'error' }
  return { status: data === true ? 'success' : 'error' }
}
