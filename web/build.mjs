import fs from 'node:fs'
import { createHash } from 'node:crypto'
import assert from 'node:assert/strict'
import path from 'node:path'
import ts from 'typescript'
import { parts, selectCode } from './rpc-modules.mjs'
import { build as bundle } from 'esbuild'
import { build, loadEnv, normalizePath } from 'vite'
import { allowsAction, allowsRoute, portals } from './portals.mjs'
import { runPortalBuilds } from './run-portals.mjs'

const root = process.cwd()
const here = (name) => normalizePath(path.resolve(root, name))
const relative = (id) => normalizePath(path.relative(root, id))
const development = process.argv.includes('--dev')
const edgeFunction = process.argv.includes('--function')
const hosted = process.argv.includes('--hosted')
const roleArgument = process.argv.find((arg) => arg.startsWith('--portal='))?.slice(9)
if (!roleArgument && !edgeFunction) {
  await runPortalBuilds(portals, process.argv.slice(2), development)
  if (!development && !hosted && !process.exitCode) {
    const digest = createHash('sha256')
    for (const { role } of portals) {
      digest.update(fs.readFileSync('.edge/server-' + role + '.mjs'))
      digest.update(fs.readFileSync('web/dist/' + role + '/index.html'))
    }
    fs.writeFileSync('.edge/preview-id', digest.digest('hex'))
  }
  process.exit(process.exitCode || 0)
}
const portal = portals.find(({ role }) => role === (roleArgument ?? 'customer'))
if (!portal) throw Error('Unknown SwiftPress portal: ' + roleArgument)
const { role } = portal
const portalEnv = loadEnv('production', root, 'NEXT_PUBLIC_')
const siteKeys = {
  customer: 'NEXT_PUBLIC_SITE_URL',
  branch_admin: 'NEXT_PUBLIC_STAFF_SITE_URL',
  super_admin: 'NEXT_PUBLIC_ADMIN_SITE_URL',
}
function portalOrigin(key) {
  const app = portals.find((item) => item.role === key)
  if (!hosted) return development ? 'http://localhost:' + app.dev : 'http://127.0.0.1:' + app.preview
  const origin = portalEnv[siteKeys[key]]
  if (!origin?.startsWith('https://') || new URL(origin).origin !== origin) {
    throw Error(siteKeys[key] + ' must be a bare HTTPS origin')
  }
  return origin
}
const site = portalOrigin(role)
if (hosted && new Set(portals.map(({ role }) => portalOrigin(role))).size !== portals.length) {
  throw Error('Each SwiftPress portal requires its own hosted origin')
}
const portalRoutes = (routes) => routes.filter(([pattern]) => allowsRoute(role, pattern))
const env = loadEnv('production', root, 'NEXT_PUBLIC_SUPABASE_')
const pages = [], layouts = [], api = [], actions = new Map(), clients = new Map()
const entries = [], ids = new Set()
const methods = []
function exportsOf(file, code) {
  const src = ts.createSourceFile(file, code, ts.ScriptTarget.Latest)
  const names = []
  for (const stmt of src.statements) {
    if (!stmt.modifiers?.some((m) => m.kind === ts.SyntaxKind.ExportKeyword)) continue
    if (stmt.modifiers.some((m) => m.kind === ts.SyntaxKind.DefaultKeyword)) names.push('default')
    else if (ts.isFunctionDeclaration(stmt) || ts.isClassDeclaration(stmt)) names.push(stmt.name.text)
    else if (ts.isVariableStatement(stmt)) {
      names.push(...stmt.declarationList.declarations.map((d) => d.name.text))
    }
  }
  return names
}
const routes = JSON.parse(fs.readFileSync('web/routes.json', 'utf8'))
const files = ['app', 'components', 'lib'].flatMap((dir) =>
  fs.readdirSync(dir, { recursive: true }).map((name) => dir + '/' + normalizePath(name))
).sort()
for (const file of files) {
  if (!/\.tsx?$/.test(file) || file.includes('.test.') || file === 'app/api/super-admin/pilot/route.ts') {
    continue
  }
  const code = fs.readFileSync(file, 'utf8')
  if (/^\s*['"]use server['"]/.test(code)) {
    const names = exportsOf(file, code)
    for (const name of names) {
      if (ids.has(name)) throw Error('Duplicate ' + name)
      ids.add(name)
    }
    if (allowsAction(role, file)) entries.push('import {' + names.join(',') + '} from "./' + file + '"')
    actions.set(file, names)
  }
  if (!Object.hasOwn(routes, file)) continue
  const pattern = routes[file]
  const list = file.endsWith('/route.ts') ? api : file.endsWith('/layout.tsx') ? layouts : pages
  const name = 'M' + (pages.length + layouts.length + api.length)
  if (list === api) {
    for (const method of exportsOf(file, code)) {
      if (/^(GET|POST|HEAD|PUT|OPTIONS|PATCH|DELETE)$/.test(method)) methods.push(method + ' ' + pattern)
    }
  }
  if (allowsRoute(role, pattern) && !(role !== 'customer' && pattern === '/')) {
    entries.push('import ' + (list === api ? '* as ' : '') + name + ' from "./' + file + '"')
  }
  list.push([pattern, name])
}
for (const list of [pages, api, layouts]) {
  list.sort(([a], [b]) => a.split(':').length - b.split(':').length || b.length - a.length)
}
layouts.sort(([a], [b]) => b.length - a.length)
const table = (list) =>
  '[' + list.map(([path, name]) => '[' + JSON.stringify(path) + ',' + name + ']').join(',') + ']'
console.log({ pages: pages.length, actions: ids.size, handlers: api.length, layouts: layouts.length })
const baseline = JSON.parse(fs.readFileSync('web/inventory.json', 'utf8'))
assert.deepEqual(pages.map(([p]) => p).sort(), baseline.pages)
assert.deepEqual(methods.sort(), baseline.api)
assert.deepEqual([...ids].sort(), baseline.actions)
assert.equal(layouts.length, 5)
const direct = portalRoutes(pages).map(([p]) => p).filter((p) =>
  p === '/staff/orders/create-manual/:submissionId' ||
  [
    '/order/payment-return/:submissionId',
    '/order/draft/:submissionId/payment',
    '/order/draft/:submissionId/configuration',
  ].includes(p) ||
  ['/dashboard', '/account', '/branch-selection', '/order/new', '/orders', '/notifications'].includes(p) ||
  ['/', '/login', '/register', '/forgot-password', '/staff/job-batches/:batchId'].includes(p) ||
  (p.startsWith('/auth/') && !p.endsWith('/setup')) ||
  (/^\/(staff|super-admin)(\/|$)/.test(p) && !p.includes(':'))
)
// Only reviewed modules using public clients and user-authorized RPCs can run locally.
const browserFiles = new Set([
  ...parts.keys(),
  'app/register/actions.ts',
  'app/forgot-password/actions.ts',
  'app/account/actions.ts',
  'app/staff/account/actions.ts',
  'app/super-admin/account/actions.ts',
  'app/order/new/actions.ts',
  'app/notifications/actions.ts',
  'lib/payments/mr08-actions.ts',
  ...[
    'actions',
    'broadcast-scope-action',
    'book-binding/actions',
    'bw-print/actions',
    'colored-print/actions',
    'inventory/read-action',
    'inventory/transfers/actions',
    'inventory/transfers/package-actions',
    'order-verification/actions',
    'orders/[orderId]/actions',
    'orders/create-manual/actions',
    'photo-print/actions',
    'standard-operations/actions',
    'tarpaulin/actions',
  ].map((f) => 'app/staff/' + f + '.ts'),
  ...[
    'actions',
    'configuration/actions',
    'configuration/broadcast-scope-action',
    'configuration/physical-inventory-actions',
    'configuration/standard-pricing-actions',
    'inventory/actions',
    'inventory/package-action',
    'inventory/read-action',
    'inventory/transfers/actions',
    'inventory/transfers/package-return-actions',
  ].map((f) => 'app/super-admin/' + f + '.ts'),
  'app/orders/[orderId]/tarpaulin-actions.ts',
  ...['configuration/actions', 'configuration/tarpaulin-actions', 'photo-actions', 'review/actions']
    .map((f) => 'app/order/draft/[submissionId]/' + f + '.ts'),
].filter((file) => allowsAction(role, file)))
const browserNames = (file) => parts.get(file)?.names ?? actions.get(file)
const localActions = [...browserFiles].flatMap((file) =>
  browserNames(file).map((name) =>
    JSON.stringify(name) + ':()=>import("@/' + file + '?rpc").then(m=>m.' + name + ')'
  )
)
// Keep the Next reference implementation separate from the SPA credential flow.
localActions.push('"loginAction":()=>import("@/web/password-login.mjs").then(m=>m.loginAction)')
console.log('Browser actions', localActions.length)
const localIds = [...browserFiles].flatMap(browserNames).concat('loginAction')
const portalActions = [...actions].filter(([file]) => allowsAction(role, file)).flatMap(([, names]) => names)
assert.equal(new Set(localIds).size, localIds.length)
for (const name of localIds) assert(ids.has(name))
fs.mkdirSync('.edge', { recursive: true })
fs.writeFileSync(
  '.edge/routes-' + role + '.json',
  JSON.stringify(
    {
      direct,
      localIds,
      protectedPages: portalRoutes(pages).map(([p]) => p).filter((p) => !direct.includes(p)),
      protectedActions: portalActions.filter((a) => !localIds.includes(a)),
    },
    null,
    2,
  ),
)
entries.push(
  'import {serve} from "./web/edge/server.mjs";serve({localIds:' + JSON.stringify(localIds) + ',pages:' +
    table(portalRoutes(pages).map(([p, name]) => [p, direct.includes(p) ? 'null' : name])) + ',layouts:' +
    table(portalRoutes(layouts).filter(([p]) => p !== '/staff' && p !== '/super-admin' && p !== '/guest')) + ',api:' +
    table(portalRoutes(api)) +
    ',actions:{' + portalActions.join(',') + '},portal:' + JSON.stringify(portal) + '})',
)
function stub(file, names) {
  return names.map((name, i) =>
    'const f' + i + '=Object.assign(function(){},{clientRef:' + JSON.stringify(file + '#' + name) +
    '});export {f' + i + ' as ' + name + '}'
  ).join('\n')
}
const portalDefine = { 'process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL': JSON.stringify(role) }
const define = {
  ...portalDefine,
  'process.env.NEXT_PUBLIC_SITE_URL': JSON.stringify(site),
  'process.env.NEXT_PUBLIC_STAFF_SITE_URL': JSON.stringify(portalOrigin('branch_admin')),
}
await bundle({
  stdin: { resolveDir: root, contents: entries.join('\n') },
  bundle: true,
  format: 'esm',
  platform: 'node',
  target: 'es2022',
  jsx: 'automatic',
  outfile: edgeFunction
    ? 'supabase/functions/' + portal.functionName + '/generated.mjs'
    : development
    ? '.edge/dev-' + role + '.mjs'
    : '.edge/server-' + role + '.mjs',
  define: {
    ...(edgeFunction ? {
      ...portalDefine,
      ...(role !== 'customer' && { 'process.env.NEXT_PUBLIC_SITE_URL': 'process.env.' + siteKeys[role] }),
    } : define),
    'process.env.NODE_ENV': edgeFunction || hosted ? '"production"' : '"development"',
    'process.env.SWIFTPRESS_FUNCTION': JSON.stringify(edgeFunction ? '1' : '0'),
    'process.env.SWIFTPRESS_DEV': JSON.stringify(development ? '1' : '0'),
  },
  banner: {
    js:
      "import {createRequire} from 'node:module';const require=createRequire(import.meta.url);import process from 'node:process';import {Buffer} from 'node:buffer';",
  },
  plugins: [{
    name: 'edge',
    setup(b) {
      b.onResolve(
        { filter: /^(@\/web\/(nav|invalidation|request-scope\.mjs|customer-context\.mjs)|server-only)$/ },
        () => ({ path: here('web/edge/runtime.mjs') }),
      )
      b.onResolve({ filter: /^@\/web\/(link|image|form)$/ }, ({ path }) => ({ path, namespace: 'ui' }))
      b.onLoad({ filter: /.*/, namespace: 'ui' }, ({ path }) => ({ contents: stub(path, ['default']) }))
      b.onLoad({ filter: /\.tsx?$/ }, ({ path }) => {
        if (path.includes('node_modules')) return
        const file = relative(path), code = fs.readFileSync(path, 'utf8')
        if (code.includes("import { cache } from 'react'")) {
          return {
            contents: code.replace(
              "import { cache } from 'react'",
              "import { cache } from '@/web/edge/runtime.mjs'",
            ),
            loader: file.endsWith('.tsx') ? 'tsx' : 'ts',
          }
        }
        if (!/^\s*['"]use client['"]/.test(code)) return
        clients.set(file, true)
        return { contents: stub(file, exportsOf(file, code)) }
      })
    },
  }],
})
if (edgeFunction) process.exit(0)
const aliases = { '@': here('.'), 'node:crypto': here('web/reads.mjs') }
const registry = [...clients.keys()].sort().map((f) => JSON.stringify(f) + ':()=>import("@/' + f + '")')

const pageFiles = new Map(Object.entries(routes).filter(([file]) => file.endsWith('/page.tsx'))
  .map(([file, path]) => [path, file]))
const loaders = direct.map((p) =>
  JSON.stringify(p) + ':()=>import("@/' +
    pageFiles.get(p === '/' && role !== 'customer' ? '/login' : p) + '")'
)
for (const p of ['/staff', '/super-admin'].filter((p) => allowsRoute(role, p))) {
  loaders.push('"' + p + '/layout":()=>import("@/app' + p + '/layout.tsx")')
}
console.log('Direct browser pages', direct.length)
const virtual = 'export const clients={' + registry.join(',') + '};export const paths=' +
  JSON.stringify(portalRoutes(pages).map(([p]) => p)) + ';export const direct={' + loaders.join(',') + '}\n' +
  (role === 'customer'
    ? 'export {default as GuestLayout} from "@/app/guest/layout";' +
      'export {CustomerWorkspace} from "@/web/customer-workspace";'
    : 'export const GuestLayout=null,CustomerWorkspace=null;') +
  (role === 'super_admin'
    ? 'import {configureBrowserBranchSource} from "@/components/super-admin/admin-query-provider";' +
      'import {getBranchManagement} from "@/lib/super-admin/branch-management";' +
      'configureBrowserBranchSource(getBranchManagement);'
    : '')

const reads = new Set([
  'auth/password-recovery',
  'auth/registered-customer',
  'auth/staff-sign-out',
  'payments/mr08-financial-reader',
  'inventory/transfer-actions',
  'order/registered-order-rpc-diagnostic',
  'public/shop-branding',
  'supabase/public',
  'notifications/server',
  'staff/branch-admin-workspace',
  'staff/standard-operations',
  'staff/manual-drafts',
  'staff/dashboard-insights',
  'staff/branch-admin-reports',
  'super-admin/branch-management',
  'super-admin/dashboard',
  'super-admin/global-configuration',
  'super-admin/inventory-administration',
  'super-admin/physical-inventory-configuration',
  'super-admin/reporting-and-export',
  'super-admin/standard-pricing-loader',
].map((name) => 'lib/' + name + '.ts'))
const flagNames = [
  'MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED',
  'SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED',
  'SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED',
  'SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED',
]
const flags = loadEnv('production', root, flagNames)
const config = {
  configFile: false,
  root: here('web'),
  cacheDir: here('node_modules/.vite/' + role),
  publicDir: here('public'),
  css: { postcss: root },
  esbuild: { jsx: 'automatic' },
  resolve: { alias: aliases },
  define: {
    ...define,
    ...Object.fromEntries(
      ['URL', 'PUBLISHABLE_KEY'].map(
        (key) => [
          'process.env.NEXT_PUBLIC_SUPABASE_' + key,
          JSON.stringify(env['NEXT_PUBLIC_SUPABASE_' + key]),
        ],
      ),
    ),
  },
  build: {
    outDir: here('web/dist/' + role),
    target: 'esnext',
    rollupOptions: {
      onwarn(w, warn) {
        if (w.code !== 'MODULE_LEVEL_DIRECTIVE') warn(w)
      },
    },
  },
  plugins: [{
    name: 'swiftpress',
    enforce: 'pre',
    resolveId(id, importer) {
      if (id === 'virtual:actions') return '\0actions'
      if (id === 'virtual:registry') return '\0registry'
      if (id === 'server-only' || id.startsWith('node:') || id.startsWith('@/web/edge/')) {
        this.error('Unexpected browser import ' + id + ' from ' + importer)
      }
    },
    load(id) {
      if (id === '\0actions') return 'export default {' + localActions.join(',') + '}'
      if (id.endsWith('?rpc') && browserFiles.has(relative(id.slice(0, -4)))) {
        return selectCode(relative(id.slice(0, -4)), fs.readFileSync(id.slice(0, -4), 'utf8'))
      }
      if (id === '\0registry') return virtual
      const file = relative(id)
      if (file === 'app/guest/layout.tsx') {
        // Share only the original JSX. The worker keeps guest credentials and
        // supplies the two authorized navigation fields alongside the page.
        const source = ts.createSourceFile(file, fs.readFileSync(id, 'utf8'), ts.ScriptTarget.Latest)
        const layout = source.statements.find((n) =>
          ts.isFunctionDeclaration(n) && n.name?.text === 'GuestLayout'
        )
        const markup = layout.body.statements.find(ts.isReturnStatement).getText(source)
        const imports = source.statements.filter((n) =>
          ts.isImportDeclaration(n) &&
          ['@/web/link', '@/web/image', '@/components/layout/link-progress'].includes(n.moduleSpecifier.text)
        )
        return imports.map((n) => n.getText(source)).join('\n') +
          '\nexport default function GuestLayout({children, shopName, canChooseService, recovery}) {' +
          markup + '}'
      }
      if (file === 'lib/staff/manual-operations.ts') return selectCode(file, fs.readFileSync(id, 'utf8'))
      if (file === 'lib/supabase/server.ts') return "export {createClient} from '@/lib/supabase/client'"
      if (
        file === 'components/layout/protected-screen.tsx'
      ) {
        return 'export {ProtectedScreen} from "@/web/protected-screen.jsx"'
      }
      const names = actions.get(file)
      if (names) {
        return 'import {action} from "@/web/nav.jsx";' +
          names.map((n) => 'export const ' + n + '=action("' + n + '");').join('')
      }
    },
    transform(code, id) {
      const file = relative(id)
      if (
        file === 'lib/staff/manual-operations.ts' || file === 'app/order/new/actions.ts?rpc' ||
        file === 'app/order/draft/[submissionId]/layout.tsx'
      ) {
        for (const key of flagNames) {
          code = code.replaceAll(
            'process.env.' + key,
            JSON.stringify(flags[key] === 'true' ? 'true' : 'false'),
          )
        }
        return code
      }
      if (reads.has(file) || ['lib/auth/super-admin.ts', 'lib/auth/branch-admin.ts'].includes(file)) {
        code = code.replace(/import ['"]server-only['"];?/g, '').replace(
          "import { cache } from 'react'",
          "import { cache } from '@/web/reads.mjs'",
        )
      }
      if (
        !id.includes('node_modules') && /\.[jt]sx?(\?rpc)?$/.test(id) &&
        (/^\s*['"]use server['"]/.test(code) || /process\.env\.(?!NEXT_PUBLIC_|NODE_ENV)/.test(code))
      ) this.error('Private module ' + id)
      if (file.startsWith('lib/')) return code
    },
  }],
}
if (development) await (await import('./dev.mjs')).develop(config, portalRoutes(api), portal)
else await build(config)
