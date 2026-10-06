import { CustomerHeader as Header, type CustomerHeaderProps } from './customer-header'
import { getPublicShopBranding } from '../../lib/public/shop-branding'

export async function CustomerHeader(props: Omit<CustomerHeaderProps, 'shopName'>) {
  const branding = await getPublicShopBranding()
  return <Header {...props} shopName={branding.shop_name} />
}
