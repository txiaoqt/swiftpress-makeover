import { boundedProviderFetch } from '../backend/bounded-fetch'
import { createServerClient } from '@supabase/ssr'
import { cookies } from '@/web/customer-context.mjs'

import { getPortalCookieOptions, getSupabasePublicConfig } from './config'

export async function createClient() {
  const { url, publishableKey } = getSupabasePublicConfig()
  const cookieStore = await cookies()

  return createServerClient(url, publishableKey, {
    cookieOptions: getPortalCookieOptions(),
    global: { fetch: boundedProviderFetch() },
    cookies: {
      getAll() {
        return cookieStore.getAll()
      },
      setAll(cookiesToSet) {
        try {
          cookiesToSet.forEach(({ name, value, options }) => {
            cookieStore.set(name, value, options)
          })
        } catch {
          // Server Components cannot write cookies.
          // The root Proxy owns the session-refresh cookie write path.
        }
      },
    },
  })
}
