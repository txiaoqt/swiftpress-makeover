import 'server-only'

import { validateRegisteredCustomerFile } from '../order/registered-customer-validator-client'
import { manualUuid } from './manual-contract'

// Call only after protected registration or a staff-scoped file read. The
// browser never supplies a validation subject to the customer upload portal.
// Coalesce simultaneous dispatch in this server; the existing Validator owns
// cross-process admission, terminal validation and CP-03A writer fencing.
const pending = new Map<string, Promise<'pending' | 'valid' | 'invalid'>>()

export async function validateRegisteredManualFile(fileId: string): Promise<'pending' | 'valid' | 'invalid'> {
  if (!manualUuid.test(fileId)) throw new Error('Registered file identity is unavailable.')
  const existing = pending.get(fileId)
  if (existing) return existing
  const work = (async () => {
    try {
      const result = await validateRegisteredCustomerFile(fileId)
      return result.available ? result.status : 'pending'
    } catch {
      // Registration remains durable. An uncertain validation is reconciled
      // from protected state, never retried automatically here.
      return 'pending' as const
    }
  })()
  pending.set(fileId, work)
  try { return await work } finally { if (pending.get(fileId) === work) pending.delete(fileId) }
}
