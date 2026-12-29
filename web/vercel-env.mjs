import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { randomBytes } from 'node:crypto'
import { portals } from './portals.mjs'
import { publicSettings } from './vercel-config.mjs'

const local = parseEnv(readFileSync('.env.local', 'utf8'))
const overrides = existsSync('.env.domains.local') ? parseEnv(readFileSync('.env.domains.local', 'utf8')) : {}
const shared = publicSettings({
  ...local,
  NEXT_PUBLIC_SITE_URL: 'https://swiftpress-customer.vercel.app',
  NEXT_PUBLIC_STAFF_SITE_URL: 'https://swiftpress-staff.vercel.app',
  NEXT_PUBLIC_ADMIN_SITE_URL: 'https://swiftpress-admin.vercel.app',
  ...overrides,
})
function save(file, values) {
  const lines = Object.entries(values).map(([name, value]) => {
    if (!value || /[\s#"'\\$]/.test(value)) throw Error('Missing or unsupported value for ' + name)
    return name + '=' + value
  })
  writeFileSync(file, lines.join('\n') + '\n', { mode: 0o600 })
  console.log('Prepared', file)
}
for (const { role } of portals) {
  save('.env.vercel.' + role + '.local', { SWIFTPRESS_PORTAL: role, ...shared })
}

// Never forward the entire local environment or override reserved Supabase keys.
const file = '.env.workers.local'
const previous = existsSync(file) ? parseEnv(readFileSync(file, 'utf8')) : {}
if (previous.NEXT_PUBLIC_SUPABASE_URL && previous.NEXT_PUBLIC_SUPABASE_URL !== shared.NEXT_PUBLIC_SUPABASE_URL) {
  throw Error('Worker settings already exist for a different project')
}
const key = previous.SWIFTPRESS_MANUAL_LINK_KEY || local.SWIFTPRESS_MANUAL_LINK_KEY || randomBytes(32).toString('hex')
if (!/^[0-9a-f]{64}$/.test(key)) throw Error('Invalid manual link key')
const workers = { ...shared, SWIFTPRESS_MANUAL_LINK_KEY: key }
for (const name of ['SWIFTPRESS_FILE_VALIDATOR_URL', 'SWIFTPRESS_FILE_ANALYZER_URL',
  'SWIFTPRESS_VALIDATOR_SHARED_SECRET', 'SWIFTPRESS_AFA_SHARED_SECRET',
  'PAYMONGO_MODE', 'PAYMONGO_SECRET_KEY', 'PAYMONGO_WEBHOOK_SECRET']) {
  workers[name] = local[name]
}
if (workers.PAYMONGO_MODE !== 'test' || !workers.PAYMONGO_SECRET_KEY?.startsWith('sk_test_')) {
  throw Error('Use test PayMongo credentials for this development deployment')
}
workers.SWIFTPRESS_DRAFT_UPLOAD_ORIGIN = local.SWIFTPRESS_DRAFT_UPLOAD_ORIGIN ||
  new URL(workers.SWIFTPRESS_FILE_VALIDATOR_URL).origin
for (const endpoint of [workers.SWIFTPRESS_FILE_VALIDATOR_URL, workers.SWIFTPRESS_FILE_ANALYZER_URL,
  workers.SWIFTPRESS_DRAFT_UPLOAD_ORIGIN]) {
  if (new URL(endpoint).protocol !== 'https:') throw Error('Hosted file services require HTTPS')
}
save(file, workers)
