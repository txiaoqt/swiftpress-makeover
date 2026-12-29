import { allowsRoute, portals } from './portals.mjs'
import { readFileSync } from 'node:fs'

const { pages, api } = JSON.parse(readFileSync(new URL('./inventory.json', import.meta.url)))
export const siteKeys = ['NEXT_PUBLIC_SITE_URL', 'NEXT_PUBLIC_STAFF_SITE_URL', 'NEXT_PUBLIC_ADMIN_SITE_URL']

export function publicSettings(env) {
  const keys = [...siteKeys, 'NEXT_PUBLIC_SUPABASE_URL']
  for (const key of keys) {
    const value = env[key]
    if (!value?.startsWith('https://') || new URL(value).origin !== value) {
      throw Error(key + ' must be an HTTPS origin without a trailing slash')
    }
  }
  if (new Set(keys.map(key => env[key])).size !== keys.length) throw Error('Use distinct HTTPS origins')
  if (!/^https:\/\/[a-z0-9]{20}\.supabase\.co$/.test(env.NEXT_PUBLIC_SUPABASE_URL)) {
    throw Error('Expected the hosted Supabase project URL')
  }
  const key = env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
  if (!/^sb_publishable_[\w-]+$/.test(key)) throw Error('A Supabase publishable key is required')
  return Object.fromEntries([...keys, 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY'].map(k => [k, env[k]]))
}

// Match only paths included by the selected worker. Vercel forwards the original
// query and body. Keep GET API routes ahead of SPA rewrites (including callbacks).
function pattern(paths) {
  return '^(' + paths.map(path => path.split('/').map(part => {
    if (part.startsWith(':')) return '[^/]+'
    if (!/^[a-zA-Z0-9_-]*$/.test(part)) throw Error('Unexpected route segment')
    return part
  }).join('/')).join('|') + ')/?$'
}

export function vercelConfig(env) {
  const portal = portals.find(p => p.role === env.SWIFTPRESS_PORTAL)
  if (!portal) throw Error('Set SWIFTPRESS_PORTAL to customer, branch_admin or super_admin')
  const { NEXT_PUBLIC_SUPABASE_URL: backend } = publicSettings(env)
  const eligible = path => allowsRoute(portal.role, path)
  const screens = pages.filter(eligible)
  const handlers = api.map(entry => entry.split(' ')[1]).filter(eligible)
  const gateway = backend + '/functions/v1/' + portal.functionName + '$1'
  const headers = { 'Cache-Control': 'private, no-store' }
  return {
    version: 3,
    routes: [
      { src: pattern(handlers), dest: gateway, headers },
      { src: pattern(screens), methods: ['POST'], dest: gateway, headers },
      { handle: 'filesystem' },
      { src: pattern(screens), methods: ['GET', 'HEAD'], dest: '/index.html', headers },
    ],
  }
}
