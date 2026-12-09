import { parseFinishingAvailability, type FinishingAvailability } from './finishing-semantics'

type OptionsClient = { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { code?: string } | null }> }
/** Bounded protected read; never substitutes an unscoped inventory query. */
export async function readDocumentFinishingOptions(client: OptionsClient, rpc: string, args: Record<string, unknown>, submissionId: string, service: string, branchId: string): Promise<FinishingAvailability[] | null> {
  const { data, error } = await client.rpc(rpc, args)
  if (error && ['PGRST202', '42883'].includes(error.code ?? '')) return null
  if (error || !data || typeof data !== 'object' || Array.isArray(data)) throw new Error('SwiftPress could not verify finishing options.')
  const row = data as Record<string, unknown>
  const availability = parseFinishingAvailability(row.finishing_availability)
  if (Object.keys(row).sort().join(',') !== 'branch_id,finishing_availability,service_code,submission_id' || row.submission_id !== submissionId || row.service_code !== service || row.branch_id !== branchId || !availability) throw new Error('SwiftPress received invalid finishing options.')
  return availability
}
