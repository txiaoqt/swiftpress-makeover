// Only share concurrent lookups. Never retain a successful role check for a later navigation.
export function cache(fn) {
  const pending = new Map()
  return (...args) => {
    const key = JSON.stringify(args)
    if (pending.has(key)) return pending.get(key)
    const result = fn(...args)
    if (result instanceof Promise) {
      pending.set(key, result)
      const clear = () => pending.delete(key)
      result.then(clear, clear)
    }
    return result
  }
}
export const randomUUID = () => crypto.randomUUID()
export const connection = async () => {}
