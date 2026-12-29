import 'server-only'
import { createClient } from '@supabase/supabase-js'
import { boundedProviderFetch } from '../backend/bounded-fetch'
import { getSupabasePublicConfig } from './config'

// Public projections must not inherit a changing browser session or refresh it.
// Uses only the existing anonymous grants; no service-role authority.
export function createPublicClient() {
  const { url, publishableKey } = getSupabasePublicConfig()
  return createClient(url, publishableKey, {
    global: { fetch: boundedProviderFetch() },
    // Skip GoTrue entirely. Public queries use the publishable key.
    accessToken: async () => null,
  })
}
