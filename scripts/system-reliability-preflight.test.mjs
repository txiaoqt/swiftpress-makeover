import test from 'node:test'
import assert from 'node:assert/strict'
import { inspectReliabilityEnvironment } from './system-reliability-preflight.mjs'
const fixture = () => ({ NEXT_PUBLIC_SUPABASE_URL: 'https://qa.example.invalid', NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_synthetic', NEXT_PUBLIC_SITE_URL: 'https://app.example.invalid', SUPABASE_SERVICE_ROLE_KEY: 'sb_secret_synthetic', SWIFTPRESS_FILE_VALIDATOR_URL: 'https://validator.example.invalid', SWIFTPRESS_VALIDATOR_SHARED_SECRET: 'private-validator-value', SWIFTPRESS_FILE_ANALYZER_URL: 'https://analyzer.example.invalid', SWIFTPRESS_AFA_SHARED_SECRET: 'private-analyzer-value', SWIFTPRESS_MANUAL_LINK_KEY: 'a'.repeat(64) })
test('cash and counter payment configuration does not require unavailable PayMongo', () => {
 const env = fixture(); assert.equal(inspectReliabilityEnvironment(env).configurationCheckPassed, true)
 assert.equal(inspectReliabilityEnvironment(env, { paymongo: true }).configurationCheckPassed, false)
})
test('missing preview service configuration is reported by variable name without exposing credentials', () => {
 const env = fixture(); delete env.SWIFTPRESS_FILE_VALIDATOR_URL
 const result = inspectReliabilityEnvironment(env)
 assert.deepEqual(result.issues, [{ variable: 'SWIFTPRESS_FILE_VALIDATOR_URL', problem: 'missing' }])
 assert.doesNotMatch(JSON.stringify(result), /private-validator-value|private-analyzer-value|sb_secret_synthetic/)
})
test('enabled managed uploads require an exact origin and flags cannot silently accept misspellings', () => {
 const env = { ...fixture(), SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED: 'true', SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED: 'TRUE', SWIFTPRESS_DRAFT_UPLOAD_ORIGIN: 'https://validator.example.invalid/path' }
 assert.deepEqual(inspectReliabilityEnvironment(env).issues.map(x => x.variable), ['SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED', 'SWIFTPRESS_DRAFT_UPLOAD_ORIGIN'])
})
test('expired synthetic keys are detected without treating unverified payloads as authentication', () => {
 const jwt = role => 'e30.' + Buffer.from(JSON.stringify({ role, exp: 100 })).toString('base64url') + '.synthetic-signature'
 const env = { ...fixture(), NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: jwt('anon'), SUPABASE_SERVICE_ROLE_KEY: jwt('service_role') }
 const result = inspectReliabilityEnvironment(env, { now: 100001 })
 assert.equal(result.issues.filter(x => x.problem === 'expired_jwt').length, 2)
 assert.match(result.verification, /no_signature_or_runtime_verification/)
})
test('Manual credentials and explicitly requested PayMongo use their existing format contracts', () => {
 const env = { ...fixture(), SWIFTPRESS_MANUAL_LINK_KEY: 'invalid', PAYMONGO_MODE: 'test', PAYMONGO_SECRET_KEY: 'sk_live_synthetic', PAYMONGO_WEBHOOK_SECRET: 'synthetic' }
 assert.deepEqual(inspectReliabilityEnvironment(env, { paymongo: true }).issues.map(x => x.variable), ['SWIFTPRESS_MANUAL_LINK_KEY', 'PAYMONGO_SECRET_KEY'])
})
