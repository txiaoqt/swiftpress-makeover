import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { generateKeyPairSync, verify } from 'node:crypto'
import test from 'node:test'
import ts from 'typescript'
const require = createRequire(import.meta.url)
const order = '00000000-0000-4000-8000-000000000101'
const session = '00000000-0000-4000-8000-000000000201'
const kid = '00000000-0000-4000-8000-000000000301'
const issuer = 'https://synthetic.supabase.co/auth/v1'
const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' })
function load(path, mocks = {}, globals = {}) {
  const loaded = { exports: {} }
  const code = ts.transpileModule(readFileSync(new URL(path, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  new Function('module', 'exports', 'require', ...Object.keys(globals), code)(loaded, loaded.exports,
    name => name === 'server-only' ? {} : name in mocks ? mocks[name] : require(name), ...Object.values(globals))
  return loaded.exports
}
const signer = load('./realtime-lease.ts')
const env = { SWIFTPRESS_GUEST_REALTIME_ENABLED: 'true', NEXT_PUBLIC_SUPABASE_URL: 'https://synthetic.supabase.co',
  SWIFTPRESS_GUEST_REALTIME_ISSUER: issuer, SWIFTPRESS_GUEST_REALTIME_KEY_ID: kid,
  SWIFTPRESS_GUEST_REALTIME_PRIVATE_KEY: privateKey.export({ format: 'pem', type: 'pkcs8' }) }
const config = signer.guestSignerConfig(env)
const metadata = { contract_version: 1, session_id: session, order_id: order, issuer,
  session_binding: 'b'.repeat(64), expires_at: new Date(100_000).toISOString() }
test('configuration absent, disabled, wrong issuer, missing kid and non-ES256 keys fail closed', () => {
  for (const change of [{ SWIFTPRESS_GUEST_REALTIME_ENABLED: '' }, { SWIFTPRESS_GUEST_REALTIME_ISSUER: 'https://other' },
    { SWIFTPRESS_GUEST_REALTIME_KEY_ID: '' }, { SWIFTPRESS_GUEST_REALTIME_PRIVATE_KEY: 'not-a-key' }]) {
    assert.equal(signer.guestSignerConfig({ ...env, ...change }), null)
  }
  assert.equal(signer.guestSignerConfig({}), null)
  const rsa = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey.export({ format: 'pem', type: 'pkcs8' })
  assert.equal(signer.guestSignerConfig({ ...env, SWIFTPRESS_GUEST_REALTIME_PRIVATE_KEY: rsa }), null)
})
test('own-order JWT uses ES256/P1363, custom role and bounded session lifetime without raw credentials', () => {
  const lease = signer.mintGuestLease(config, metadata, session, order, 20_000)
  const [header, body, signature] = lease.token.split('.')
  assert.equal(verify('sha256', Buffer.from(`${header}.${body}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url')), true)
  assert.deepEqual(JSON.parse(Buffer.from(header, 'base64url')), { alg: 'ES256', typ: 'JWT', kid })
  const claims = JSON.parse(Buffer.from(body, 'base64url'))
  assert.equal(claims.exp, 80); assert.equal(claims.iat, 20)
  assert.equal(claims.role, 'swiftpress_guest_realtime'); assert.equal(claims.guest_order_id, order)
  assert.equal(claims.guest_session_id, session); assert.equal(claims.aud, 'authenticated')
  assert.equal(lease.topic, `swiftpress:guest:order:${order}`)
  assert.equal(signer.mintGuestLease(config, { ...metadata, expires_at: new Date(45_000).toISOString() }, session, order, 20_000).expiresAt, 45_000)
  assert.deepEqual(Object.keys(claims).sort(), ['iss','aud','sub','role','scope','guest_session_id','guest_order_id','guest_session_binding','iat','nbf','exp'].sort())
})
for (const [name, change] of Object.entries({ 'wrong order': { order_id: kid }, 'different session': { session_id: kid },
  expired: { expires_at: new Date(19_000).toISOString() }, malformed: { session_binding: null }, 'untrusted issuer': { issuer: 'other' },
  'missing SQL contract': { contract_version: 2 } })) {
  test(`signer denies ${name}`, () => assert.equal(signer.mintGuestLease(config, { ...metadata, ...change }, session, order, 20_000), null))
}
test('signer requires exact project-advertised public key and kid', async () => {
  const local = publicKey.export({ format: 'jwk' })
  let keys = [{ ...local, kid, alg: 'ES256' }]
  const checked = load('./realtime-lease.ts', {}, { fetch: async () => ({ ok: true, json: async () => ({ keys }) }) })
  assert.equal(await checked.verifyGuestSigner(config), true)
  keys = [{ ...local, kid, alg: 'ES256', x: 'wrong-key' }]
  assert.equal(await checked.verifyGuestSigner(config), false)
  keys = [{ ...local, kid: 'wrong-kid', alg: 'ES256' }]
  assert.equal(await checked.verifyGuestSigner(config), false)
})
function route({ credentials = { sessionId: session, token: 'a'.repeat(64) }, data = metadata, error = null, configured = true } = {}) {
  const calls = []
  const mocks = {
    '../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentials },
    '../../../../../lib/guest/realtime-lease': { ...signer, guestSignerConfig: () => configured ? config : null,
      verifyGuestSigner: async () => true, mintGuestLease: (c,d,s,o) => signer.mintGuestLease(c,d,s,o,20_000) },
    '../../../../../lib/supabase/admin': { createAdminClient: () => ({ rpc: async (name,args) => { calls.push({ name,args }); return { data,error } } }) },
    '../../../../../lib/supabase/config': { getSiteUrl: () => 'https://swiftpress.test' },
  }
  const endpoint = load('../../app/guest/order/[orderId]/realtime/route.ts', mocks)
  return { calls, post: (headers = {}) => endpoint.POST(new Request('https://swiftpress.test/guest/order/id/realtime', {
    method: 'POST', headers: { Origin: 'https://swiftpress.test', 'Sec-Fetch-Site': 'same-origin', 'X-Swiftpress-Guest-Sync': '1', ...headers },
  }), { params: Promise.resolve({ orderId: order }) }) }
}
test('same-origin endpoint uses only protected lease RPC and returns no cookies/order data', async () => {
  const ctx = route(); const response = await ctx.post(); assert.equal(response.status, 200)
  assert.match(response.headers.get('cache-control'), /no-store/)
  const body = await response.json(); assert.deepEqual(Object.keys(body).sort(), ['expiresAt','token','topic'])
  assert.equal(JSON.stringify(body).includes('a'.repeat(64)), false)
  assert.equal(ctx.calls[0].name, 'authorize_guest_realtime_lease')
  assert.equal(ctx.calls[0].args.p_access_token, 'a'.repeat(64))
})
test('cross-origin and missing anti-CSRF header fail before privileged reads', async () => {
  for (const headers of [{ Origin: 'https://attacker.test' }, { 'Sec-Fetch-Site': 'cross-site' }, { 'X-Swiftpress-Guest-Sync': '' }]) {
    const ctx = route(); assert.equal((await ctx.post(headers)).status, 403); assert.equal(ctx.calls.length,0)
  }
})
for (const [name, options, status] of [ ['missing credentials',{ credentials:null },401], ['expired or revoked',{ error:{ code:'28000' } },401],
  ['wrong owner/order',{ error:{ code:'P0002' } },403], ['absent protected SQL',{ error:{ code:'PGRST202' } },503],
  ['missing signer',{ configured:false },503], ['malformed present contract',{ data:{} },503] ]) {
  test(`endpoint denies ${name}`, async () => assert.equal((await route(options).post()).status,status))
}
function lifecycle(authorize, refresh) {
  let now = 0, id = 0, refreshes = 0, requests = 0, closes = 0, ended = 0
  const timers = new Map(), states = [], connections = []
  const add = (fn,delay,interval=0) => { timers.set(++id,{ fn,at:now+delay,interval }); return id }
  const globals = { setTimeout: (fn,delay)=>add(fn,delay), clearTimeout:id=>timers.delete(id),
    setInterval:(fn,delay)=>add(fn,delay,delay),clearInterval:id=>timers.delete(id) }
  const { startGuestTracking } = load('./realtime-tracking.ts',{},globals)
  const stop = startGuestTracking(order, { now:()=>now, authorize: async signal => {
    requests++; return authorize ? authorize(signal,now) : { token:'synthetic-jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:now+60_000 }
  }, connect:(lease,event,state)=> { const c={ lease,event,state };connections.push(c);return { renew:async()=>{},close:()=>closes++ } },
  refresh:()=>{refreshes++;return refresh?.()},ready:value=>states.push(value),ended:()=>ended++ })
  const settle = async()=> { for(let i=0;i<8;i++) await Promise.resolve() }
  return { stop,settle,connections,states,get refreshes(){return refreshes},get requests(){return requests},get closes(){return closes},get ended(){return ended},
    async tick(ms){ const target=now+ms; await settle(); while(true){const next=[...timers].filter(([,t])=>t.at<=target).sort((a,b)=>a[1].at-b[1].at)[0];
      if(!next)break;const [key,t]=next;now=t.at;timers.delete(key);if(t.interval)timers.set(key,{...t,at:now+t.interval});t.fn();await settle() }now=target;await settle() } }
}
const hint = { feature:'orders',event_id:order }
test('join catch-up, duplicate/delayed hints, storms and reconnect are bounded; live has no fallback reads', async()=>{
  const ctx=lifecycle();await ctx.settle();assert.equal(ctx.connections.length,1)
  ctx.connections[0].state(true);await ctx.tick(250);assert.equal(ctx.refreshes,1)
  ctx.connections[0].event(hint);ctx.connections[0].event(hint);await ctx.tick(2_000);assert.equal(ctx.refreshes,2)
  for(let i=0;i<100;i++)ctx.connections[0].event({feature:'orders',event_id:`00000000-0000-4000-8000-${String(i+400).padStart(12,'0')}`})
  await ctx.tick(2_000);assert.equal(ctx.refreshes,3)
  await ctx.tick(30_000);assert.equal(ctx.refreshes,3);assert.equal(ctx.requests,1)
  ctx.connections[0].state(false);ctx.connections[0].state(true);await ctx.tick(250);assert.equal(ctx.refreshes,4)
  ctx.stop();const n=ctx.refreshes;ctx.connections[0].event({...hint,event_id:session});await ctx.tick(120_000)
  assert.equal(ctx.refreshes,n);assert.equal(ctx.closes,1);assert.equal(ctx.requests,1)
})
test('unavailable configuration preserves 15-second refresh and stops after three bounded authorization attempts',async()=>{
  const ctx=lifecycle(()=>null);await ctx.tick(180_000);assert.equal(ctx.requests,3);assert.equal(ctx.connections.length,0);assert.ok(ctx.refreshes>=10);ctx.stop()
})
test('renewal occurs near lease expiry rather than heartbeat; session loss closes subscription',async()=>{
  let calls=0;const ctx=lifecycle((signal,now)=>++calls===1?{ token:'jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:now+60_000 }:'ended')
  await ctx.settle();ctx.connections[0].state(true);await ctx.tick(49_000);assert.equal(ctx.requests,1)
  await ctx.tick(1_000);assert.equal(ctx.requests,2);assert.equal(ctx.ended,1);assert.equal(ctx.closes,1)
  await ctx.tick(180_000);assert.equal(ctx.requests,2)
})
test('cleanup rejects a stale authorization response, with no channel or refresh',async()=>{
  let resolve;const ctx=lifecycle(()=>new Promise(r=>{resolve=r}));await ctx.settle();ctx.stop()
  resolve({token:'jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:60_000});await ctx.tick(180_000)
  assert.equal(ctx.connections.length,0);assert.equal(ctx.refreshes,0)
})
test('wrong topic, malformed expiry and short lease cannot establish a subscription',async()=>{
  for(const lease of [{token:'jwt',topic:'swiftpress:super',expiresAt:60_000},{token:'jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:Infinity},
    {token:'jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:1_000}]){
    const ctx=lifecycle(()=>lease);await ctx.settle();assert.equal(ctx.connections.length,0);ctx.stop()
  }
})
test('completion and scope effect owns cleanup; subscriber hints never become authoritative order data',()=>{
  const source=readFileSync(new URL('../../app/guest/order/[orderId]/tracking-refresh.tsx',import.meta.url),'utf8')
  assert.match(source,/if \(complete\) return/);assert.match(source,/active = false; stop\(\)/)
  assert.match(source,/\[complete, orderId, router, startRefresh\]/);assert.match(source,/startRefresh\(\(\) => router.refresh\(\)\)/)
  assert.match(source,/accessToken: async \(\) => token/);assert.match(source,/private: true/)
  assert.doesNotMatch(source,/createBrowserClient|setSession|service_role|swiftpress_guest_token/)
})

test('untrusted signing key cannot forge a lease signature', () => {
  const lease=signer.mintGuestLease(config,metadata,session,order,20_000)
  const [header,body,signature]=lease.token.split('.')
  const other=generateKeyPairSync('ec',{namedCurve:'prime256v1'}).publicKey
  assert.equal(verify('sha256',Buffer.from(`${header}.${body}`),{key:other,dsaEncoding:'ieee-p1363'},Buffer.from(signature,'base64url')),false)
  const changed=Buffer.from(JSON.stringify({...JSON.parse(Buffer.from(body,'base64url')),role:'authenticated'})).toString('base64url')
  assert.equal(verify('sha256',Buffer.from(`${header}.${changed}`),{key:publicKey,dsaEncoding:'ieee-p1363'},Buffer.from(signature,'base64url')),false)
})

test('slow protected refresh has one active request and only one trailing refresh',async()=>{
  const resolvers=[];const ctx=lifecycle(undefined,()=>new Promise(resolve=>resolvers.push(resolve)))
  await ctx.settle();ctx.connections[0].state(true);await ctx.tick(250);assert.equal(ctx.refreshes,1)
  for(let i=0;i<10;i++)ctx.connections[0].event({feature:'orders',event_id:`00000000-0000-4000-8000-${String(i+600).padStart(12,'0')}`})
  await ctx.tick(20_000);assert.equal(ctx.refreshes,1)
  resolvers.shift()();await ctx.tick(250);assert.equal(ctx.refreshes,2)
  ctx.stop();resolvers.shift()();await ctx.tick(60_000);assert.equal(ctx.refreshes,2)
})
test('expired connection callbacks cannot restore live state or schedule stale refreshes',async()=>{
  const ctx=lifecycle((signal,now)=>now===0?{token:'jwt',topic:`swiftpress:guest:order:${order}`,expiresAt:60_000}:null)
  await ctx.settle();const old=ctx.connections[0];old.state(true);await ctx.tick(50_000)
  assert.equal(ctx.closes,1);const before=ctx.refreshes;old.state(true);old.event(hint);await ctx.tick(250)
  assert.equal(ctx.refreshes,before);assert.equal(ctx.states.at(-1),false);ctx.stop()
})

test('client keeps compatibility tracking on subscription-only denial, ends only on expired credentials, and does not start when complete',async()=>{
  for(const [status,expected,complete] of [[403,null,false],[503,null,false],[401,'ended',false],[200,undefined,true]]){
    let deps
    const component=load('../../app/guest/order/[orderId]/tracking-refresh.tsx',{
      '@supabase/supabase-js':{},
      react:{useEffect:fn=>fn(),useState:()=>[null,()=>{}],useRef:()=>({current:null}),useTransition:()=>[false,fn=>fn()]},
      'next/navigation':{useRouter:()=>({refresh(){},replace(){}})},
      '../../../../lib/guest/realtime-tracking':{startGuestTracking:(id,value)=>{deps=value;return()=>{}}},
      '../../../../lib/supabase/config':{},
    },{fetch:async()=>new Response('{}',{status})})
    component.TrackingRefresh({complete,orderId:order})
    if(complete)assert.equal(deps,undefined)
    else assert.equal(await deps.authorize(new AbortController().signal),expected)
  }
})
