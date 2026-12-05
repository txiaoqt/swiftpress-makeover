import { readFileSync, existsSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { createRequire } from 'node:module'
import ts from 'typescript'
const require = createRequire(import.meta.url)
// Real pure presentation dependencies; never import a server/client or action.
export function loadPresentation(path) {
 const cache = new Map()
 function load(file) {
  file=resolve(file);if(cache.has(file))return cache.get(file).exports
  if (!/[/\\](?:components|lib)[/\\]/.test(file)) throw Error('Not a presentation module')
  const mod={exports:{}};cache.set(file,mod)
  const code=ts.transpileModule(readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
  new Function('module','exports','require',code)(mod,mod.exports,name=>{
   if(['react','react/jsx-runtime','react-dom'].includes(name))return require(name)
   if(!name.startsWith('.'))throw Error('Unexpected presentation dependency '+name)
   const target=resolve(dirname(file),name),found=['.ts','.tsx'].map(s=>target+s).find(existsSync)
   if(!found)throw Error('Missing presentation dependency '+name)
   return load(found)
  });return mod.exports
 }
 return load(path)
}
