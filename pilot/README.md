# SwiftPress Super Admin pilot

This is a local Vite build with a React Router shell. The three pilot routes are
`/super-admin`, `/super-admin/branches` and `/super-admin/staff`. Other pages
open on Next.js. Both apps use the same development account and database.

## Run locally

1. Install the root dependencies with `npm ci`. Use the existing development
   environment. The Vite build reads only the public Supabase URL and publishable key.
2. Run `npm run dev -- -H 127.0.0.1 -p 3000` in the project root.
3. In another terminal run `npm run pilot`. This builds the SPA and serves the
   output using the Vite preview server on port 5173. For later source changes,
   rerun `npm run pilot:build` and reload the browser.
4. [Sign in on Next.js](http://127.0.0.1:3000/login) as a development Super Admin.
   Open [the pilot](http://127.0.0.1:5173/super-admin) in the same browser profile.
   Use the same IP for both ports because cookies are host scoped.

To return to the reference app open [Next.js](http://127.0.0.1:3000/super-admin).
Stopping the Vite preview leaves the original app available. Signing out in
either app ends the shared session. Use test fixtures for writes. The pilot
calls real protected operations and can send staff invitations.

## Boundaries

- The Vite build uses the existing dashboard, directory workspaces, sidebar,
  dialogs, notifications, broadcast handling, session boundary and Tailwind CSS.
  Build aliases adapt Next-specific navigation and selected server actions.
- The pilot API is development-only. The preview forwards local requests to
  Next.js. The API verifies the current Super Admin, checks the requesting
  profile for scoped operations and restricts writes to the local preview origin.
  Browser code cannot select arbitrary server functions.
- Private data lives in memory. Directory and dashboard queries use a five-second
  freshness window and 30 seconds of inactive retention. Successful writes and
  uncertain directory outcomes trigger revalidation. Notifications load separately.
- Verify with `npm run pilot:build`, `npx tsc --noEmit` and
  `node --test pilot/route.test.mjs app/staff/reports/selective-report.test.mjs`.
  Also test the browser at desktop and phone widths. Confirm filter history,
  navigation, refresh, redirects, sign-out and denied accounts.
- This local pilot is not a production deployment. Before extending routing,
  use disposable fixtures for successful writes and reconciliation cases,
  compare cold production builds and review access and visual parity.
