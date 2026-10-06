import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { ForgotPasswordForm } from './forgot-password-form'

export default async function ForgotPasswordPage() {
  const branding = await getPublicShopBranding()
  return <ForgotPasswordForm shopName={branding.shop_name} />
}
