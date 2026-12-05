// Bound provider transport, including response-body reads. This sends one request;
// a timeout never proves that a write rolled back and never authorizes a replay.
export function providerDeadlineMs(input: RequestInfo | URL): number {
  const url = new URL(typeof input === 'string' ? input : input instanceof URL ? input.href : input.url)
  return url.pathname.startsWith('/storage/v1/') ? 120_000 : 15_000
}

export function boundedProviderFetch(transport: typeof fetch = fetch): typeof fetch {
  return (input, init) => {
    const caller = init?.signal ?? (typeof Request !== 'undefined' && input instanceof Request ? input.signal : undefined)
    const deadline = AbortSignal.timeout(providerDeadlineMs(input))
    const signal = caller ? AbortSignal.any([caller, deadline]) : deadline
    return transport(input, { ...init, signal })
  }
}
