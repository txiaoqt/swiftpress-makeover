import test from 'node:test'
import assert from 'node:assert/strict'
import { prepareDraftComponents } from './draft-components.mjs'

test('draft waits for new controls without replacing mounted controls or loading unused modules', async () => {
  const upload = () => null
  const components = new Map([['upload#Panel', upload]])
  let resolve, calls = 0
  const module = new Promise(done => { resolve = done })
  const clients = { print: () => { calls++; return module }, unused: () => assert.fail() }
  const tree = ['component', 'upload#Panel', null, ['object', ['children', ['list',
    ['html', 'div', null, ['object', ['children', ['component', 'print#Preferences']]]],
    ['component', 'print#Total'], ['component', 'print#Total'],
    ['list', 'component', 'unused#Data'],
  ]]]]
  let ready = false
  const loading = prepareDraftComponents(tree, clients, components).then(() => { ready = true })
  await Promise.resolve()
  assert.equal(ready, false)
  assert.equal(calls, 1)
  const controls = { Preferences: () => null, Total: () => null }
  resolve(controls)
  await loading
  assert.equal(components.get('upload#Panel'), upload)
  assert.equal(components.get('print#Preferences'), controls.Preferences)
  assert.equal(components.get('print#Total'), controls.Total)
  await prepareDraftComponents(tree, clients, components)
  assert.equal(calls, 1)
})

test('a failed draft chunk import can be retried', async () => {
  const registry = new Map()
  const tree = ['component', 'upload#Panel']
  await assert.rejects(prepareDraftComponents(tree, { upload: async () => { throw Error('offline') } }, registry), /offline/)
  assert.equal(registry.size, 0)
  const Panel = () => null
  await prepareDraftComponents(tree, { upload: async () => ({ Panel }) }, registry)
  assert.equal(registry.get('upload#Panel'), Panel)
})
