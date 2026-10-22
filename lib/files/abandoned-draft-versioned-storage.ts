import type { CatalogObject } from './abandoned-draft-storage-discovery'
import type { RemovalResult } from './abandoned-draft-eventual-cleanup'

// Qualified against Storage v1.80.2 route, version-predicated database DELETE,
// and version-specific backend keys. Never fall back to SDK remove([path]).
// A different provider version requires a new reviewed compatibility check.
export function versionedStorageRemoval(url: string, key: string, request: typeof fetch) {
  const origin = new URL(url)
  if (origin.protocol !== 'https:' || origin.username || origin.password || origin.pathname !== '/' || origin.search || origin.hash || !key) {
    throw new Error('Invalid managed Storage endpoint')
  }
  const base = origin.origin + '/storage/v1'
  const headers = { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }
  let qualified = false
  async function text(response: Response, maximum = 16_384): Promise<string> {
    // One-object responses only; do not read an unbounded provider body.
    if (!response.body) throw new Error('Missing Storage response')
    const reader = response.body.getReader(), chunks: Uint8Array[] = []
    let length = 0
    try {
      while (true) {
        const next = await reader.read()
        if (next.done) break
        length += next.value.byteLength
        if (length > maximum) throw new Error('Oversized Storage response')
        chunks.push(next.value)
      }
    } finally { await reader.cancel() }
    const bytes = new Uint8Array(length)
    let offset = 0
    for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length }
    return new TextDecoder().decode(bytes)
  }
  async function body(response: Response): Promise<unknown> { return JSON.parse(await text(response)) }
  return {
    async available() {
      qualified = false
      const version = await request(base + '/version', { method: 'GET', redirect: 'error', cache: 'no-store' })
      // Bound even the version response; no new version is implicitly trusted.
      if (!version.ok || version.headers.get('content-length') !== '6' || await text(version, 6) !== '1.80.2') return false
      const response = await request(base + '/bucket/order-files', { method: 'GET', headers, redirect: 'error', cache: 'no-store' })
      if (!response.ok) return false
      const bucket = await body(response) as { id?: unknown; public?: unknown }
      qualified = bucket?.id === 'order-files' && bucket.public === false
      return qualified
    },
    async absent(claim: CatalogObject) {
      if (!qualified) throw new Error('Authorized Storage info unavailable')
      const path = claim.path.split('/').map(encodeURIComponent).join('/')
      const response = await request(base + '/object/info/authenticated/order-files/' + path, {
        method: 'GET', headers, redirect: 'error', cache: 'no-store',
      })
      const data = await body(response) as { statusCode?: unknown; code?: unknown }
      // v1.80.2's legacy envelope may carry HTTP 400/provider 404. Retain
      // both statuses and the explicit code; the pinned SDK loses this code.
      if ((response.status !== 400 && response.status !== 404) || data?.code !== 'NoSuchKey'
        || data.statusCode !== '404') return null
      return { http_status: response.status, status: 404, code: 'NoSuchKey' }
    },
    async remove(claim: CatalogObject): Promise<RemovalResult> {
      if (!qualified) throw new Error('Replacement-safe Storage deletion unavailable')
      const response = await request(base + '/object/order-files', {
        method: 'DELETE', headers, redirect: 'error', cache: 'no-store',
        body: JSON.stringify({ prefixes: [{ path: claim.path, versionId: claim.storage_version }] }),
      })
      const status = response.status
      const data = await body(response)
      const record = { status, objects: data }
      if (status === 401 || status === 403) return { outcome: 'rejected', response: record }
      if (status !== 200 || !Array.isArray(data)) return { outcome: 'uncertain', response: record }
      if (data.length === 0) return { outcome: 'identity_mismatch', response: record }
      const o = data[0]
      const exact = data.length === 1 && o && o.id === claim.object_id && o.bucket_id === 'order-files'
        && o.name === claim.path && o.version === claim.storage_version && o.metadata?.size === claim.bytes
      return { outcome: exact ? 'acknowledged' : 'uncertain', response: record }
    },
  }
}
