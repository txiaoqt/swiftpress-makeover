'use server'

import { signOutStaff } from '../../lib/auth/staff-sign-out'

export async function branchAdminSignOutAction() {
  return signOutStaff()
}
