import { getPublicShopBranding } from '@/lib/public/shop-branding'
import type { Metadata } from 'next'
import { cookies } from 'next/headers'
import { redirect } from 'next/navigation'
import { createClient } from '../../../../lib/supabase/server'
import { StaffInvitePasswordForm } from './staff-invite-password-form'

export const dynamic = 'force-dynamic'
export const metadata: Metadata = { title: 'Set staff password', robots: { index: false, follow: false }, referrer: 'no-referrer' }

export default async function StaffInviteSetupPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  const store = await cookies()
  const marker = store.get('swiftpress_staff_invite_setup')?.value
  const supabase = await createClient()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  const [{ data: role, error: roleError }, { data: branchId, error: branchError }] = await Promise.all([
    supabase.rpc('current_user_role'), supabase.rpc('current_branch_id'),
  ])
  if (!marker || claimsError || claims?.claims?.sub !== marker || roleError || branchError ||
      role !== 'branch_admin' || typeof branchId !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(branchId)) redirect('/auth/staff-invite/error')
  return <StaffInvitePasswordForm shopName={shopName} />
}
