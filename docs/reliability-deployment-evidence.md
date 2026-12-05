# Reliability correction deployment evidence

December 5, 2026. The Human instructed review and, if passed, preparation and deployment. The controlled execution review passed, followed by application-first deployment. This is not an independent architectural review or exhaustive production acceptance claim.

## Released artifacts

| Component | Artifact |
| --- | --- |
| Correction source | e1b61d0cc8fe9435bc58e5d870d0ef491254f2d5 |
| Readiness follow-up | 150e28fdc51faa420f18edceefe4b3ad9e0dd062 |
| Initial promoted Vercel deployment | dpl_7gQ5XdF4efY19z5Tr5FnfQNGaH9a |
| Public alias | https://swiftpress-staging.vercel.app |
| Canonical source integration | [PR 35](https://github.com/OVnicole/swiftpress/pull/35), correction branch into database-architecture; GitHub records its final merge and build references |
| Analyzer API / General worker digest | sha256:67f5a964f82c991df230b3653ae58e40458b7de629c7f4542bea9d30a8248976 |
| Validator digest | sha256:246b033dadc916864d29daa4a49c2a8bc954c9e311d41788f167d2d0db61dda9 |
| Active General worker revision | ca-swiftpress-afa-gen-wp-stg--0000006 |
| Database | SwiftPress ybsxpfqkniikufbxotup; 334 applied migrations, 43 public application tables, 608 public functions |

All twelve system_reliability additive files were applied by the official CLI under their original repository versions. Dry run before release listed exactly those twelve; afterward it lists none. No seed, role-file or vault updates were requested. Existing migration guards matched the live predecessors, and each migration's protected metadata/authority assertions completed. The preflight raw-text mismatch was CRLF/search-path representation and required no guard weakening. A separate catalog export attempt initially used an invalid CLI selector; the corrected post-migration export succeeded. No pre-export success is claimed.

## Verification

Local evidence remains in the review ledger: 1683 Node cases, 432 populated database assertions, 352 fresh-lineage assertions, 81 concurrent browser loads and eight local cash/counter-GCash confirmations. The final Analyzer default inventory passed 577 cases, with ten prior separately qualified opt-in scenarios unchanged by this readiness-only follow-up. The final readiness exact-image checks passed four Analyzer and three Validator cases.

The staged production build returned login HTTP 200 against the existing database before promotion. It used production settings and an isolated committed-source archive, excluding credentials and ignored local evidence. A live readiness check then found F43: the Analyzer probe used receive/peek authority and a retired Interactive queue, despite General-only dispatch. The follow-up opens only the active General sender link without sending a message, receiving a message or granting new permissions. After redeployment both authenticated readyz checks return 200.

Live read-only role-context checks passed eleven protected RPC calls across three active Branch Admin branches, Super Admin inventory and one Registered Customer context. Branch IDs matched current authority. These are database role/JWT checks, not a claim of browser sign-in as those people. New Manual state access is denied to anon/authenticated and allowed to service_role. Inventory aggregation retains invoker authority; dashboard insights retain their dedicated owner and fixed search path. The explicit queue WITH CHECK remains unchanged.

Seven public/unauthenticated route checks passed: root/login load, while auth/session, staff, super-admin, dashboard and orders redirect to login without an unexpected error page. The deployed worker is ready with zero observed replica restarts. The new website deployment's checked error/fatal log window returned no matching entries. No ongoing scheduled monitoring is implied.

Pre/post Azure comparison confirmed identical configuration, identities and templates except reviewed images/revision metadata across all five apps. Credentials, CORS, commands, probes and scale remain unchanged. The legacy Interactive/General apps remain stopped. Broker counters show zero active messages and the same one dead-letter message; no message was consumed, replayed or deleted by QA. PayMongo was not disabled or reconfigured and no real payment was charged. No production synthetic customer/order was created.

## Remaining acceptance and rollback

Hosted browser multi-device/account journeys, real upload-to-broker completion, representative load, physical-device/native events, provider outages and live PayMongo/payment acceptance remain distinct from these technical smoke checks. Sensitive Vercel values are withheld, so exact secret equality is not claimed; existing settings were retained and Azure dependency readiness passed. Generic Preview lacks some production entries; no production secret was copied there. API/Validator min-zero cold-start cost policy remains unchanged.

The prior Vercel baseline dpl_613vWjiWqW9LSRig3QEshv4xEPcb and pre-release Azure configuration/images are retained for rollback. Stop further rollout on a regression and restore compatible immutable application/service artifacts as appropriate. Do not blindly roll back database definitions or business state after live writes; use preserved baseline definitions and a guarded reviewed correction. No backup restoration or business-data rollback was performed.

Ignored release evidence is under qa-local-evidence/system-reliability-correction: build/push logs, pre/post Azure metadata, preservation comparison, migration dry runs/push, post-catalog export, readiness/routes, worker health and broker counters. Raw configuration remains private and untracked. Final canonical merge/deployment references belong to PR 35 and the closure response.
