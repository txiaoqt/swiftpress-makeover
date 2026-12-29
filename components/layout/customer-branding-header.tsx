import { CustomerHeader as Header, type CustomerHeaderProps } from './customer-header'
import { getPublicShopBranding } from '../../lib/public/shop-branding'
import { customerWorkspaceOwnsHeader } from '../../lib/presentation/customer-navigation'

export async function CustomerHeader(props: Omit<CustomerHeaderProps, 'shopName'>) {
  if (customerWorkspaceOwnsHeader(props.variant)) return null
  const branding = await getPublicShopBranding()
  return <Header {...props} shopName={branding.shop_name} />
}
