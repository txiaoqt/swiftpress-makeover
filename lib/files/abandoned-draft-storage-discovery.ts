/** Server-owned Storage API catalogue discovery. No customer credentials and no
 * physical-absence verdict. A failed page never advances the durable cursor. */
export type CatalogObject = { path: string; object_id: string; storage_version: string; bytes: number }
export type CatalogLease = { run_id: string; lease_id: string; cursor: string | null; upper_path: string | null }
type Result = { data: unknown; error: unknown }
export interface StorageDiscoveryPort {
  claim(): Promise<unknown>
  list(options: { limit: number; cursor?: string; with_delimiter: false; sortBy: { column: 'name'; order: 'asc' | 'desc' } }): Promise<Result>
  info(path: string): Promise<Result>
  commit(lease: CatalogLease, objects: CatalogObject[], next: string | null, upper: string | null): Promise<boolean>
  fail(lease: CatalogLease): Promise<void>
}
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const record = (v: unknown): Record<string, unknown> | null => v && typeof v === 'object' && !Array.isArray(v) ? v as Record<string, unknown> : null
export function catalogPath(v: unknown): v is string {
  return typeof v === 'string' && v.length > 0 && v.length <= 1024 && !v.includes('\\') && !Array.from(v).some(c => c.charCodeAt(0) < 32)
    && !v.split('/').some(s => !s || s === '.' || s === '..')
}
export function catalogIdentity(value: unknown, path: string, id: string): CatalogObject | null {
  const v = record(value)
  if (!v || v.bucketId !== 'order-files' || v.name !== path || v.id !== id || !uuid.test(id)
    || typeof v.version !== 'string' || !v.version.trim() || v.version.length > 128
    || !Number.isSafeInteger(v.size) || (v.size as number) < 0) return null
  return { path, object_id: id, storage_version: v.version, bytes: v.size as number }
}
function page(value: unknown, limit: number) {
  const v = record(value)
  if (!v || !Array.isArray(v.objects) || v.objects.length > limit || !Array.isArray(v.folders) || v.folders.length
    || typeof v.hasNext !== 'boolean' || (v.hasNext && (typeof v.nextCursor !== 'string' || !v.nextCursor || v.nextCursor.length > 8192))) throw new Error('Invalid flat Storage page')
  const objects = v.objects.map(o => {
    const r = record(o), path = r?.key ?? r?.name
    if (!r || !catalogPath(path) || typeof r.id !== 'string' || !uuid.test(r.id)) throw new Error('Invalid Storage listing identity')
    return { path, id: r.id }
  })
  if (new Set(objects.map(o => o.path)).size !== objects.length || (v.hasNext && !objects.length)) throw new Error('Nonprogressing Storage page')
  return { objects, next: v.hasNext ? v.nextCursor as string : null }
}
export async function discoverStorageBucket(port: StorageDiscoveryPort, signal: AbortSignal) {
  let observed = 0
  // At most twenty info calls, four durable pages, plus one high-water probe.
  for (let n = 0; n < 4; n++) {
    signal.throwIfAborted()
    const raw = record(await port.claim())
    if (raw?.state === 'disabled' || raw?.state === 'idle' || raw?.state === 'busy' || raw?.state === 'review') return { observed, state: raw.state }
    if (!raw || raw.state !== 'inventory' || typeof raw.run_id !== 'string' || !uuid.test(raw.run_id)
      || typeof raw.lease_id !== 'string' || !uuid.test(raw.lease_id)
      || !(raw.cursor === null || typeof raw.cursor === 'string')
      || !(raw.upper_path === null || catalogPath(raw.upper_path))) throw new Error('Invalid discovery lease')
    const lease = raw as unknown as CatalogLease
    try {
      let upper = lease.upper_path
      if (upper === null && lease.cursor === null) {
        const high = await port.list({ limit: 1, with_delimiter: false, sortBy: { column: 'name', order: 'desc' } })
        if (high.error) throw new Error('Storage high-water unavailable')
        upper = page(high.data, 1).objects[0]?.path ?? null
      }
      const listed = await port.list({ limit: 5, ...(lease.cursor ? { cursor: lease.cursor } : {}), with_delimiter: false, sortBy: { column: 'name', order: 'asc' } })
      if (listed.error) throw new Error('Storage listing unavailable')
      const p = page(listed.data, 5)
      if (p.next !== null && p.next === lease.cursor) throw new Error('Repeated Storage cursor')
      const objects: CatalogObject[] = []
      // Finish at the frozen high-water; later insertions belong to the next scan.
      let reachedUpper = upper === null
      for (const o of p.objects) {
        // PostgreSQL/API collation is not assumed: retain API cursor traversal
        // to EOF; high-water is an observation boundary, not a JS string filter.
        const result = await port.info(o.path)
        const identity = result.error ? null : catalogIdentity(result.data, o.path, o.id)
        signal.throwIfAborted()
        if (!identity) throw new Error('Storage object changed during observation')
        objects.push(identity)
        if (o.path === upper) reachedUpper = true
      }
      const next = reachedUpper ? null : p.next
      signal.throwIfAborted()
      if (!await port.commit(lease, objects, next, upper)) throw new Error('Discovery page not committed')
      observed += objects.length
      if (next === null) return { observed, state: 'idle' }
    } catch (e) {
      // Separate bounded error RPC may record backoff even if the caller budget
      // expired. It must be lease-bound; a stale caller cannot release a new lease.
      await port.fail(lease).catch(() => undefined)
      throw e
    }
  }
  return { observed, state: 'inventory' }
}
