import { spawn } from 'node:child_process'

export async function runPortalBuilds(portals, args, development) {
  const children = new Set()
  let stopping = false
  const stop = () => {
    stopping = true
    for (const child of children) {
      if (!child.connected) {
        child.kill()
        continue
      }
      child.send('shutdown', (error) => { if (error) child.kill() })
      const timer = setTimeout(() => child.kill(), 3000)
      child.once('exit', () => clearTimeout(timer))
    }
  }
  const run = ({ role }) => new Promise((resolve, reject) => {
    const child = spawn(process.execPath, ['web/build.mjs', ...args, '--portal=' + role], {
      stdio: development ? ['inherit', 'inherit', 'inherit', 'ipc'] : 'inherit',
      windowsHide: true,
    })
    children.add(child)
    child.once('error', reject)
    child.once('exit', (code, signal) => {
      children.delete(child)
      if (!stopping && code !== 0) return reject(Error(role + ' exited with ' + (code ?? signal)))
      resolve()
    })
  })
  process.once('SIGINT', stop)
  process.once('SIGTERM', stop)
  const tasks = development ? portals.map(run) : []
  try {
    if (development) await Promise.all(tasks)
    else for (const portal of portals) {
      if (stopping) break
      await run(portal)
    }
  } finally {
    if (!stopping) stop()
    await Promise.allSettled(tasks)
    process.removeListener('SIGINT', stop)
    process.removeListener('SIGTERM', stop)
  }
}
