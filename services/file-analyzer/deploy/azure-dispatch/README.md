# AFA dispatch: local deployment review package

**Current amendment: one warm General replica, Service Bus autoscaling up to five.**
The accepted v2 archive preserves the previous five-fixed-replica proposal. This
configuration amendment supersedes that proposal only; no runtime code changed.
Actual five-way autoscaling and safe busy-worker scale-in remain UNVERIFIED and
block deployment approval. No hosted resource was changed.

Review-only overlays, not complete Azure resource replacements. No resources were
provisioned or changed. Do not submit the JSON plans as ARM templates or replace a
live app using the partial container template. Human deployment must export current
configuration, merge environment entries by name, preserve secrets/registry/network/
identity/probes, and review the resulting diff. Supply a reviewed candidate image
and the selected managed identity client ID before deployment.

## Azure configuration independently read on 2026-11-07 (Manila)

Resource group: rg-swiftpress-sheila-staging. Environment: cae-swiftpress-sheila-stg,
East Asia, Consumption profile. API configured min 0 / max 1, 0.25 vCPU / 0.5 GiB.
Interactive and General each configured min 1 / max 1, 1 vCPU / 2 GiB. Interactive
uses UserAssigned identity and engine swiftpress-afa-v1. Existing image digest is
recorded in the plan. These are configuration facts, not live replica counts.

Candidate: one General Container App with minReplicas 1 / maxReplicas 5. One
Python process, one document thread and one dedicated heartbeat thread per replica;
each process generates an independent UUID worker identity. Allocation remains
1 vCPU / 2 GiB per replica: minimum 1 vCPU / 2 GiB, maximum 5 vCPU / 10 GiB,
plus API and existing services. A minimum is a desired replica count when the app
runs, not a guarantee of uninterrupted readiness. Both worker apps were observed
stopped in the separate read-only readiness investigation and remain untouched.

Interactive is retained as an inactive rollback app. A Human must quiesce and stop
its old consumer at cutover; leaving it active creates an undocumented sixth worker.
Azure for Students is Enabled, but environment quota inspection returned value: [].
Subscription headroom and successful five-replica allocation remain unverified.

## Messaging and ownership

API: Data Sender scoped to afa-general. General Workers: Data Receiver AND Data
Sender scoped to afa-general, because completion/release publishes a successor.
Keep existing ACR and Supabase permissions separately. Production uses
explicit managed identity. Optional connection strings are secret local emulator /
narrow SAS configuration and must never be committed.

Messages carry version, analysis ID, private event ID, and lane (`general`) only.
All eligible small and heavy documents notify General. The existing General-lane
predicates impose neither the old 10-page nor 10-MiB Interactive cutoff. Candidate
exact claims reject the inactive Interactive lane. Five files within one submission
stay serialized; five independent submissions can use up to five General workers once scaling and readiness permit.
A sixth independent document waits within this same pool, capped at five replicas.

The candidate dispatch and exact-claim boundary rejects uploaded source size above
50,000,000 bytes. Existing upload/validation limits are preserved. The generated
canonical PDF is a separate artifact and is not incorrectly capped at that source
size. Legacy Interactive configuration fields remain only for compatibility with
unchanged historical lane RPC signatures; they do not restrict General documents.

Peek-Lock: no prefetch, one received message per worker, active lock renewal up to
one hour. Malformed events dead-letter. Transient infrastructure/short transaction contention abandons; broker
maximum deliveries remains 20. Known processing siblings and duplicate owners
park durably and settle their old notification without abandonment. Lock loss stops cooperative processing, and PostgreSQL
still controls completion. Dead-lettered, expired or unpublished events recover only
through authorized return / explicit analysis requests. Browser retry is queued-only,
once after 30 seconds, canceled on unmount. No startup scan, scheduled message,
periodic stale recovery, outbox publisher, or database discovery loop exists.

SDK references: [Python queues](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-python-how-to-use-queues),
[async lock renewal](https://learn.microsoft.com/en-us/python/api/azure-servicebus/azure.servicebus.aio.autolockrenewer).

## Human-controlled rollout / rollback after Architecture approval

1. Require full baseline replay and permanent tests. Install the additive migration
   before switching the API/workers. Old code can use unchanged RPCs; new code fails
   closed when the additive RPC is absent. No existing function is replaced.
2. Approve Service Bus entities, queue-scoped identity roles and compute quota.
   Export all three existing templates/revision IDs. Pin the same reviewed image
   digest and engine across API and General workers. Retain original resource safeguards.
3. Quiesce old polling worker revisions before enabling event consumers. Single
   revision mode is retained; independently verify no legacy polling consumer
   overlaps the event pool during cutover. Target one to five General replicas.
4. Independently verify one healthy minimum after idle convergence, then five ready
   General identities under eligible independent demand, lane commands, connectivity,
   SIGTERM behavior, database leases and five-submission end-to-end execution. Inspect
   receiver-unavailable, claim-unavailable, heartbeat-loss and completion logs plus
   broker dead-letter counts. Startup rejects missing bus configuration. API health
   is not a worker readiness signal. Preserve existing app health settings.
5. Rollback restores saved prior images/templates/commands/replica counts. Existing
   polling RPCs remain usable. Leave private dispatch schema inert; do not edit
   migrations, reset results or bypass leases. Engine/threshold changes for pending
   dispatch records fail closed; reviewed draining/reconciliation is required.

The unchanged local compose file is a fixed-five capacity fixture, not a KEDA test.
It runs five General workers and no Interactive worker. It needs a separately supplied local broker/emulator
and isolated Supabase endpoint. It creates neither dependency. Local five-process
engine tests use instrumented broker/database doubles; focused SQL tests use real
local PostgreSQL. No live Azure acceptance is claimed.

## Autoscaling configuration and deployment gates

The review-only overlay targets Microsoft.App/containerApps API 2025-07-01.
General template.scale contains one custom azure-servicebus rule: queueName
afa-general, namespace REPLACE_WITH_APPROVED_NAMESPACE (bare namespace, not an
FQDN), messageCount "1", pollingInterval 30 and cooldownPeriod 300. No SQL scaler,
custom scaling loop, scheduled message or database discovery is added. KEDA's
Service Bus metric evaluation is approved and is distinct from Supabase polling.

custom.identity must resolve to the full resource ID of an approved user-assigned
identity already attached to General. It is not the client ID. Match it to the
identity selected by the existing SWIFTPRESS_AFA_BUS_IDENTITY_CLIENT_ID environment
entry, preserving all current references and secret configuration. The actual
identity/namespace placeholders must be reconciled at a later approved deployment.
No secret auth block, connection string, key or broad Data Owner grant is added.

KEDA reads queue runtime ActiveMessageCount, rather than PostgreSQL processing
rows. messageCount is a target average metric per replica, not an instruction to
immediately start one replica for each request. Existing F1 publishes only eligible
submission heads; parked siblings are intentionally absent from broker demand.
A burst may finish before evaluation/startup, so five requested files do not prove
five simultaneous ready/processing replicas. Locked-message inclusion, freshness
and the exact managed KEDA version must be measured on the target environment.
If locked work is excluded, five submitted files with one locked could expose
metric 4 and target four, not five; if included, metric 5 can target five while
sufficient demand persists. These are conditional models, not measured Azure facts.

The documented 300-second HPA scale-down stabilization is distinct from the KEDA
cooldownPeriod (which concerns scale-to-zero). minReplicas 1 prevents intentional
scale-to-zero when running. Neither setting pins a busy replica or guarantees a
five-minute shutdown deadline. Preserve the original 120-second termination grace,
now explicitly at template.terminationGracePeriodSeconds, and existing SIGTERM,
cooperative checkpoints, database release, broker renewal and lease protections.
No per-replica busy veto or new drain protocol is introduced.

A global queue count cannot identify which replica is busy. Even if locked messages
remain counted, a lower desired count can remove a busy worker rather than an idle
one. On cooperative stop the original worker releases authoritative ownership and
publishes eligible work before settlement. Forced termination or publication loss
retains the accepted exact request/return recovery path; database ownership prevents
duplicate completion but does not prove uninterrupted progress. Worst checkpoint,
network and cleanup latency within the grace period is not established for all
50 MB documents. Do not approve busy-worker scale-in from this local plan.

The inspected upstream scaler uses runtime-property reads. Receiver's documented
role includes Microsoft.ServiceBus/*/queues/read and receive/action; worker Sender
also provides send/action. Actual metric authorization is UNVERIFIED: no namespace
exists and the previously inspected shared identity showed AcrPull only. Successful
receiving alone is not a scaler authorization test. KEDA's documented Manage
requirement for SAS is not permission to grant namespace-wide Entra Data Owner.
If queue-scoped managed-identity runtime reads fail, stop, capture the exact denied
operation and submit the minimum additional role scope for separate approval.

Required live gates: observe queue metric with ready/locked/completed/abandoned
messages; one-to-five ready replicas and unique identities; mixed submissions;
long documents while backlog falls and during scale-in; SIGTERM/release versus
forced kill; lock renewal/settlement; replacement exact ownership; return recovery;
and convergence to one healthy idle replica. All are UNVERIFIED without separately
approved Azure infrastructure. If these cannot establish safe scaling, stop for
Architecture; do not change runtime algorithms or dispatch contracts.

References:
- [Container Apps scaling](https://learn.microsoft.com/en-us/azure/container-apps/scale-app)
- [API 2025-07-01 schema](https://learn.microsoft.com/en-us/azure/templates/microsoft.app/2025-07-01/containerapps)
- [Managed identity for scale rules](https://learn.microsoft.com/en-us/azure/container-apps/managed-identity#use-managed-identity-for-scale-rules)
- [KEDA Service Bus](https://keda.sh/docs/2.20/scalers/azure-service-bus/)
- [Upstream metric implementation, not the verified Azure version](https://github.com/kedacore/keda/blob/v2.18.0/pkg/scalers/azure_servicebus_scaler.go)
- [Service Bus counters](https://learn.microsoft.com/en-us/azure/service-bus-messaging/message-counters)
- [Receiver/Sender role operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/integration#azure-service-bus-data-receiver)
- [Shutdown lifecycle](https://learn.microsoft.com/en-us/azure/container-apps/application-lifecycle-management#shutdown)

## Cost planning: one warm worker plus bursts

East Asia Consumption retail rates inspected 2026-11-07 (USD): active CPU
$0.000024/vCPU-second; idle CPU $0.000003; active/idle memory $0.000003/GiB-second.
One 1-vCPU/2-GiB replica is $0.0324/hour if it qualifies for idle billing, or
$0.108/hour active. When a revision scales above its configured minimum, ALL its replicas are billed
active, even while they wait. AMQP/network activity can disqualify minimum-replica idle
rates. Do not assume all idle-looking workers receive reduced billing.

| 730-hour compute-only example | Gross USD |
| --- | ---: |
| One warm worker, always qualifying idle | 23.65 |
| One worker, always active | 78.84 |
| Two replicas throughout (above minimum, all active billing) | 157.68 |
| Three replicas throughout (all active billing) | 236.52 |
| Four replicas throughout (all active billing) | 315.36 |
| Five, all active throughout | 394.20 |

Autoscaling cost is $0.0324 per qualifying-idle single-replica hour, $0.108
per active single-replica hour, and N * $0.108 per hour with N >= 2 replicas.
Include startup, stabilization and draining time; the minimum replica is also
billed active while the revision is above its minimum.
Four extra replicas retained for an illustrative five minutes add $0.036;
five minutes is not a promised scale-down or billing duration. The superseded
fixed-five plan cost $118.26 for five qualifying-idle minimum replicas, or
$394.20 all active. Autoscaling reduces the warm baseline; sustained extra
replicas do not receive the same idle assumptions as a fixed-five minimum.

These examples precede shared monthly free grants (180,000 vCPU-seconds and
360,000 GiB-seconds, if available), Service Bus, API/validator, requests, ACR,
logs, storage, network, applicable fees, tax and credit rules. The earlier
readiness snapshot reported $100 current credit, $40.46 pending eligible
charges, and $59.54 estimated balance; it is not a new balance query or budget.
Azure for Students' $100 offer is annual, not monthly. Service Bus remains
unprovisioned; tier/operations/connection costs need separate approval. Quota
headroom and financial feasibility remain UNVERIFIED.

Sources: [Retail rates](https://prices.azure.com/api/retail/prices?%24filter=serviceName%20eq%20%27Azure%20Container%20Apps%27%20and%20armRegionName%20eq%20%27eastasia%27),
[billing](https://learn.microsoft.com/en-us/azure/container-apps/billing),
[Students offer](https://azure.microsoft.com/en-us/free/students/).

## Submission continuation correction (local review only)

Admission retains an event record for every requested analysis, but publishes only
its eligible submission head. The private selector derives read-only General
eligibility from the hash-guarded original Registered/Guest functions, including
Manual adapters, and limits every read to the affected submission. Original claim
functions and their submission serialization remain unchanged.

A claimed event records private worker/attempt provenance. After original completed
or verified released ownership, the worker asks the new service-only exact-event
continuation RPC for one eligible head and publishes it before settling the old
message. Terminal redelivery can repeat this operation safely. Concurrent callbacks
reuse one durable event identity; exact claiming prevents duplicate ownership.
Known blocked notifications are durably parked and settled, so healthy predecessor
runtime cannot consume siblings' 20-delivery budget. Failed, expired, canceled or
exhausted submissions do not advance. Stale processing is recovered only by the
existing exact request/return path, never by this completion callback.

Interrupted continuation publication leaves durable state; predecessor redelivery
may retry publication, and authorized request/return recovery remains available.
No new unattended crash guarantee, scanner, scheduler or capacity change is added.
The Manual workspace now increments a request cycle on each successful explicit
Proceed; its existing hook gives the new cycle its own one-shot 30-second check.
