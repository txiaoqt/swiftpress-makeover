import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'
import vm from 'node:vm'
const diagnostics={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../backend/rpc-failure.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText,{exports:diagnostics,console:{error(){}}})
const recovery={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('../backend/read-recovery.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText,{exports:recovery,require:()=>diagnostics,setTimeout,Math})

const defaults = { shop_name: 'SwiftPress', tagline: null, logo_bucket: null, logo_object_path: null, show_pricing: true, currency_code: 'PHP' }
function loader(response, react = createRequire(import.meta.url)('react'), connection = async () => {}) {
  const calls = []
  const query = { select(columns) { calls.push(columns); return this }, single: async () => {
    if (response instanceof Error) throw response
    return response
  } }
  const dependencies = {
    'server-only': {},
    '@/web/request-scope.mjs': { requireRequest: connection },
    '../backend/read-recovery':recovery,
    react,
    '../supabase/public': { createPublicClient: () => ({ from(name) { calls.push(name); return query } }) },
  }
  const testModule = { exports: {} }
  const source = readFileSync(new URL('./shop-branding.ts', import.meta.url), 'utf8')
  const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
  new Function('module', 'exports', 'require', code)(testModule, testModule.exports, name => {
    assert.ok(name in dependencies, `Unexpected dependency ${name}`)
    return dependencies[name]
  })
  return { read: testModule.exports.getPublicShopBranding, calls }
}

test('missing public view alone returns old-DB compatible presentation', async () => {
  const api = loader({ data: null, error: { code: 'PGRST205' } })
  assert.deepEqual(await api.read(), defaults)
  assert.equal(api.calls[0], 'public_shop_branding')
  assert.equal(api.calls[1], 'shop_name, tagline, logo_bucket, logo_object_path, show_pricing, currency_code')
})
test('live branding and false show_pricing survive without administrative fields', async () => {
  const branding = { ...defaults, shop_name: 'Configured Shop', tagline: 'Configured tagline', show_pricing: false, logo_bucket: 'branding', logo_object_path: 'shop.png' }
  assert.deepEqual(await loader({ data: { ...branding, private_field: 'discard' }, error: null }).read(), branding)
})
test('nullable fields and blank tagline are accepted for the Hero fallback', async () => {
  for (const tagline of [null, '', '   ']) {
    assert.deepEqual(await loader({ data: { ...defaults, tagline }, error: null }).read(), { ...defaults, tagline })
  }
})
test('permission, other resource errors, and network failures never fall back', async () => {
  for (const code of ['42501', 'PGRST202', '42883', 'PGRST116', '42P01']) {
    await assert.rejects(loader({ error: { code }, data: null }).read)
  }
  await assert.rejects(loader(new Error('Network failure')).read, /Network failure/)
})
test('malformed present responses fail closed', async () => {
  for (const data of [null, [], {}, { ...defaults, shop_name: ' ' }, { ...defaults, tagline: 12 },
    { ...defaults, show_pricing: 'false' }, { ...defaults, currency_code: 'USD' },
    { ...defaults, logo_bucket: undefined }, { ...defaults, logo_object_path: false }]) {
    await assert.rejects(loader({ data, error: null }).read, /Invalid public shop branding/)
  }
})
test('dashboard informational guide consumes show_pricing without changing its reference rates', async () => {
  const require = createRequire(import.meta.url)
  for (const showPricing of [true, false]) {
    const testModule = { exports: {} }
    const source = readFileSync(new URL('../../components/dashboard/service-pricing-guide.tsx', import.meta.url), 'utf8')
    const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText
    new Function('module', 'exports', 'require', code)(testModule, testModule.exports, name => name === '../../lib/public/shop-branding'
      ? { getPublicShopBranding: async () => ({ ...defaults, show_pricing: showPricing }) } : require(name))
    const result = await testModule.exports.ServicePricingGuide()
    if (!showPricing) assert.equal(result, null)
    else {
      const html = renderToStaticMarkup(result)
      assert.match(html, /Service Pricing Guide/)
      assert.match(html, /₱1\.50/)
      assert.match(html, /Your final total will be calculated/)
    }
  }
})


test('configured JCM PRINTING and configured SwiftPress are authoritative values', async () => {
  for (const shop_name of ['JCM PRINTING', 'SwiftPress']) {
    const branding = { ...defaults, shop_name, tagline: 'Authoritative', show_pricing: false }
    assert.deepEqual(await loader({ data: branding, error: null }).read(), branding)
  }
})


test('React server cache deduplicates concurrent reads per request and refreshes across requests', async () => {
  // Exercise installed React cache using separate renderer request scopes.
  const require = createRequire(import.meta.url)
  const serverReact = require(require.resolve('react').replace(/index\.js$/, 'cjs/react.react-server.development.js'))
  const internals = serverReact.__SERVER_INTERNALS_DO_NOT_USE_OR_WARN_USERS_THEY_CANNOT_UPGRADE
  const previous = internals.A
  const api = loader({ data: { ...defaults, shop_name: 'JCM PRINTING' }, error: null }, serverReact)
  const requestScope = () => {
    const entries = new Map()
    internals.A = { getCacheForType(factory) {
      if (!entries.has(factory)) entries.set(factory, factory())
      return entries.get(factory)
    } }
  }
  try {
    requestScope()
    const first = api.read()
    assert.equal(first, api.read())
    assert.equal((await first).shop_name, 'JCM PRINTING')
    assert.equal(api.calls.filter(call => call === 'public_shop_branding').length, 1)
    requestScope()
    assert.notEqual(api.read(), first)
    await api.read()
    assert.equal(api.calls.filter(call => call === 'public_shop_branding').length, 2)
  } finally { internals.A = previous }
})


test('branding waits for a request before contacting the provider', async () => {
  const api = loader({ data: defaults, error: null }, undefined, async () => { throw new Error('Request not started') })
  await assert.rejects(api.read, /Request not started/)
  assert.deepEqual(api.calls, [])
})
