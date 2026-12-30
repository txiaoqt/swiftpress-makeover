/** A selection is memory-only and belongs to exactly one service submission. */
export function createEarlyUpload() {
  let current = null
  let receiver
  const listeners = new Set()
  const publish = value => {
    current = value
    for (const listener of listeners) listener()
  }
  const clear = () => {
    receiver = undefined
    if (current) publish(null)
  }
  function deliver() {
    if (!receiver || !current?.file) return
    const { file } = current
    const send = receiver
    clear()
    send(file)
  }
  return {
    get: () => current,
    subscribe(listener) {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    begin(owner, branch, service) {
      clear()
      if (!owner || !branch || !service) return
      publish({ owner, branch, service, path: '/order/new', token: crypto.randomUUID(), file: null })
    },
    bind(token, path) {
      if (!current || current.token !== token || current.path !== '/order/new') return false
      publish({ ...current, path })
      return true
    },
    opening(token) {
      if (current?.token === token) publish({ ...current, choosing: true })
    },
    select(token, file) {
      if (!current || current.token !== token) return
      if (!file && receiver) return clear()
      publish({ ...current, file, choosing: false })
      deliver()
    },
    receive(owner, context, ready, send) {
      if (!current) return
      if (current.path !== '/order/draft/' + context.submission_id ||
          current.owner !== owner || current.branch !== context.branch_id ||
          current.service !== context.service_code || context.files.length ||
          context.pending_removals.length || !context.can_upload_more) {
        clear()
        return
      }
      if (!current.file && !current.choosing) return clear()
      if (!ready) return
      receiver = send
      deliver()
      return () => { if (receiver === send) receiver = undefined }
    },
    clear,
  }
}

export const earlyUpload = createEarlyUpload()
