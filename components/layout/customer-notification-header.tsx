import { CustomerHeader as Header } from './customer-branding-header'
import type { CustomerHeaderProps } from './customer-header'
import { getNotifications } from '../../lib/notifications/server'
export async function CustomerHeader(props: Omit<CustomerHeaderProps, 'shopName'>) {
  const notifications = await getNotifications('customer')
  return <Header {...props} notifications={notifications} />
}
