import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv } from 'vite'

const here = path => fileURLToPath(new URL(path, import.meta.url))
const backend = 'http://127.0.0.1:3000'
const publicEnv = loadEnv('development', here('../'), 'NEXT_PUBLIC_SUPABASE_')
const adapters = new Set([
  'app/super-admin/branches/actions',
  'app/super-admin/staff/actions',
  'app/notifications/actions',
  'app/staff/broadcast-scope-action',
  'app/super-admin/configuration/broadcast-scope-action',
  'lib/payments/mr08-actions',
  'app/order/draft/[submissionId]/payment/actions',
])

export default defineConfig({
  root: here('./'),
  publicDir: false,
  esbuild: { jsx: 'automatic' },
  build: {
    rollupOptions: {
      onwarn(warning, warn) {
        if (warning.code === 'MODULE_LEVEL_DIRECTIVE' && warning.message.includes('use client')) return
        warn(warning)
      },
      output: {
        manualChunks: {
          react: ['react', 'react-dom/client', 'react-router-dom'],
          supabase: ['@supabase/ssr', '@supabase/supabase-js'],
        },
      },
    },
  },
  css: { postcss: here('../') },
  define: {
    'process.env.NEXT_PUBLIC_SUPABASE_URL': JSON.stringify(publicEnv.NEXT_PUBLIC_SUPABASE_URL ?? ''),
    'process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY': JSON.stringify(publicEnv.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? ''),
  },
  resolve: {
    alias: {
      '@': here('../'),
      'next/link': here('src/link.tsx'),
      'next/navigation': here('src/navigation.ts'),
      'next/image': here('src/image.tsx'),
    },
  },
  plugins: [{
    name: 'swiftpress-local-pilot',
    enforce: 'pre',
    resolveId(id) {
      if (adapters.has(id.replace(/^(\.\.\/)+/, ''))) return here('src/actions.ts')
      if (id === 'server-only') this.error('A server-only dependency reached the SPA')
    },
    transform(code, id) {
      if (/\.[jt]sx?$/.test(id) && /^\s*['"]use server['"]/.test(code)) {
        this.error('Server action requires an explicit HTTP adapter: ' + id)
      }
    },
    configurePreviewServer(server) {
      // A document outside the pilot should always reach its original Next handler.
      server.middlewares.use((req, res, next) => {
        const path = req.url.split('?')[0]
        if (path === '/') return res.writeHead(302, { Location: '/super-admin' }).end()
        if (/^\/super-admin(?:\/(?:branches|staff))?$/.test(path) ||
            /^\/(?:assets|branding)\//.test(path) || path.startsWith('/api/super-admin/')) return next()
        res.writeHead(302, { Location: backend + req.url }).end()
      })
    },
  }],
  preview: {
    host: '127.0.0.1', port: 5173, strictPort: true, cors: false,
    proxy: {
      '^/api/super-admin/(pilot|branches|staff)(\\?|$)': { target: backend, changeOrigin: true },
      '/branding/': backend,
    },
  },
})
