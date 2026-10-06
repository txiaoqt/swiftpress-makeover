import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { LoginForm } from './login-form'

export default async function LoginPage() {
  const branding = await getPublicShopBranding()
  return <LoginForm shopName={branding.shop_name} />
}
