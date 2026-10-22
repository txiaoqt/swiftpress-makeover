import 'server-only'

import { createAdminClient } from '../supabase/admin'

export type FileAvailability = 'available' | 'pending' | 'unavailable' | 'expired'

/** Call only after the existing file/order authorization. This adds no access grant.
 * A missing additive RPC retains baseline behavior; every present failure closes access.
 */
export async function getFileAvailability(fileIds: string[]): Promise<Map<string, FileAvailability>> {
  const ids = [...new Set(fileIds)]
  const unavailable = () => new Map(ids.map((id) => [id, 'unavailable' as const]))
  if (!ids.length) return new Map()
  if (ids.length > 25) return unavailable()
  try {
    const { data, error } = await createAdminClient().rpc('get_file_lifecycle_availability', {
      p_file_ids: ids,
    }).abortSignal(AbortSignal.timeout(5_000))
    if (error) return ['PGRST202', '42883'].includes(error.code)
      ? new Map(ids.map((id) => [id, 'available' as const])) : unavailable()
    if (!Array.isArray(data) || data.length !== ids.length) return unavailable()
    const states = new Map<string, FileAvailability>()
    for (const row of data) {
      if (!row || typeof row !== 'object' || Array.isArray(row) ||
        Object.keys(row).sort().join(',') !== 'file_id,state' || !ids.includes(row.file_id) ||
        states.has(row.file_id) || !['available', 'pending', 'unavailable', 'expired'].includes(row.state)) return unavailable()
      states.set(row.file_id, row.state)
    }
    return states
  } catch { return unavailable() }
}

export async function isFileAvailable(fileId: string) {
  return (await getFileAvailability([fileId])).get(fileId) === 'available'
}
