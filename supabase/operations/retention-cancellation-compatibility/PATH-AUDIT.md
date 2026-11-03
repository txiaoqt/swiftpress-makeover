# Path-only Storage removal audit

Scope: production TS/TSX/Python callers, SQL cancellation/removal contracts, CP03A and Package 1 retention; captured legacy clients tested against final contracts.

| Entry point | Final authority / reachability |
|---|---|
| Registered active-order cancellation helper | Durable exit RPC + safe metadata-only service wrapper; no Storage import/call, no old finalizer fallback |
| Draft cancel server action, both feature flags | Flag-on durable exit only; flag-off corrected helper; actual action exercised in tests |
| Registered logout cancellation | Existing parent-locked CP03A abandon; no Storage removal |
| Registered/Guest customer file removal | Strict path-free logical protocol; old prepared paths cannot reach remove/finalize; unresolved-write exclusion remains |
| Registered browser upload reconciliation | No path-only fallback in either lifecycle mode; absent/unknown registration stays unresolved, existing authoritative registration still succeeds |
| Guest abandoned-resource helper | No clients/claims/Storage; bounded inert response regardless flags |
| Analyzer canceled-submission finalization | Existing RPC identity, strict metadata-only protocol; path-bearing/ambiguous responses rejected, no replay |
| Legacy Guest abandoned/customer-removal claim SQL | Zero dispatch rows, original service authorization/bounds retained |
| Legacy Guest unregistered staged claim | Validates ownership/slot/namespace; no claimed path response or catalog-based adoption; unknown means pending |
| Legacy customer removal finalize | Retains canceled record/pointers even for catalog 404; no unqualified metadata erasure |
| Package 1 CP03A server coordinator legacy Storage port | Original code/hash preserved; verificationAvailable is hard false before legacy claim/dispatch, independent of flags; tests assert this |
| Generic abandoned-draft pure executor | Port interface and tests retained; no production caller exposing legacy dispatch |
| Trusted retention exact-version provider | Unchanged; requires object identity and versionId with independent qualification; controls remain OFF |

A catalog 404 is not proof that a historical signed capability cannot recreate a path. Canceled records, preview paths, Storage identities/generations, deadlines, writer admissions and capability evidence therefore remain available. Neither accepted cancellation nor logical_removed means physical deletion. Both protocol versions explicitly avoid returning new physical deletion authority; protocol-2's exact response is also safe for captured old clients. No feature flag can restore a claimed-path response from these corrected contracts.

All four original Test 263 failures and subsequent independent CP03A retirement/fence failures are documented with retained raw evidence in HANDOFF.md. Exact source manifests and metadata guards are authoritative; intermediate generator scripts/prototypes are evidence only, not an installation workflow.
