'use server'

import { redirect } from 'next/navigation'

import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { sendPasswordResetInstructions } from '../../../lib/auth/password-recovery'

export async function requestSuperAdminPasswordResetAction(_formData: FormData) {
  void _formData

  const { supabase } = await requireSuperAdmin()
  const { data: { user }, error: userError } = await supabase.auth.getUser()
  const email = user?.email?.trim().toLowerCase()

  if (userError || !email) redirect('/auth/error')

  let resetStatus: 'sent' | 'error' = 'error'

  try {
    const { error } = await sendPasswordResetInstructions(email)
    resetStatus = error ? 'error' : 'sent'
  } catch {
    resetStatus = 'error'
  }

  redirect(`/super-admin/account?tab=password&reset=${resetStatus}`)
}
