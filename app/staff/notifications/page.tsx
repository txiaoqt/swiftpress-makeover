import { NotificationList } from '../../../components/notifications/notification-list'
import { getNotifications } from '../../../lib/notifications/server'
export default async function NotificationsPage() {
 const snapshot = await getNotifications('branch_admin', 50)
 return <main className="mx-auto max-w-5xl px-5 py-8"><h1 className="mb-6 text-2xl font-bold text-[#123f5b]">Notifications</h1><NotificationList snapshot={snapshot} role="branch_admin" /></main>
}
