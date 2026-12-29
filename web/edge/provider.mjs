// A stalled provider connection should not consume the whole request deadline.
// Authorize only named, read-only operations. Never resubmit credentials or writes.
const identityReads = new Set([
  '/rest/v1/rpc/current_user_role',
  '/rest/v1/rpc/current_branch_id',
  '/rest/v1/rpc/get_super_admin_staff_management',
])
export function providerTransport(send, origin, client, deadline = 3000) {
  return async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : input)
    if (url.origin !== origin) return send(input, init)
    const options = client ? { ...init, client } : { ...init }
    const method = (options.method || 'GET').toUpperCase()
    const read = method === 'GET' &&
      (/^\/auth\/v1\/(user|\.well-known\/jwks\.json|admin\/users\/[0-9a-f-]{36})$/i.test(url.pathname))
    const lookup = method === 'POST' && identityReads.has(url.pathname) && typeof options.body === 'string'
    if (input instanceof Request || (!read && !lookup)) return send(input, options)
    // Leave room for role and branch checks within the form's 12s budget.
    const budget = read ? Math.min(deadline, 2200) : deadline
    const timer = AbortSignal.timeout(budget)
    const signal = options.signal ? AbortSignal.any([options.signal, timer]) : timer
    try {
      const response = await send(input, { ...options, signal })
      if (!read || options.signal?.aborted) return response
      if ([500, 502, 503, 504].includes(response.status)) {
        void response.body?.cancel().catch(() => {})
      } else {
        // Auth reads are small JSON responses. A dropped body after HTTP 200
        // should get the same recovery as a dropped connection before headers.
        if (response.ok && response.body) await response.clone().arrayBuffer()
        return response
      }
    } catch (error) {
      if (options.signal?.aborted || (!timer.aborted && !(read && error instanceof TypeError))) throw error
    }
    options.signal?.throwIfAborted()
    const retry = AbortSignal.timeout(budget)
    return send(input, { ...options, signal: options.signal ? AbortSignal.any([options.signal, retry]) : retry })
  }
}
