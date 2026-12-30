// This project's primary database is in Ireland. Leave other projects on
// automatic routing. Reuse the service screen's cookie read to warm the worker.
export function draftTransport(project, send) {
  let useAutomaticUntil = 0
  return async (path, options, page) => {
    const headers = options.headers
    const starting = path === '/order/new' && headers['X-Start-Order']
    const draft = /^\/order\/draft\/[a-f0-9-]{36}$/i.test(page)
    const setup = draft && path.split('?')[0] === page &&
      (!headers['X-Action'] || headers['X-Action'] === 'savePendingDocumentPreferences')
    const checking = path === '/' && headers['X-Session-Context'] === '1'
    if (project !== 'https://xmnjzalsoamrqsliybqr.supabase.co' ||
        (!setup && (page !== '/order/new' || (!starting && !checking))) || Date.now() < useAutomaticUntil) {
      return send(path, options)
    }

    try {
      const response = await send(path, { ...options, headers: { ...headers, 'x-region': 'eu-west-1' } })
      if (response.status < 500) return response
      useAutomaticUntil = Date.now() + 60_000
      if (!checking) return response
    } catch (error) {
      if (options.signal?.aborted) throw error
      useAutomaticUntil = Date.now() + 60_000
      if (!checking) throw error
    }
    // Only the cookie read may be retried. A lost draft response can still
    // mean a committed order session, so never replay the creation request.
    return send(path, options)
  }
}
