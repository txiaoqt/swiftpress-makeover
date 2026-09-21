import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { join, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import test from 'node:test'

const root = fileURLToPath(new URL('../../', import.meta.url))
const read = (path) => readFileSync(join(root, path), 'utf8')
const routes = [
  'uploads/authorize/route.ts',
  'uploads/register/route.ts',
  'uploads/process/route.ts',
  'files/[fileId]/canonical/route.ts',
]

function sourceFiles(directory) {
  return readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const path = join(directory, entry.name)
    return entry.isDirectory() ? sourceFiles(path) : /\.(?:ts|tsx)$/.test(entry.name) ? [path] : []
  })
}

test('Guest credentials retain the exact private cookie boundary', () => {
  const source = read('lib/auth/guest-session.ts')
  const options = source.match(/const guestCookieOptions = \{([\s\S]*?)\n\}/)?.[1]
  assert.ok(options, 'Guest cookie options must exist')
  assert.match(options, /httpOnly:\s*true/)
  assert.match(options, /sameSite:\s*'lax'/)
  assert.match(options, /secure:\s*process\.env\.NODE_ENV === 'production'/)
  assert.deepEqual([...options.matchAll(/path:\s*'([^']*)'/g)].map((match) => match[1]), ['/guest'])
  assert.match(source, /store\.set\(guestSessionCookieName, sessionId, guestCookieOptions\)/)
  assert.match(source, /store\.set\(guestTokenCookieName, token, guestCookieOptions\)/)
  assert.match(source, /guestOrderAnchorCookieName = 'swiftpress_guest_order_anchor'/)
  assert.match(source, /store\.set\(guestOrderAnchorCookieName, orderId, guestCookieOptions\)/)
  assert.match(source, /store\.set\(guestOrderAnchorCookieName, '', expired\)/)
})

test('Authenticated Guest handlers exist only within the Guest cookie path', () => {
  for (const route of routes) {
    const source = read(`app/guest/api/${route}`)
    assert.match(source, /import.*readGuestCredentials/)
    assert.match(source, /await readGuestCredentials\(\)/)
    assert.equal(existsSync(join(root, `app/api/guest/${route}`)), false)
  }
  for (const path of sourceFiles(join(root, 'app'))) {
    if (path.endsWith('route.ts') && /readGuestCredentials/.test(readFileSync(path, 'utf8'))) {
      assert.ok(path.startsWith(join(root, 'app/guest') + sep), path)
    }
  }
})

test('Guest upload requests use the cookie-aligned authorization and registration URLs', () => {
  const source = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.match(source, /fetch\('\/guest\/api\/uploads\/authorize'/)
  assert.match(source, /fetch\('\/guest\/api\/uploads\/register'/)
})

test('Active application sources have no obsolete Guest API URL callers', () => {
  for (const directory of ['app', 'components', 'lib']) {
    for (const path of sourceFiles(join(root, directory))) {
      assert.doesNotMatch(readFileSync(path, 'utf8'), /\/api\/guest\//, path)
    }
  }
})
