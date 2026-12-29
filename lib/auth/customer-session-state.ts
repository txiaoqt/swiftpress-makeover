import { cookies } from '@/web/customer-context.mjs'
import { selectedBranchCookieName } from './selected-branch'

const passwordRecoveryCookieName =
  'swiftpress_password_recovery'

export async function clearCustomerTransientSessionState() {
  const cookieStore = await cookies()

  cookieStore.delete(selectedBranchCookieName)
  cookieStore.delete(passwordRecoveryCookieName)
}