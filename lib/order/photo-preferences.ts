import { parsePhotoConfiguration } from './registered-customer-photo-print'
export type PhotoPreferenceActor = 'registered' | 'guest' | 'manual'
type Result = { data: unknown; error: { code?: string; message?: string } | null }
type Client = { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<Result> }
/** Only a missing additive contract permits fallback to the deployed baseline. */
export async function readPhotoPreferences(client: Client, actor: PhotoPreferenceActor, args: Record<string, unknown>): Promise<Result> {
  const result = await client.rpc(`${actor}_photo_preferences`, args)
  if (result.error && ['PGRST202', '42883'].includes(result.error.code ?? '')) {
    return client.rpc(actor === 'registered' ? 'get_registered_customer_photo_print_configuration' : actor === 'guest' ? 'get_guest_photo_print_configuration' : 'get_manual_service_configuration', args)
  }
  if (!result.error && parsePhotoConfiguration(result.data)?.photo_preferences_version !== 1) return { data: null, error: { code: 'INVALID_CONTRACT' } }
  return result
}
