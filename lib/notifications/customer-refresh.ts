import type { NotificationSnapshot } from './types'

export type CustomerNotificationRefresh = { customerId: string; snapshot: NotificationSnapshot }

/** Never expose a response authorized for a different signed-in customer. */
export function customerRefreshSnapshot(customerId: string, result: CustomerNotificationRefresh): NotificationSnapshot {
  return result.customerId === customerId ? result.snapshot : { status: 'error', notifications: [], unreadCount: 0 }
}

/** Only finalized customer order routes consume notification invalidations as route hints. */
export function customerOrderRefreshPath(path: string): boolean {
  return path === '/orders' || /^\/orders\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(path)
}
