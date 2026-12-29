import { spawn } from 'node:child_process'
import { createServer } from 'vite'
import react from '@vitejs/plugin-react'
import { resolve } from 'node:path'

export async function develop(config, api, portal) {
  const host = 'localhost'
  const port = portal.dev
  const patterns = api.map(([path]) => new RegExp('^' + path.replace(/:\w+/g, '[^/]+') + '/?$'))
  const vite = await createServer({
    ...config,
    plugins: [...config.plugins, react({ include: /\.[jt]sx$/ })],
    optimizeDeps: {
      noDiscovery: true,
      include: [
        'react',
        'react/jsx-runtime',
        'react/jsx-dev-runtime',
        'react-dom',
        'react-dom/client',
        'react-router-dom',
        '@tanstack/react-query',
        '@supabase/ssr',
        '@supabase/supabase-js',
        'qrcode',
        'html5-qrcode',
      ],
    },
    server: {
      host,
      port,
      strictPort: true,
      cors: false,
      fs: {
        allow: ['web', 'app', 'components', 'lib', 'public', 'node_modules'].map((dir) => resolve(dir)),
        deny: [
          '.env',
          '.env.*',
          '*.{crt,pem,key}',
          '**/.git/**',
          '**/.edge/**',
          '**/web/edge/**',
          '**/web/build.mjs',
          '**/web/dev.mjs',
          '**/web/start.mjs',
          '**/web/run-portals.mjs',
          '**/qa-local-evidence/**',
        ],
      },
      proxy: {
        '^/': {
          target: 'http://127.0.0.1:' + portal.worker,
          bypass(req) {
            const path = req.url.split('?')[0]
            if (req.method === 'POST' || patterns.some((re) => re.test(path))) return
            return req.url
          },
        },
      },
    },
  })
  const exe = process.platform === 'win32' ? 'deno.exe' : 'deno'
  const worker = spawn(resolve('node_modules/deno', exe), [
    'run',
    '--no-config',
    '--no-lock',
    '--env-file=.env.local',
    '--allow-env',
    '--allow-net',
    '.edge/dev-' + portal.role + '.mjs',
  ], { stdio: 'inherit', windowsHide: true })
  const close = () => {
    worker.kill()
    void vite.close()
    if (process.connected) process.disconnect()
  }
  process.once('exit', () => worker.kill())
  worker.once('exit', (code) => {
    process.exitCode = code ?? 0
    void vite.close()
    if (process.connected) process.disconnect()
  })
  process.on('message', (message) => { if (message === 'shutdown') close() })
  process.once('SIGINT', close)
  process.once('SIGTERM', close)
  try {
    await vite.listen()
    console.log(portal.role)
    vite.printUrls()
  } catch (e) {
    close()
    throw e
  }
}
