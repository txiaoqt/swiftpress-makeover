import 'server-only'
import { parseManagedUpload } from './managed-upload'

export function attachManagedUploadEndpoint(value: unknown, manualBranchId?: string) {
  if (!value || typeof value !== 'object' || !('attempt_id' in value) || typeof value.attempt_id !== 'string') return null
  const origin = process.env.SWIFTPRESS_DRAFT_UPLOAD_ORIGIN
  if (!origin) return null
  try {
    const url = new URL(origin)
    if (url.origin !== origin || url.username || url.password) return null
    return parseManagedUpload({ ...value, upload_url: `${origin}/v1/draft-uploads/${value.attempt_id}` }, undefined, manualBranchId)
  } catch { return null }
}
