const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
export type ManagedUpload = { protocol: 1; attempt_id: string; ticket: string; path: string;
  size_bytes: number; mime_type: string; upload_url: string }

export function parseManagedUpload(value: unknown, expectedSubmissionId?: string, manualBranchId?: string): ManagedUpload | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const row = value as Record<string, unknown>
  if (Object.keys(row).sort().join(',') !== 'attempt_id,mime_type,path,protocol,size_bytes,ticket,upload_url') return null
  if (row.protocol !== 1 || typeof row.attempt_id !== 'string' || !uuid.test(row.attempt_id) ||
    typeof row.ticket !== 'string' || !/^[0-9a-f]{64}$/.test(row.ticket) || typeof row.path !== 'string' ||
    !Number.isSafeInteger(row.size_bytes) || Number(row.size_bytes) <= 0 || typeof row.mime_type !== 'string' ||
    typeof row.upload_url !== 'string') return null
  const parts = row.path.split('/')
  const scopeMatches = manualBranchId === undefined
    ? ['registered', 'walk-in'].includes(parts[0])
    : uuid.test(manualBranchId) && parts[0] === 'manual' && parts[1] === manualBranchId
  if (parts.length !== 5 || !scopeMatches ||
    !uuid.test(parts[1]) || !uuid.test(parts[2]) || (expectedSubmissionId !== undefined && parts[2] !== expectedSubmissionId) ||
    !/^[1-9][0-9]*$/.test(parts[3]) || parts[4] !== row.attempt_id) return null
  try {
    const url = new URL(row.upload_url)
    if ((url.protocol !== 'https:' && !(url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname))) ||
      url.username || url.password || url.search || url.hash || url.pathname !== `/v1/draft-uploads/${row.attempt_id}`) return null
  } catch { return null }
  return row as ManagedUpload
}

/** Bytes bypass Vercel. A ticket can claim one service execution, not Storage. */
export async function uploadManagedFile(admission: ManagedUpload, file: File): Promise<void> {
  if (file.size !== admission.size_bytes || (file.type && file.type !== admission.mime_type)) throw new Error('File declaration changed')
  const response = await fetch(admission.upload_url, { method: 'PUT', signal: AbortSignal.timeout(120_000), mode: 'cors', credentials: 'omit', redirect: 'error',
    headers: { Authorization: `Bearer ${admission.ticket}`, 'Content-Type': admission.mime_type }, body: file })
  const result: unknown = await response.json()
  if (!response.ok || !result || typeof result !== 'object' || !('protocol' in result) || result.protocol !== 1 ||
    !('attempt_id' in result) || result.attempt_id !== admission.attempt_id || !('status' in result) || result.status !== 'accepted') {
    throw new Error('Upload outcome unavailable; refresh before retrying')
  }
}
