import { pathToFileURL } from 'node:url'

const required = ['NEXT_PUBLIC_SUPABASE_URL', 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY', 'NEXT_PUBLIC_SITE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'SWIFTPRESS_FILE_VALIDATOR_URL', 'SWIFTPRESS_VALIDATOR_SHARED_SECRET', 'SWIFTPRESS_FILE_ANALYZER_URL', 'SWIFTPRESS_AFA_SHARED_SECRET', 'SWIFTPRESS_MANUAL_LINK_KEY']
const flags = ['SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED', 'SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED', 'SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED', 'MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED']

/** Presence/shape diagnostics only. This never grants authority or contacts a provider. */
export function inspectReliabilityEnvironment(env, { paymongo = false, now = Date.now() } = {}) {
 const issues = [], warnings = []
 const value = name => typeof env[name] === 'string' ? env[name].trim() : ''
 const issue = (variable, problem) => issues.push({ variable, problem })
 for (const name of required) if (!value(name)) issue(name, 'missing')
 for (const name of flags) if (value(name) && !['true', 'false'].includes(value(name))) issue(name, 'expected_true_or_false')
 const urls = ['NEXT_PUBLIC_SUPABASE_URL', 'NEXT_PUBLIC_SITE_URL', 'SWIFTPRESS_FILE_VALIDATOR_URL', 'SWIFTPRESS_FILE_ANALYZER_URL']
 if (value('SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED') === 'true') {
  urls.push('SWIFTPRESS_DRAFT_UPLOAD_ORIGIN')
  if (!value('SWIFTPRESS_DRAFT_UPLOAD_ORIGIN')) issue('SWIFTPRESS_DRAFT_UPLOAD_ORIGIN', 'missing')
 }
 for (const name of urls) {
  if (!value(name)) continue
  try {
   const url = new URL(value(name))
   if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash) throw Error()
   if (name === 'SWIFTPRESS_DRAFT_UPLOAD_ORIGIN' && (url.origin !== value(name) || (url.protocol !== 'https:' && !['localhost', '127.0.0.1'].includes(url.hostname)))) throw Error()
  } catch { issue(name, 'invalid_url_shape') }
 }
 if (value('SWIFTPRESS_MANUAL_LINK_KEY') && !/^[0-9a-f]{64}$/.test(value('SWIFTPRESS_MANUAL_LINK_KEY'))) issue('SWIFTPRESS_MANUAL_LINK_KEY', 'expected_32_byte_lowercase_hex')
 for (const [name, expected] of [['NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY', 'anon'], ['SUPABASE_SERVICE_ROLE_KEY', 'service_role']]) {
  const token = value(name)
  if (!token || token.split('.').length !== 3) continue // Opaque modern keys have no inspectable JWT payload.
  try {
   const claims = JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'))
   if (claims.role !== expected) issue(name, 'unexpected_jwt_role')
   if (typeof claims.exp === 'number' && claims.exp * 1000 <= now) issue(name, 'expired_jwt')
   else if (typeof claims.exp === 'number' && claims.exp * 1000 < now + 3600000) warnings.push({ variable: name, problem: 'jwt_expires_within_one_hour' })
  } catch { issue(name, 'invalid_jwt_payload') }
 }
 if (paymongo) {
  for (const name of ['PAYMONGO_MODE', 'PAYMONGO_SECRET_KEY', 'PAYMONGO_WEBHOOK_SECRET']) if (!value(name)) issue(name, 'missing')
  const mode = value('PAYMONGO_MODE')
  if (mode && !['test', 'live'].includes(mode)) issue('PAYMONGO_MODE', 'expected_test_or_live')
  if (value('PAYMONGO_SECRET_KEY') && ['test', 'live'].includes(mode) && !value('PAYMONGO_SECRET_KEY').startsWith(`sk_${mode}_`)) issue('PAYMONGO_SECRET_KEY', 'mode_mismatch')
 }
 return { configurationCheckPassed: issues.length === 0, verification: 'presence_and_shape_only_no_signature_or_runtime_verification', paymongoRequested: paymongo, issues, warnings }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
 const result = inspectReliabilityEnvironment(process.env, { paymongo: process.argv.includes('--paymongo') })
 console.log(JSON.stringify(result, null, 2))
 process.exitCode = result.configurationCheckPassed ? 0 : 1
}
