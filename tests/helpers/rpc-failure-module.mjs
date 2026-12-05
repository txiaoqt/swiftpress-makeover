import { readFileSync } from 'node:fs'
import ts from 'typescript'

// Keep data-URL test modules linked to the actual diagnostic implementation.
const source = readFileSync(new URL('../../lib/backend/rpc-failure.ts', import.meta.url), 'utf8')
const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText
const diagnosticUrl = 'data:text/javascript;base64,' + Buffer.from(code).toString('base64')
export const withRpcFailureImport = source => source.replaceAll("'../backend/rpc-failure'", JSON.stringify(diagnosticUrl))
