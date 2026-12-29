import { request } from './nav.jsx'
import { createClient } from '@/lib/supabase/client'

// The SPA mounts one page at a time. Only the two HTTP-only cookie projections
// are shared during its render. Role and identity checks are always independent.
let active
export function openCustomerRead(signal) {
  const scope = { signal }
  active = scope
  const { data: { subscription } } = createClient().auth.onAuthStateChange(event => {
    if (event !== 'INITIAL_SESSION') scope.pending = undefined
  })
  const close = () => {
    if (active === scope) active = undefined
    subscription.unsubscribe()
    signal.removeEventListener('abort', close)
  }
  signal.addEventListener('abort', close, { once: true })
  return close
}

export function cookies() {
  if (!active || active.signal.aborted) return fetchContext()
  return active.pending ??= fetchContext(active.signal)
}

// Expose only the selected branch and the presence of the recovery marker.
// Both the original role RPC and public_active_branches check still run.
async function fetchContext(signal) {
  const { branch, recovery } = await request('/', { 'X-Session-Context': '1' }, undefined, signal)
  if (typeof recovery !== 'boolean' || !(branch === null || typeof branch === 'string')) {
    throw Error('Invalid session context')
  }
  return {
    get(key) {
      if (key === 'swiftpress_password_recovery') return recovery ? { value: 'present' } : undefined
      if (key === 'swiftpress_selected_branch') return branch ? { value: branch } : undefined
      throw Error('Private cookie access denied')
    },
  }
}
