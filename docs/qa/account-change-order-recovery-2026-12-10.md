# Order interruption from false account changes — December 10, 2026

## Confirmed cause and correction

`SessionChangeBoundary` previously established an empty initial browser session as
an account identity. A later first authenticated session then hid the order and
sent the customer through `/auth/session`, whose customer destination is branch
selection. An outstanding foreground session read could also override a newer
same-account authentication event. Both sequences were reproduced with synthetic
events against the original component; they do not establish the exact sequence
in the reported customer's browser, which had no client event trace.

The boundary now establishes its initial identity only from a nonempty session.
It distinguishes explicit `SIGNED_OUT` from an empty initialization event and
invalidates foreground reads after a newer authentication event, route change or
component disposal. An empty foreground read checks the current user outside the
authentication callback before redirecting; temporary verification errors retain
the active order and allow another foreground check. Same-account observations do
not update React state, unmount children, or navigate.

Actual account changes and explicit logout still hide the previous account tree
and defer navigation outside the authentication callback. Server authorization,
role destinations, Guest routes, shared-browser account behavior, account-wide
logout cancellation, branch cookies and draft/payment lifecycle are unchanged.
There is no new polling, migration, provider setting or retention change.

## Verification

- All 1,875 unit tests across 165 test files passed. The guarded disposable
  database integration was excluded by the existing unit-only runner; this
  package changes no database contract.
- TypeScript, focused ESLint and `git diff --check` passed.
- Production webpack build passed with the repository's offline CI environment
  and font fixture. The first unconfigured local build stopped on missing public
  Supabase variables during page generation, after successful compilation and
  TypeScript; no production credentials or configuration were changed.
- 22 focused session-boundary and server role-destination assertions passed.
  Coverage includes initially empty sessions, cookie-only SSR sign-in, stale null
  and different-account reads, delayed user verification, provider errors,
  confirmed session loss, real account changes, logout, route changes and disposal.
- Isolated Chromium with the actual React component retained the original order
  child through initial recovery, delayed reads, a verification failure and
  same-account recovery: one mount, zero unmounts, unsaved preferences intact.
  Authentication responses were synthetic; no live customer was signed out or
  had an order altered.
- Ignored reproduction/browser evidence is under
  `qa-local-evidence/account-change-investigation-20261210/`.

The original account guard and protected server routes remain separate layers:
this client boundary grants no data access. A genuine loss of authentication still
requires login; the correction does not keep an invalid session signed in.

The Human authorized production deployment on December 10 after local
verification. Release review confirmed that `system-reliability-correction`
starts from deployed `b9e8f5b3a545ddaf766bf9d18d3d6964bf5ecd60`, with no migration,
dependency or hosted configuration change. Hosted acceptance must additionally
verify the exact merged commit is READY on the production alias and run public
route and unauthenticated access checks. These release checks do not simulate a
real customer's authenticated ordering session.
