import type { NotificationSnapshot } from './types'

export type StaffNotificationScope = {
  role: 'branch_admin' | 'super_admin'
  profileId: string
  branchId: string | null
}

export type StaffNotificationRefresh = {
  scope: StaffNotificationScope
  snapshot: NotificationSnapshot
}

export const staffNotificationError: NotificationSnapshot = {
  status: 'error', notifications: [], unreadCount: 0,
}

export function staffNotificationScopeKey(scope: StaffNotificationScope): string {
  return `${scope.role}:${scope.profileId}:${scope.branchId ?? ''}`
}

/** A response from a different staff session must never reach the panel or badge. */
export function staffRefreshSnapshot(
  expected: StaffNotificationScope,
  result: StaffNotificationRefresh,
): NotificationSnapshot {
  if (!result || !result.scope || result.scope.role !== expected.role ||
      result.scope.profileId !== expected.profileId || result.scope.branchId !== expected.branchId) {
    return staffNotificationError
  }
  const snapshot = result.snapshot
  if (!snapshot || !['loaded', 'missing', 'error'].includes(snapshot.status) ||
      !Array.isArray(snapshot.notifications) || !Number.isSafeInteger(snapshot.unreadCount) ||
      snapshot.unreadCount < 0 || (snapshot.status !== 'loaded' &&
        (snapshot.notifications.length !== 0 || snapshot.unreadCount !== 0))) {
    return staffNotificationError
  }
  return snapshot
}
