import type { NotificationSnapshot } from './types'

export type CustomerNotificationRefresh = { customerId: string; snapshot: NotificationSnapshot }

/** Never expose a response authorized for a different signed-in customer. */
export function customerRefreshSnapshot(customerId: string, result: CustomerNotificationRefresh): NotificationSnapshot {
  return result.customerId === customerId ? result.snapshot : { status: 'error', notifications: [], unreadCount: 0 }
}
