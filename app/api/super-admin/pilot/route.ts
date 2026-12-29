import { requireSuperAdmin } from '@/lib/auth/super-admin'
import { getStaffNotificationRefresh } from '@/lib/notifications/server'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { getBranchManagement } from '@/lib/super-admin/branch-management'
import { dashboardFilters, getDashboard } from '@/lib/super-admin/dashboard'
import { closeOrder, readSuperAdminOrderFinancialState, resolveProviderAttempt } from '@/lib/payments/mr08-actions'
import { markAllNotificationsReadAction, markNotificationReadAction } from '@/app/notifications/actions'
import { activateBranchAction, createBranchAction, deactivateBranchAction } from '@/app/super-admin/branches/actions'
import { activateExistingStaffAction, createStaffAction, deactivateStaffAction, reconcileStaffOnboardingAction } from '@/app/super-admin/staff/actions'

const headers = { 'Cache-Control': 'private, no-store', Vary: 'Cookie' }
const reject = (status: number) => new Response(null, { status, headers })
const reply = (value: unknown) => Response.json(value, { headers })

// Only the local preview proxy forwards this contract. Never enable it in production.
function local(request: Request) {
  return process.env.NODE_ENV === 'development' &&
    request.headers.get('x-swiftpress-pilot') === '1' &&
    ['127.0.0.1:3000', '127.0.0.1:5173'].includes(request.headers.get('host') ?? '')
}

export async function GET(request: Request) {
  if (!local(request)) return reject(404)
  const params = new URL(request.url).searchParams
  const view = params.get('view')
  if (view === 'shell') {
    const [{ profileId }, branding, branches] = await Promise.all([
      requireSuperAdmin(), getPublicShopBranding(), getBranchManagement(),
    ])
    return reply({ profileId, shopName: branding.shop_name, branches })
  }

  const { profileId } = await requireSuperAdmin()
  if (request.headers.get('x-staff-profile') !== profileId) return reject(403)
  if (view === 'scope') return reply(true)
  if (view === 'notifications') return reply(await getStaffNotificationRefresh('super_admin'))
  if (view !== 'dashboard') return reject(404)
  params.delete('view')
  let filters
  try {
    const values = Object.fromEntries(Array.from(params.keys(), key => {
      const list = params.getAll(key)
      return [key, list.length === 1 ? list[0] : list]
    }))
    filters = dashboardFilters(values)
  } catch (error) {
    return reply({ invalid: error instanceof Error ? error.message : 'Invalid dashboard filters.' })
  }
  return reply(await getDashboard(filters))
}

export async function POST(request: Request) {
  if (!local(request)) return reject(404)
  if (request.headers.get('origin') !== 'http://127.0.0.1:5173' ||
      request.headers.get('sec-fetch-site') !== 'same-origin') return reject(403)
  const { supabase, profileId } = await requireSuperAdmin()
  if (request.headers.get('x-staff-profile') !== profileId) return reject(403)
  if (Number(request.headers.get('content-length') ?? Infinity) > 65_536) return reject(413)
  const form = await request.formData().catch(() => null)
  if (!form || Array.from(form.values()).some(value => typeof value !== 'string')) return reject(400)
  const field = (key: string) => String(form.get(key) ?? '')
  const initial = { status: 'idle' as const, message: '' }
  // Fixed operations only. The existing actions retain input and business checks.
  switch (new URL(request.url).searchParams.get('action')) {
    case 'create-branch': return reply(await createBranchAction(initial, form))
    case 'activate-branch': return reply(await activateBranchAction(initial, form))
    case 'deactivate-branch': return reply(await deactivateBranchAction(initial, form))
    case 'create-staff': return reply(await createStaffAction(initial, form))
    case 'activate-staff': return reply(await activateExistingStaffAction(initial, form))
    case 'deactivate-staff': return reply(await deactivateStaffAction(initial, form))
    case 'reconcile-staff': return reply(await reconcileStaffOnboardingAction(initial, form))
    case 'read-one': return reply(await markNotificationReadAction('super_admin', field('id')))
    case 'read-all': return reply(await markAllNotificationsReadAction('super_admin'))
    case 'lookup': return reply(await readSuperAdminOrderFinancialState(field('reference')))
    case 'resolve': return reply(await resolveProviderAttempt(field('orderId'), field('paymentId'), field('reference'), field('confirmed') === 'true'))
    case 'close': return reply(await closeOrder(field('orderId'), field('reason'), field('safeStop') === 'true'))
    case 'logout': {
      const { error } = await supabase.auth.signOut({ scope: 'local' })
      return error ? reject(503) : reply({ signedOut: true })
    }
    default: return reject(404)
  }
}
