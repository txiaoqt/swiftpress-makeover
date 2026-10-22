import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const fileId = '00000000-0000-4000-8000-000000000001'
const subject = '00000000-0000-4000-8000-000000000002'
const canonicalContent = Buffer.from('%PDF-1.7\nsynthetic canonical route fixture\n%%EOF')
const canonicalHash = createHash('sha256').update(canonicalContent).digest('hex')

const validClaims = {
  data: { claims: { sub: subject } },
  error: null,
}

function loadRoute({
  available = true,
  authorization = async () => ({ data: true, error: null }),
  claims = async () => validClaims,
} = {}) {
  const events = []
  const logs = []
  let clientCount = 0
  let resolverCalls = 0
  let storageCalls = 0

  const createClient = async () => {
    const requestIndex = clientCount
    clientCount += 1
    return {
      auth: {
        getClaims: async () => {
          events.push(`claims:${requestIndex}:start`)
          const result = await claims(requestIndex)
          events.push(`claims:${requestIndex}:done`)
          return result
        },
      },
      rpc: async (name, args) => {
        assert.equal(name, 'can_view_canonical_artifact')
        assert.deepEqual(args, { p_file_id: fileId })
        events.push(`authorization:${requestIndex}`)
        return authorization(requestIndex)
      },
    }
  }

  const admin = {
    rpc: async (name, args) => {
      resolverCalls += 1
      events.push('resolver')
      assert.equal(name, 'get_canonical_artifact_for_secure_viewer')
      assert.deepEqual(args, { p_file_id: fileId })
      return { data: { id: fileId }, error: null }
    },
    storage: {
      from: (bucket) => {
        assert.equal(bucket, 'order-files')
        return {
          download: async (objectPath) => {
            storageCalls += 1
            events.push('storage')
            assert.equal(objectPath, 'registered/customer/submission/1')
            return { data: new Blob([canonicalContent]), error: null }
          },
        }
      },
    },
  }

  const source = readFileSync(new URL('./route.ts', import.meta.url), 'utf8')
  const transpiled = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.CommonJS,
      target: ts.ScriptTarget.ES2022,
    },
  }).outputText
  const cjsModule = { exports: {} }
  const quietConsole = {
    error: (...args) => logs.push(args),
  }
  new Function('exports', 'require', 'module', 'console', transpiled)(
    cjsModule.exports,
    (specifier) => {
      if (specifier.endsWith('/lib/files/availability')) return { isFileAvailable: async () => available }
      if (specifier === 'node:crypto') return require(specifier)
      if (specifier.endsWith('/lib/supabase/server')) return { createClient }
      if (specifier.endsWith('/lib/supabase/admin')) {
        return { createAdminClient: () => admin }
      }
      if (specifier.endsWith('/lib/order/canonical-artifact')) {
        return {
          resolveCanonicalArtifact: () => ({
            bucket: 'order-files',
            objectPath: 'registered/customer/submission/1',
            sha256Hex: canonicalHash,
          }),
        }
      }
      throw new Error(`Unexpected dependency: ${specifier}`)
    },
    cjsModule,
    quietConsole,
  )

  return {
    GET: cjsModule.exports.GET,
    events,
    logs,
    resolverCalls: () => resolverCalls,
    storageCalls: () => storageCalls,
  }
}

function invoke(GET) {
  return GET(
    new Request(`http://localhost:3000/api/files/${fileId}/canonical`),
    { params: Promise.resolve({ fileId }) },
  )
}

test('resolves authenticated claims before invoking authorization', async () => {
  const route = loadRoute()

  const response = await invoke(route.GET)

  assert.equal(response.status, 200)
  assert.ok(route.events.indexOf('claims:0:done') < route.events.indexOf('authorization:0'))
})

test('missing or invalid authenticated subjects fail closed before authorization', async (t) => {
  const cases = [
    ['claims error', { data: null, error: { code: 'auth_session_missing' } }],
    ['missing subject', { data: { claims: {} }, error: null }],
    ['invalid subject', { data: { claims: { sub: 'not-a-profile-uuid' } }, error: null }],
  ]
  for (const [name, claimsResult] of cases) {
    await t.test(name, async () => {
      const route = loadRoute({ claims: async () => claimsResult })

      const response = await invoke(route.GET)

      assert.equal(response.status, 404)
      assert.equal(await response.text(), 'Not found')
      assert.equal(route.events.some((event) => event.startsWith('authorization:')), false)
      assert.equal(route.resolverCalls(), 0)
      assert.equal(route.storageCalls(), 0)
    })
  }
})

test('authorization false remains opaque and blocks privileged work', async () => {
  const route = loadRoute({
    authorization: async () => ({ data: false, error: null }),
  })

  const response = await invoke(route.GET)

  assert.equal(response.status, 404)
  assert.equal(await response.text(), 'Not found')
  assert.equal(route.resolverCalls(), 0)
  assert.equal(route.storageCalls(), 0)
})

test('authorization RPC errors fail closed with safe internal classification', async () => {
  const route = loadRoute({
    authorization: async () => ({
      data: null,
      error: { code: '42501', message: 'sensitive technical detail' },
    }),
  })

  const response = await invoke(route.GET)

  assert.equal(response.status, 404)
  assert.equal(await response.text(), 'Not found')
  assert.equal(route.resolverCalls(), 0)
  assert.equal(route.storageCalls(), 0)
  assert.deepEqual(route.logs.at(-1), [
    'SwiftPress canonical route failed',
    { failureClass: 'authorization_rpc_error', errorCode: '42501' },
  ])
  assert.doesNotMatch(JSON.stringify(route.logs), /sensitive technical detail/)
})

test('authorized requests retain resolver, private storage, and integrity checks', async () => {
  const route = loadRoute()

  const response = await invoke(route.GET)

  assert.equal(response.status, 200)
  assert.equal(response.headers.get('content-type'), 'application/pdf')
  assert.equal(response.headers.get('cache-control'), 'private, no-store, max-age=0')
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), canonicalContent)
  assert.equal(route.resolverCalls(), 1)
  assert.equal(route.storageCalls(), 1)
  assert.ok(route.events.indexOf('authorization:0') < route.events.indexOf('resolver'))
  assert.ok(route.events.indexOf('resolver') < route.events.indexOf('storage'))
})

test('concurrent canonical requests each resolve claims before authorization', async () => {
  const requestCount = 4
  const claimResolvers = []
  let startedClaims = 0
  let releaseStartedClaims
  const allClaimsStarted = new Promise((resolve) => {
    releaseStartedClaims = resolve
  })
  const route = loadRoute({
    claims: (requestIndex) => new Promise((resolve) => {
      claimResolvers[requestIndex] = resolve
      startedClaims += 1
      if (startedClaims === requestCount) releaseStartedClaims()
    }),
  })

  const requests = Array.from({ length: requestCount }, () => invoke(route.GET))
  await allClaimsStarted
  assert.equal(route.events.some((event) => event.startsWith('authorization:')), false)

  claimResolvers.forEach((resolve) => resolve(validClaims))
  const responses = await Promise.all(requests)

  assert.deepEqual(responses.map((response) => response.status), [200, 200, 200, 200])
  for (let requestIndex = 0; requestIndex < requestCount; requestIndex += 1) {
    assert.ok(
      route.events.indexOf(`claims:${requestIndex}:done`) <
        route.events.indexOf(`authorization:${requestIndex}`),
    )
  }
  assert.equal(route.resolverCalls(), requestCount)
  assert.equal(route.storageCalls(), requestCount)
})


test('authorized unavailable file cannot resolve or download canonical bytes', async () => {
  const route = loadRoute({ available: false })
  const response = await route.GET(new Request('http://localhost.invalid'), { params: Promise.resolve({ fileId }) })
  assert.equal(response.status, 409)
  assert.equal(route.resolverCalls(), 0)
  assert.equal(route.storageCalls(), 0)
  assert.equal(response.headers.get('Cache-Control'), 'private, no-store')
})
