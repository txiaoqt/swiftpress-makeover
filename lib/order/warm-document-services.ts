import 'server-only'

// Coalesce only the speculative connection work. Readiness and permissions
// for real uploads are always checked independently.
let nextProbe = 0

async function warm(base: string | undefined, secret: string | undefined) {
  if (!base || !secret) return
  const url = new URL(base)
  if (url.protocol !== 'https:' || !url.hostname.endsWith('.azurecontainerapps.io') ||
      url.username || url.password || url.search || url.hash) return
  url.pathname = url.pathname.replace(/\/+$/, '') + '/readyz'
  const response = await fetch(url, {
    headers: { Authorization: 'Bearer ' + secret },
    redirect: 'error',
    cache: 'no-store',
    signal: AbortSignal.timeout(15_000),
  })
  await response.text()
}

export function warmDocumentServices() {
  const now = Date.now()
  if (now < nextProbe) return
  nextProbe = now + 45_000
  // No polling or keepalive timer. A failed probe must never block the draft.
  void Promise.allSettled([
    warm(process.env.SWIFTPRESS_FILE_VALIDATOR_URL, process.env.SWIFTPRESS_VALIDATOR_SHARED_SECRET),
    warm(process.env.SWIFTPRESS_FILE_ANALYZER_URL, process.env.SWIFTPRESS_AFA_SHARED_SECRET),
  ])
}
