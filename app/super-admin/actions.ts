'use server'

import { signOutStaff } from '../../lib/auth/staff-sign-out'

export async function superAdminSignOutAction() {
  return signOutStaff()
}
