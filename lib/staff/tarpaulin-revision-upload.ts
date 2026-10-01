import { createHmac, randomUUID, timingSafeEqual } from 'node:crypto'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const maximumBytes = 104_857_600
const lifetimeMs = 15 * 60 * 1000
const mimeByExtension: Record<string, 'application/pdf' | 'image/png' | 'image/jpeg'> = {
  pdf: 'application/pdf', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg',
}

export type RevisionFileMetadata = {
  fileName: string
  mimeType: 'application/pdf' | 'image/png' | 'image/jpeg'
  sizeBytes: number
  extension: 'pdf' | 'png' | 'jpg'
}

export type RevisionUploadIntent = {
  orderId: string
  actorId: string
  expectedVersion: number
  objectPath: string
  fileName: string
  mimeType: RevisionFileMetadata['mimeType']
  sizeBytes: number
  expiresAt: number
}

export function parseRevisionFileMetadata(input: unknown): RevisionFileMetadata | null {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) return null
  const value = input as Record<string, unknown>
  if (typeof value.file_name !== 'string' || typeof value.mime_type !== 'string' ||
    !Number.isSafeInteger(value.size_bytes) || Number(value.size_bytes) < 1 || Number(value.size_bytes) > maximumBytes) return null
  const fileName = value.file_name.normalize('NFKC').split(/[\\/]/).at(-1)?.replace(/[\u0000-\u001f\u007f]/g, '').trim() ?? ''
  const extension = fileName.split('.').at(-1)?.toLowerCase() ?? ''
  const mimeType = mimeByExtension[extension]
  if (!fileName || fileName.length > 255 || !mimeType || value.mime_type !== mimeType) return null
  return { fileName, mimeType, sizeBytes: Number(value.size_bytes), extension: extension === 'jpeg' ? 'jpg' : extension as RevisionFileMetadata['extension'] }
}

export function makeRevisionObjectPath(orderId: string, extension: RevisionFileMetadata['extension']) {
  if (!uuid.test(orderId) || !['pdf', 'png', 'jpg'].includes(extension)) throw new Error('Invalid revision path request')
  return `tarpaulin-revisions/${orderId}/${randomUUID()}.${extension}`
}

function validIntent(value: unknown): value is RevisionUploadIntent {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return false
  const input = value as Record<string, unknown>
  if (Object.keys(input).sort().join(',') !== 'actorId,expectedVersion,expiresAt,fileName,mimeType,objectPath,orderId,sizeBytes') return false
  const metadata = parseRevisionFileMetadata({ file_name: input.fileName, mime_type: input.mimeType, size_bytes: input.sizeBytes })
  return !!metadata && metadata.fileName === input.fileName &&
    typeof input.orderId === 'string' && uuid.test(input.orderId) &&
    typeof input.actorId === 'string' && uuid.test(input.actorId) &&
    Number.isSafeInteger(input.expectedVersion) && Number(input.expectedVersion) >= 0 &&
    Number.isSafeInteger(input.expiresAt) && Number(input.expiresAt) > 0 &&
    input.objectPath === `tarpaulin-revisions/${input.orderId}/${String(input.objectPath).split('/').at(-1)}` &&
    new RegExp(`^tarpaulin-revisions/${input.orderId}/[0-9a-f-]{36}\\.${metadata.extension}$`, 'i').test(String(input.objectPath))
}

export function signRevisionUploadIntent(input: Omit<RevisionUploadIntent, 'expiresAt'>, secret: string, now = Date.now()) {
  if (secret.length < 32 || !Number.isSafeInteger(now)) throw new Error('Revision upload signing is unavailable')
  const payload: RevisionUploadIntent = { ...input, expiresAt: now + lifetimeMs }
  if (!validIntent(payload)) throw new Error('Invalid revision upload intent')
  const encoded = Buffer.from(JSON.stringify(payload)).toString('base64url')
  const signature = createHmac('sha256', secret).update(encoded).digest('base64url')
  return `${encoded}.${signature}`
}

export function verifyRevisionUploadIntent(token: unknown, secret: string, now = Date.now()): RevisionUploadIntent | null {
  if (typeof token !== 'string' || token.length > 4096 || secret.length < 32) return null
  const parts = token.split('.')
  if (parts.length !== 2 || !/^[A-Za-z0-9_-]+$/.test(parts[0]) || !/^[A-Za-z0-9_-]+$/.test(parts[1])) return null
  const expected = createHmac('sha256', secret).update(parts[0]).digest()
  const actual = Buffer.from(parts[1], 'base64url')
  if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) return null
  try {
    const payload: unknown = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'))
    if (!validIntent(payload) || payload.expiresAt <= now || payload.expiresAt > now + lifetimeMs) return null
    return payload
  } catch { return null }
}

export type RevisionRecordingState = { version: number; objectPath: string | null; isCanonical: boolean; recordingEligible: boolean }
export function parseRevisionRecordingState(value: unknown): RevisionRecordingState | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return null
  const row = value as Record<string, unknown>
  if (Object.keys(row).sort().join(',') !== 'is_canonical,object_path,recording_eligible,version' ||
    !Number.isSafeInteger(row.version) || Number(row.version) < 0 ||
    (row.object_path !== null && typeof row.object_path !== 'string') ||
    typeof row.is_canonical !== 'boolean' || typeof row.recording_eligible !== 'boolean') return null
  return { version: Number(row.version), objectPath: row.object_path as string | null,
    isCanonical: row.is_canonical, recordingEligible: row.recording_eligible }
}

const safeValidatorMessages = new Set([
  'This file does not match a supported format for the selected service.',
  'SwiftPress could not read this file.',
  'This file appears to be corrupted or unreadable.',
  'Password-protected files are not supported.',
  'Tarpaulin files must contain exactly one printable page or design.',
])
export function safeRevisionValidationMessage(message: unknown) {
  return typeof message === 'string' && safeValidatorMessages.has(message)
    ? message : 'The revision was not accepted. Choose a readable PDF, PNG, JPG, or JPEG with one design or page.'
}

export async function readSmallRevisionJson(request: Request): Promise<unknown> {
  if (!request.headers.get('content-type')?.toLowerCase().startsWith('application/json')) throw new Error('Expected JSON')
  const declaredLength = Number(request.headers.get('content-length'))
  if (Number.isFinite(declaredLength) && declaredLength > 4096) throw new Error('Request too large')
  if (!request.body) throw new Error('Missing request body')
  const reader = request.body.getReader()
  const chunks: Uint8Array[] = []
  let length = 0
  while (true) {
    const { done, value } = await reader.read()
    if (done) break
    length += value.byteLength
    if (length > 4096) {
      await reader.cancel()
      throw new Error('Request too large')
    }
    chunks.push(value)
  }
  const bytes = new Uint8Array(length)
  let offset = 0
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength }
  return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes))
}
