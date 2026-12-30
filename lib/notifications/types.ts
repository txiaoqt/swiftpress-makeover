export type NotificationRole = 'customer' | 'branch_admin' | 'super_admin'
export type JsonValue = null | boolean | number | string | JsonValue[] | { [key: string]: JsonValue }
export type ConfigurationChange = { field: string; field_label: string; old_value: JsonValue; new_value: JsonValue; unit: string | null }
export type NotificationItem = {
  id: string; orderId: string | null; type: string; title: string; body: string
  readAt: string | null; createdAt: string; createdLabel: string
  data: Record<string, JsonValue>; changes: ConfigurationChange[]
}
export type NotificationSnapshot = {
  status: 'loaded' | 'missing' | 'error'; notifications: NotificationItem[]; unreadCount: number
}
export const emptySnapshot: NotificationSnapshot = { status: 'missing', notifications: [], unreadCount: 0 }
export const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const customerTypes = new Set(['confirmed', 'processing', 'ready_for_claiming', 'completed'])
const staffTypes = new Set(['tarpaulin_approved', 'tarpaulin_changes_requested', 'inventory_low_stock', 'inventory_out_of_stock', 'global_configuration_changed', 'interbranch_transfer_requested', 'interbranch_transfer_decided'])
const dateTime = new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Manila' })
function record(value: unknown): value is Record<string, unknown> { return typeof value === 'object' && value !== null && !Array.isArray(value) }
function json(value: unknown): value is JsonValue {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return true
  if (typeof value === 'number') return Number.isFinite(value)
  if (Array.isArray(value)) return value.every(json)
  return record(value) && Object.values(value).every(json)
}
function nullableId(value: unknown): value is string | null { return value === null || (typeof value === 'string' && uuidPattern.test(value)) }
function date(value: unknown): value is string { return typeof value === 'string' && Number.isFinite(Date.parse(value)) }
export function parseNotificationSnapshot(value: unknown, role: NotificationRole, limit: number): NotificationSnapshot {
  const invalid: NotificationSnapshot = { status: 'error', notifications: [], unreadCount: 0 }
  if (!record(value) || !Array.isArray(value.notifications) || value.notifications.length > limit || !Number.isSafeInteger(value.unread_count) || (value.unread_count as number) < 0) return invalid
  const notifications: NotificationItem[] = []
  const ids = new Set<string>()
  for (const item of value.notifications) {
    if (!record(item) || typeof item.id !== 'string' || !uuidPattern.test(item.id) || ids.has(item.id) || !nullableId(item.order_id) || typeof item.title !== 'string' || !item.title.trim() || typeof item.body !== 'string' || !item.body.trim() || !(item.read_at === null || date(item.read_at)) || !date(item.created_at) || !record(item.data) || !json(item.data)) return invalid
    const type = role === 'customer' ? item.type : item.event_type
    if (typeof type !== 'string' || !(role === 'customer' ? customerTypes : staffTypes).has(type)) return invalid
    if (role !== 'customer' && (typeof item.branch_id !== 'string' || !uuidPattern.test(item.branch_id) || typeof item.event_id !== 'string' || !uuidPattern.test(item.event_id) || !nullableId(item.inventory_item_id))) return invalid
    if (role === 'super_admin' && !type.startsWith('inventory_') && !['interbranch_transfer_requested', 'interbranch_transfer_decided'].includes(type)) return invalid
    const data = item.data as Record<string, JsonValue>
    const changes: ConfigurationChange[] = []
    if (role === 'customer' || type.startsWith('tarpaulin_')) {
      if (typeof data.order_reference !== 'string' || item.order_id === null) return invalid
      if (role !== 'customer' && (!Number.isSafeInteger(data.revision_version) || (data.revision_version as number) < 1 || data.order_id !== item.order_id || data.event_type !== type || (type === 'tarpaulin_changes_requested' && typeof data.change_request !== 'string'))) return invalid
    }
    // The original demo seed contains display-only alerts without a stock snapshot.
    // Match both the event and recipient fixture before using that smaller contract.
    const preview = type === 'inventory_out_of_stock' && item.order_id === null &&
      item.event_id === 'a0000000-2026-4000-8000-000000000099' &&
      item.id === (role === 'branch_admin' ? 'a0000000-2026-4000-8000-000000000001' : 'a0000000-2026-4000-8000-000000000002') &&
      item.title === 'DEMO: Out-of-stock alert' && item.inventory_item_id !== null &&
      data.swiftpress_demo_fixture === 'swiftpress-demo-preview-v1' && data.preview_only === true &&
      typeof data.inventory_item_name === 'string' && data.inventory_item_name.trim().length > 0
    if (type.startsWith('inventory_') && !preview) {
      if (data.branch_id !== item.branch_id || data.inventory_item_id !== item.inventory_item_id || typeof data.branch_name !== 'string' || typeof data.item_code !== 'string' || typeof data.item_display_name !== 'string' || typeof data.base_unit !== 'string' || typeof data.quantity_on_hand !== 'number' || data.quantity_on_hand < 0 || typeof data.minimum_threshold !== 'number' || data.minimum_threshold < 0 || data.stock_status !== type.slice(10)) return invalid
    }
    if (type === 'global_configuration_changed') {
      if (typeof data.configuration_area !== 'string' || typeof data.configuration_label !== 'string' || data.actor_role !== 'super_admin' || !(data.service_code === null || typeof data.service_code === 'string') || !(data.service_label === null || typeof data.service_label === 'string') || !Array.isArray(data.changes) || data.changes.length === 0) return invalid
      for (const change of data.changes) {
        if (!record(change) || typeof change.field !== 'string' || typeof change.field_label !== 'string' || !json(change.old_value) || !json(change.new_value) || !(change.unit === null || typeof change.unit === 'string')) return invalid
        changes.push(change as ConfigurationChange)
      }
    }
    if (type === 'interbranch_transfer_requested' || type === 'interbranch_transfer_decided') {
      const actorKey = type === 'interbranch_transfer_requested' ? 'requesting_actor_id' : 'deciding_actor_id'
      if (!nullableId(data.request_id) || data.request_id === null ||
        (type === 'interbranch_transfer_decided' && data.decision !== 'approved' && data.decision !== 'rejected') ||
        (type === 'interbranch_transfer_requested' && 'decision' in data) ||
        !nullableId(data.requesting_branch_id) || data.requesting_branch_id === null ||
        !nullableId(data.fulfilling_branch_id) || data.fulfilling_branch_id === null ||
        data.requesting_branch_id === data.fulfilling_branch_id ||
        (type === 'interbranch_transfer_requested' ? item.branch_id !== data.fulfilling_branch_id :
          item.branch_id !== data.requesting_branch_id && item.branch_id !== data.fulfilling_branch_id) ||
        !nullableId(data.inventory_item_id) || data.inventory_item_id === null ||
        data.inventory_item_id !== item.inventory_item_id || item.order_id !== null ||
        typeof data.quantity_base !== 'number' || data.quantity_base <= 0 ||
        typeof data.selected_quantity !== 'number' || data.selected_quantity <= 0 ||
        typeof data.selected_unit !== 'string' || !data.selected_unit ||
        !nullableId(data[actorKey]) || data[actorKey] === null) return invalid
    }
    ids.add(item.id)
    notifications.push({ id: item.id, orderId: item.order_id, type: preview ? 'demo_preview' : type, title: item.title, body: item.body, data, changes, readAt: item.read_at, createdAt: item.created_at, createdLabel: dateTime.format(new Date(item.created_at)) })
  }
  if (notifications.some((n, i) => i > 0 && Date.parse(notifications[i - 1].createdAt) < Date.parse(n.createdAt)) || (value.unread_count as number) < notifications.filter(n => n.readAt === null).length) return invalid
  return { status: 'loaded', notifications, unreadCount: value.unread_count as number }
}
export function notificationHref(item: NotificationItem, role: NotificationRole): string | null {
  if (role === 'customer' && item.orderId) return `/orders/${item.orderId}`
  if (item.type.startsWith('tarpaulin_') && item.orderId) return `/staff/tarpaulin/${item.orderId}`
  if (item.type.startsWith('inventory_')) return role === 'super_admin' ? '/super-admin/inventory' : '/staff/inventory'
  if (item.type === 'interbranch_transfer_requested' || item.type === 'interbranch_transfer_decided') return role === 'super_admin' ? '/super-admin/inventory/transfers' : '/staff/inventory/transfers'
  return null
}
