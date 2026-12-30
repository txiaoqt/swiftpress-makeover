import { Outlet, useLocation } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { CustomerHeader } from '@/components/layout/customer-header'
import { requireRegisteredCustomer } from '@/lib/auth/registered-customer'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { loadCustomerNotificationRefreshAction } from '@/app/notifications/actions.ts?rpc'
import { customerRefreshSnapshot } from '@/lib/notifications/customer-refresh'

const emptyNotifications = { status: 'error', notifications: [], unreadCount: 0 }

export function CustomerWorkspace() {
  const { pathname, search } = useLocation()
  const navigation = useQuery({
    queryKey: ['customer', 'workspace-navigation'],
    queryFn: async ({ signal }) => {
      const [{ customerId }, branding] = await Promise.all([
        requireRegisteredCustomer(),
        getPublicShopBranding(),
      ])
      signal.throwIfAborted()
      return { customerId, shopName: branding.shop_name }
    },
  })
  const customerId = navigation.data?.customerId
  const notifications = useQuery({
    queryKey: ['customer', customerId, 'workspace-notifications', pathname, search],
    enabled: !!customerId,
    placeholderData: (previous, previousQuery) => (
      previousQuery?.queryKey[1] === customerId ? previous : undefined
    ),
    queryFn: async ({ signal }) => {
      const fresh = await loadCustomerNotificationRefreshAction()
      signal.throwIfAborted()
      return customerRefreshSnapshot(customerId, fresh)
    },
  })

  return <div className="customer-workspace">
    {navigation.data ? (
      <CustomerHeader
        variant="dashboard"
        shopName={navigation.data.shopName}
        notificationProfileId={customerId}
        notifications={notifications.data ?? emptyNotifications}
      />
    ) : <div aria-hidden="true" className="h-14 bg-[#123f5b] sm:h-[68px]" />}
    <Outlet />
  </div>
}
