import { getPublicShopBranding } from '@/lib/public/shop-branding'
import type { Metadata } from '@/web/metadata'
import { cookies } from '@/web/customer-context.mjs'
import { redirect } from '@/web/nav'
import { resolveStaffOnboardingContext, recordStaffOnboarding } from '../../../../lib/auth/staff-onboarding'
import { createClient } from '../../../../lib/supabase/server'
import { StaffInvitePasswordForm } from './staff-invite-password-form'

export const metadata: Metadata = { title: 'Set staff password', robots: { index: false, follow: false }, referrer: 'no-referrer' }

export default async function StaffInviteSetupPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  const store = await cookies()
  const marker = store.get('swiftpress_staff_invite_setup')?.value
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (!marker || claimsError || !claims || claims.claims?.sub !== marker) redirect('/auth/staff-invite/error')
  try {
    const context = await resolveStaffOnboardingContext(claims.claims)
    await recordStaffOnboarding(context, 'check_setup')
  } catch { redirect('/auth/staff-invite/error') }
  return <StaffInvitePasswordForm shopName={shopName} />
}
