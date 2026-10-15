import { CustomerHeader } from '../../components/layout/customer-branding-header'
import { NotificationList } from '../../components/notifications/notification-list'
import { getNotifications } from '../../lib/notifications/server'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
export default async function NotificationsPage() {
 const { customerId } = await requireRegisteredCustomer()
 const snapshot = await getNotifications('customer', 50)
 return <><CustomerHeader variant="dashboard" notificationProfileId={customerId} notifications={snapshot} /><main className="mx-auto max-w-5xl px-5 py-8"><h1 className="mb-6 text-2xl font-bold text-[#123f5b]">Notifications</h1><NotificationList snapshot={snapshot} role="customer" /></main></>
}
