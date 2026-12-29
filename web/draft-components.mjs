// Resolve the controls introduced by a new upload state before publishing the
// packed view. A first render of React.lazy would hide the whole draft under
// the route's Suspense fallback and collapse its scroll area.
export async function prepareDraftComponents(tree, clients, components) {
  const imports = new Map()
  const pending = new Map()
  function visit(value) {
    if (!Array.isArray(value)) return
    const [kind, id, args, props] = value
    if (kind === 'component' && !components.has(id) && !pending.has(id)) {
      const [file, name] = id.split('#')
      if (!imports.has(file)) imports.set(file, clients[file]())
      pending.set(id, imports.get(file).then(module => module[name]))
    }
    if (kind === 'html' || kind === 'component') visit(props)
    if (kind === 'action') visit(args)
    if (kind === 'list') for (let i = 1; i < value.length; i++) visit(value[i])
    if (kind === 'object') for (let i = 1; i < value.length; i++) visit(value[i][1])
  }
  visit(tree)
  await Promise.all(Array.from(pending, async ([id, result]) => {
    const control = await result
    if (!control) throw Error('Unknown draft control')
    if (!components.has(id)) components.set(id, control)
  }))
}
