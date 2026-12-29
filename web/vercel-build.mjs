import { execFileSync } from 'node:child_process'
import { cpSync, mkdirSync, writeFileSync, existsSync } from 'node:fs'
import { vercelConfig } from './vercel-config.mjs'

const config = vercelConfig(process.env)
const role = process.env.SWIFTPRESS_PORTAL
const output = '.vercel/output'
if (existsSync(output + '/static')) {
  throw Error('Use a fresh .vercel/output/static directory to avoid mixing portal assets')
}
execFileSync(process.execPath, ['web/build.mjs', '--hosted', '--portal=' + role], { stdio: 'inherit' })
mkdirSync(output, { recursive: true })
cpSync('web/dist/' + role, output + '/static', { recursive: true })
writeFileSync(output + '/config.json', JSON.stringify(config, null, 2) + '\n')
