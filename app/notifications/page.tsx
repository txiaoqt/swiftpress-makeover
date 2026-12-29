import { Suspense } from 'react'
import { CustomerHeader } from '../../components/layout/customer-branding-header'
import { NotificationList } from '../../components/notifications/notification-list'
import { getNotifications } from '../../lib/notifications/server'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'

export default async function NotificationsPage() {
  const { customerId } = await requireRegisteredCustomer()
  const snapshot = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer'
    ? null : await getNotifications('customer', 50)

  return <>
    {snapshot && <CustomerHeader variant="dashboard" notificationProfileId={customerId} notifications={snapshot} />}
    <main className="mx-auto max-w-5xl px-5 py-8">
      <h1 className="mb-6 text-2xl font-bold text-[#123f5b]">Notifications</h1>
      {snapshot ? <NotificationList snapshot={snapshot} role="customer" /> : (
        <Suspense fallback={<p role="status" className="text-sm text-slate-600">Loading notifications…</p>}>
          <CustomerNotificationHistory />
        </Suspense>
      )}
    </main>
  </>
}

async function CustomerNotificationHistory() {
  const snapshot = await getNotifications('customer', 50)
  return <NotificationList snapshot={snapshot} role="customer" />
}
