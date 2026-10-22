const attempt = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/

/** Namespace validation only. Authority must come from an exact DB manifest
 * or protected file RPC backed by the immutable writer-to-file mapping. */
export function matchesDraftObject(path: unknown, legacy: string, evidenceId?: unknown): path is string {
  if (typeof path !== 'string') return false
  if (path === legacy) return true
  const preview = legacy.startsWith('validation-previews/') && legacy.endsWith('.pdf')
  const prefix = `${preview ? legacy.slice(0, -4) : legacy}/`
  if (!path.startsWith(prefix)) return false
  const suffix = path.slice(prefix.length)
  const id = preview && suffix.endsWith('.pdf') ? suffix.slice(0, -4) : suffix
  return attempt.test(id) && (!preview || suffix.endsWith('.pdf')) && (evidenceId === undefined || evidenceId === id)
}
