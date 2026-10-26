# MR-09 application composition preview

Prepared against pinned remote `database-architecture@66acb9100e2d1805c8ce87877590301953c44a6b`; no checkout, merge, commit, or deployment occurred. The remote branch was rechecked at that exact head. `integration-preview.json` inventories all 25 current MR-09 application delta paths and SHA-256 values. The two canonical overlap baselines under `reference/` are exact remote Git blobs; `integration-preview.patch` is the minimal proposed combination against them.

| Overlap | Pinned canonical blob | Change | Conflict assessment |
| --- | --- | --- | --- |
| `app/staff/orders/page.tsx` | `c80d2029d647c1b0df5a6b190d4c72aac4f43996` | Add the production-visible Create Manual Order link beside the existing Job Batches link | One header hunk; existing filters, dashboard and orders table unchanged |
| `lib/sync/b3-route-topics.ts` | `b0ee66418add19460066333b5947e67adf29641b` | Map the Manual create route to the existing branch topic and UUID draft route to branch plus configuration topics | One focused hunk; existing route cases and topic helper remain unchanged |

The other 23 application paths are additions to this pinned canonical tree, not overwrites. Preserve all current MR-09 local UI, action, adapter and route files exactly as inventoried. A comparison to the retained 43-file `final-source-hashes.json` found **exactly nine** later-corrected application files; all other 34 retained source identities still match. Those nine must be taken from the current MR-09 worktree, not the earlier evidence copy:

1. `app/staff/orders/page.tsx`
2. `app/manual-intake/[capabilityId]/exchange/route.ts`
3. `app/manual-intake/[capabilityId]/operations/route.ts`
4. `app/manual-intake/[capabilityId]/page.tsx`
5. `app/staff/orders/create-manual/[submissionId]/page.tsx`
6. `app/staff/orders/create-manual/actions.ts`
7. `app/staff/orders/create-manual/operational-actions.ts`
8. `app/staff/orders/create-manual/page.tsx`
9. `lib/staff/manual-link-server.ts`

The exact current SHA-256 for every application path is in `integration-preview.json`.

Canonical `app/staff/layout.tsx` and `components/b3-broadcast-route.tsx` must be retained. They already enforce Branch Admin scope and the existing MR-05 private listener with protected refresh. Do not copy older versions from the MR-09 base, add a second listener, add polling, or change private topic authorization. The Manual detail route continues to use the original QR/link through its protected server path; route mapping changes only invalidation delivery.

The preview is valid only for the pinned canonical blobs. If either target file or another added path changes on the release branch, stop for a new three-way review and regenerate source hashes. The patch is a review artifact; applying it, building the combined app, and Git integration require separate Human approval. Existing retained TypeScript, ESLint and focused route/browser evidence is reused; no acceptance suite was rerun for this package.
