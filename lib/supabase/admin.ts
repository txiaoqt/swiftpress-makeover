import 'server-only'

import { createClient } from '@supabase/supabase-js'

import { getSupabasePublicConfig } from './config'

export function createAdminClient(customFetch?: typeof fetch) {
  const { url } = getSupabasePublicConfig()
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY

  if (!serviceRoleKey) {
    throw new Error('Supabase service-role credentials are not configured.')
  }

  return createClient(url, serviceRoleKey, {
    ...(customFetch ? { global: { fetch: customFetch } } : {}),
    auth: {
      autoRefreshToken: false,
      persistSession: false,
      detectSessionInUrl: false,
    },
  })
}
