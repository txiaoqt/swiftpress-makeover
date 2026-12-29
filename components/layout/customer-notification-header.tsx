import { Suspense } from 'react'
import { CustomerHeader as Header, type CustomerHeaderProps } from './customer-header'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { getNotifications } from '../../lib/notifications/server'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import { customerWorkspaceOwnsHeader } from '../../lib/presentation/customer-navigation'
type Props = Omit<CustomerHeaderProps, 'shopName'>

export async function CustomerHeader(props: Props) {
  if (customerWorkspaceOwnsHeader(props.variant)) return null
  return (
    <Suspense fallback={<div aria-hidden="true" className="h-[68px] bg-[#123f5b] motion-safe:animate-pulse" />}>
      <VerifiedHeader {...props} />
    </Suspense>
  )
}

async function VerifiedHeader(props: Props) {
  const [{ customerId }, notifications, branding] = await Promise.all([
    requireRegisteredCustomer(),
    getNotifications('customer'),
    getPublicShopBranding(),
  ])
  return <Header {...props} notificationProfileId={customerId} shopName={branding.shop_name} notifications={notifications} />
}
