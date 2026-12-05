# Hosted configuration verification

Read-only check on December 5, 2026, approximately 05:00-05:05 UTC. No deployments, migrations, settings, payments or broker messages were changed. Access was confirmed through connected Vercel/Supabase tools and the authenticated Azure CLI.

| Area | Verified result |
| --- | --- |
| Vercel live deployment | READY, production target, commit `c1fdda16ec88cd0ec6b87903fa76852f5131545e`; project/alias named swiftpress-staging |
| Local corrections hosted | No: live application is the baseline and none of the twelve correction migrations is applied |
| Site and database URL | Production site points to https://swiftpress-staging.vercel.app; configured database URL matches the healthy SwiftPress project ybsxpfqkniikufbxotup |
| Production managed writer flags | Lifecycle, write tracking and exclusive writer all true; Azure Validator exclusive writer true |
| Preview configuration | Production-only site URL, manual link key, upload origin and managed writer flags absent from generic Preview; PayMongo settings also production-only. Full-feature parity is not established. Do not blindly copy production secrets to Preview. |
| Supabase health/schema | ACTIVE_HEALTHY; health issues tool returned none; 322 applied migrations through 20261201203000; 43 public application tables |
| Private storage | order-files remains private; file limit 52,428,800 bytes (50 MiB) |
| API SQL timeouts | anon 3 seconds; authenticated 8 seconds; authenticator statement/lock timeout 8 seconds |
| Database direct exposure | All 23 public tables without RLS have no direct SELECT/INSERT/UPDATE/DELETE privileges for anon or authenticated; no permission expansion made |
| Azure service database binding | All five Container Apps point to the same SwiftPress Supabase URL; expected secret references resolve to defined secret names |
| API/Validator scale | Both min 0, max 1; each was ScaledToZero before HTTP checks. This is an observed cold-start risk, not proof of every earlier incident. |
| API/Validator live HTTP | Both /healthz returned 200; first sampled requests approximately 7.1 and 8.0 seconds respectively |
| New readiness contracts | Both /readyz returned 404: local readiness changes are not deployed; liveness does not prove dependency readiness |
| Production upload CORS | OPTIONS returned 200 with exact production origin and PUT allowed; configured allowlist contains three named production/branch aliases, not arbitrary preview origins |
| Active broker worker | ca-swiftpress-afa-gen-wp-stg running and ready, zero recorded replica restarts; min 1/max 5. Older interactive/general worker apps are stopped; they were not restarted. |
| Broker queue | Active, zero active messages, one dead-letter message, max delivery 20, lock 60 seconds; no message received, replayed or deleted |
| Public application response | Connected Vercel fetch of /login returned 200 |

## Limits and remaining checks

Sensitive Vercel environment values are intentionally withheld by the platform, including through individual variable reads. Their presence/targets were verified, but actual Vercel-to-Azure shared-secret equality, secret format and current credential validity were not independently verified. Azure secret references matching names is not proof of matching secret bytes. Project settings also do not establish the exact immutable environment of an existing deployment.

Supabase hosted Auth redirect/session settings were not freshly returned by the available connected tools. No live authentication/write journey, PayMongo transaction, dependency-ready acceptance, load test or physical-device test is claimed here. New local corrections remain subject to the separate application-first/database-second release process.

Ignored sanitized Vercel metadata and HTTP evidence: qa-local-evidence/system-reliability-correction/hosted-vercel-verification.json and hosted-http-checks.json. Raw Azure configuration remains private and untracked. This report closes the read-only configuration inspection, not all hosted release acceptance.
