import { CustomerHeader as Header, type CustomerHeaderProps } from './customer-header'
import { getNotifications } from '../../lib/notifications/server'
export async function CustomerHeader(props: CustomerHeaderProps) {
  const notifications = await getNotifications('customer')
  return <Header {...props} notifications={notifications} />
}
