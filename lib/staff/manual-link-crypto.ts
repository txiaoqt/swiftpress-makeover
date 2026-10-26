import 'server-only'
import { createCipheriv, createDecipheriv, createHash, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const unavailable = () => new Error('Secure upload credential unavailable.')
function key() {
  const value = process.env.SWIFTPRESS_MANUAL_LINK_KEY
  if (!value || !/^[0-9a-f]{64}$/.test(value)) throw unavailable()
  return Buffer.from(value, 'hex')
}
function binding(submissionId: string, capabilityId: string) {
  if (!uuid.test(submissionId) || !uuid.test(capabilityId)) throw unavailable()
  return Buffer.from(`swiftpress/manual-upload/v1/${submissionId.toLowerCase()}/${capabilityId.toLowerCase()}`, 'utf8')
}
export function createManualLinkEvidence(submissionId: string) {
  const capabilityId = randomUUID()
  const secret = key()
  const aad = binding(submissionId, capabilityId)
  const token = randomBytes(32).toString('hex')
  const nonce = randomBytes(12)
  const cipher = createCipheriv('aes-256-gcm', secret, nonce)
  cipher.setAAD(aad)
  const bytes = Buffer.concat([cipher.update(token, 'utf8'), cipher.final()])
  const evidence = {
    capabilityId,
    digest: createHash('sha256').update(token, 'utf8').digest('hex'),
    ciphertext: ['v1', nonce.toString('hex'), bytes.toString('hex'), cipher.getAuthTag().toString('hex')].join('.'),
  }
  // Prove recoverability before any database activation request is made.
  recoverManualLinkToken(submissionId, capabilityId, evidence.ciphertext, evidence.digest)
  return evidence
}
export function recoverManualLinkToken(submissionId: string, capabilityId: string, ciphertext: string, digest: string) {
  try {
    const secret = key()
    if (!/^v1\.[0-9a-f]{24}\.[0-9a-f]{128}\.[0-9a-f]{32}$/.test(ciphertext) || !/^[0-9a-f]{64}$/.test(digest)) throw unavailable()
    const [, nonce, bytes, tag] = ciphertext.split('.')
    const decipher = createDecipheriv('aes-256-gcm', secret, Buffer.from(nonce, 'hex'))
    decipher.setAAD(binding(submissionId, capabilityId))
    decipher.setAuthTag(Buffer.from(tag, 'hex'))
    const token = Buffer.concat([decipher.update(Buffer.from(bytes, 'hex')), decipher.final()]).toString('utf8')
    if (!/^[0-9a-f]{64}$/.test(token) || !timingSafeEqual(createHash('sha256').update(token, 'utf8').digest(), Buffer.from(digest, 'hex'))) throw unavailable()
    return token
  } catch { throw unavailable() }
}
