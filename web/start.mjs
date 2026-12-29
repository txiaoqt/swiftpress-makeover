import { portals } from './portals.mjs'

const selected = Deno.args[0]
if (selected && !portals.some(({ role }) => role === selected)) throw Error('Unknown SwiftPress portal')
for (const { role } of portals) {
  if (!selected || role === selected) await import('../.edge/server-' + role + '.mjs')
}
