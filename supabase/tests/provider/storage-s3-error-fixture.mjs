/** Fault-injection S3 test double, only inside the network-disabled fixture.
 * Simulates legal HTTP-200 per-key errors and missing acknowledgements.
 * This is NOT an S3 implementation or a real cloud credentials endpoint.
 */
import http from 'node:http'
import { createHash } from 'node:crypto'
const objects = new Map()
const observations = []
let mode = 'per-key-error'
http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://127.0.0.1:9000')
  const chunks = []
  for await (const chunk of req) chunks.push(chunk)
  const body = Buffer.concat(chunks)
  if (u.pathname === '/__proof') {
    res.setHeader('Content-Type', 'application/json')
    res.end(JSON.stringify({ mode, objects: [...objects].map(([key, o]) => ({ key, bytes: o.body.length })), observations }))
    return
  }
  if (u.pathname === '/__mode' && req.method === 'POST') {
    const value = body.toString()
    if (!['per-key-error', 'omitted', 'lost-response'].includes(value)) { res.writeHead(400); res.end(); return }
    mode = value; res.end('ok'); return
  }
  if (req.method === 'PUT') {
    const etag = '"' + createHash('md5').update(body).digest('hex') + '"'
    objects.set(u.pathname, { body, etag, type: req.headers['content-type'] ?? 'application/pdf' })
    res.setHeader('ETag', etag); res.end(); return
  }
  if (req.method === 'HEAD' || req.method === 'GET') {
    const o = objects.get(u.pathname)
    if (!o) { res.writeHead(404, { 'Content-Type': 'application/xml' }); res.end('<Error><Code>NoSuchKey</Code></Error>'); return }
    res.writeHead(200, { 'Content-Length': String(o.body.length), 'Content-Type': o.type, ETag: o.etag, 'Last-Modified': new Date().toUTCString() })
    res.end(req.method === 'HEAD' ? undefined : o.body); return
  }
  if (req.method === 'POST' && u.searchParams.has('delete')) {
    const keys = [...body.toString().matchAll(/<Key>([\s\S]*?)<\/Key>/g)].map(m => m[1].replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>'))
    observations.push({ operation: 'DeleteObjects', mode, keys, retainedBefore: keys.filter(k => objects.has('/local-qualification/' + k)).length })
    if (mode === 'lost-response') {
      for (const key of keys) objects.delete('/local-qualification/' + key)
      req.socket.destroy(); return
    }
    const errors = mode === 'omitted' ? '' : keys.map(key => '<Error><Key>' + key + '</Key><Code>AccessDenied</Code><Message>Synthetic retained backend bytes</Message></Error>').join('')
    res.writeHead(200, { 'Content-Type': 'application/xml' })
    res.end('<DeleteResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">' + errors + '</DeleteResult>')
    return
  }
  res.writeHead(400); res.end()
}).listen(9000, '127.0.0.1')
