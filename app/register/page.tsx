import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { RegisterForm } from './register-form'

export default async function RegisterPage() {
  const branding = await getPublicShopBranding()
  return <RegisterForm shopName={branding.shop_name} />
}
