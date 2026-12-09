import type { CatalogObject } from './abandoned-draft-storage-discovery'
import type { RemovalResult } from './abandoned-draft-eventual-cleanup'

// Explicit API contracts verified for exact-generation operational removal.
// An HTTP acknowledgement plus catalog NoSuchKey is NOT proof of S3-byte erasure.
// Keep future Storage versions fail-closed; never fall back to SDK remove([path]).
const SUPPORTED_STORAGE_VERSION_LENGTHS: Readonly<Record<string, number>> = {
  '1.80.2': 6,
  '1.84.25': 7,
  // v1.89.13: exact { path, versionId } DELETE verified against tagged Supabase Storage source.
  '1.89.13': 7,
  // Tagged source and hosted synthetic exact-generation qualification, 2026-12-09.
  '1.100.1-version.1': 17,
}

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
      // Bound the response and require an exact known provider version and size.
      if (!version.ok) return false
      const versionHeader = version.headers.get('content-length')
      const supportedLengths = Object.values(SUPPORTED_STORAGE_VERSION_LENGTHS)
      if (!supportedLengths.some(length => String(length) === versionHeader)) return false
      const actualVersion = await text(version, Math.max(...supportedLengths))
      if (SUPPORTED_STORAGE_VERSION_LENGTHS[actualVersion] !== actualVersion.length ||
        versionHeader !== String(actualVersion.length)) return false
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
      // API catalog absence, not independently verified S3-byte erasure.
      // Retain both legacy HTTP envelopes and the explicit provider code.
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
