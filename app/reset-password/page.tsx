import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'
import { createClient } from '../../lib/supabase/server'
import { ResetPasswordForm } from './reset-password-form'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

export default async function ResetPasswordPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  const cookieStore = await cookies()

  const recoveryMarker =
    cookieStore.get(passwordRecoveryCookieName)?.value

  if (recoveryMarker !== 'active') {
    redirect('/forgot-password')
  }

  const supabase = await createClient()

  const { data, error } =
    await supabase.auth.getClaims()

  if (
    error ||
    !data?.claims?.sub
  ) {
    redirect('/forgot-password')
  }

  return <ResetPasswordForm shopName={shopName} />
}