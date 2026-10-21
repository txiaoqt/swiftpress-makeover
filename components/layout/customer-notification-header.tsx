import { CustomerHeader as Header } from './customer-branding-header'
import type { CustomerHeaderProps } from './customer-header'
import { getNotifications } from '../../lib/notifications/server'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
export async function CustomerHeader(props: Omit<CustomerHeaderProps, 'shopName'>) {
  const { customerId } = await requireRegisteredCustomer()
  const notifications = await getNotifications('customer')
  return <Header {...props} notificationProfileId={customerId} notifications={notifications} />
}
