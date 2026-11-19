/** Transport into the task-owned INTERNAL network. Does not open a host/cloud
 * connection or bypass HTTP authentication. Credentials stay on stdin. */
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'

export const clone = 'swiftpress-photo-engineering-20261118'
export const task = 'photo-engineering-20261118'
const allowed = new Set(['/rest/v1/', '/auth/v1/', '/storage/v1/', '/v1/draft-uploads/', '/v1/validate'])

export async function cloneFetch(input, init = {}) {
  const url = new URL(typeof input === 'string' || input instanceof URL ? input : input.url)
  assert.equal(url.origin, 'http://127.0.0.1:58481')
  assert.ok([...allowed].some(prefix => url.pathname.startsWith(prefix)))
  const body = init.body == null ? null : typeof init.body === 'string' ? Buffer.from(init.body) : Buffer.from(init.body)
  const port = url.pathname.startsWith('/v1/') ? 8001 : 8000
  const command = `const fs=require('fs');const x=JSON.parse(fs.readFileSync(0,'utf8'));fetch('http://127.0.0.1:${port}'+x.path,{method:x.method,headers:x.headers,body:x.body===null?undefined:Buffer.from(x.body,'base64'),redirect:'error',signal:AbortSignal.timeout(15000)}).then(async r=>console.log(JSON.stringify({status:r.status,headers:[...r.headers],body:Buffer.from(await r.arrayBuffer()).toString('base64')}))).catch(()=>process.exit(2))`
  const child = spawn('docker', ['exec', '-i', clone + '-storage', 'node', '-e', command], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] })
  let stdout = ''
  child.stdout.on('data', data => { stdout += data })
  child.stderr.resume()
  child.stdin.end(JSON.stringify({ path: url.pathname + url.search, method: init.method ?? 'GET', headers: [...new Headers(init.headers)], body: body?.toString('base64') ?? null }))
  const code = await new Promise((resolve, reject) => { child.on('error', reject); child.on('exit', resolve) })
  assert.equal(code, 0, 'Owned clone HTTP request failed; do not expose credentials in errors')
  const r = JSON.parse(stdout)
  return new Response(Buffer.from(r.body, 'base64'), { status: r.status, headers: r.headers })
}
