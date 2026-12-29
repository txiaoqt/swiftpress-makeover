// Public branding must never trigger a provider lookup during a build.
export function requireRequest() {
  if (typeof document === 'undefined') throw Error('Missing browser document')
}
