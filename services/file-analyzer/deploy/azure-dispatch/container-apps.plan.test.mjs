import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const plan = JSON.parse(readFileSync(new URL('./container-apps.plan.json', import.meta.url), 'utf8'))
const general = plan.applicationPatches.find(p => p.name === 'ca-swiftpress-afa-gen-stg')
const api = plan.applicationPatches.find(p => p.name === 'ca-swiftpress-afa-api-stg')
const scale = general.template.scale
const rule = scale.rules[0].custom

test('overlay remains review-only with the unchanged engine and image placeholders', () => {
  assert.equal(plan.reviewOnly, true)
  assert.equal(plan.deployAllowed, false)
  assert.equal(plan.targetResourceApiVersion, '2025-07-01')
  assert.equal(plan.engineVersion, 'swiftpress-afa-v1')
  assert.equal(plan.image, 'REPLACE_WITH_REVIEWED_NEW_IMAGE_DIGEST')
  assert.equal(plan.retainExistingSecretReferences, true)
  assert.equal(plan.retainAllOtherEnvironmentVariables, true)
})

test('one General app scales from one to five using approved evaluation defaults', () => {
  assert.equal(scale.minReplicas, 1)
  assert.equal(scale.maxReplicas, 5)
  assert.equal(scale.pollingInterval, 30)
  assert.equal(scale.cooldownPeriod, 300)
  assert.equal(scale.rules.length, 1)
  assert.equal(rule.type, 'azure-servicebus')
  assert.deepEqual(rule.metadata, {
    queueName: 'afa-general',
    namespace: 'REPLACE_WITH_APPROVED_NAMESPACE',
    messageCount: '1',
  })
})

test('scaler uses a resource-ID identity reference without SAS or secret authentication', () => {
  assert.equal(rule.identity, 'REPLACE_WITH_APPROVED_GENERAL_MANAGED_IDENTITY_RESOURCE_ID')
  assert.equal(Object.hasOwn(rule, 'auth'), false)
  assert.equal(Object.hasOwn(rule.metadata, 'connection'), false)
  const env = general.template.containers[0].appendOrReplaceEnvironmentByName
  assert.equal(env.find(x => x.name === 'SWIFTPRESS_AFA_BUS_IDENTITY_CLIENT_ID').value,
    'REPLACE_WITH_APPROVED_MANAGED_IDENTITY_CLIENT_ID')
  assert.equal(env.find(x => x.name === 'SWIFTPRESS_AFA_BUS_NAMESPACE').value,
    'REPLACE_WITH_APPROVED_NAMESPACE.servicebus.windows.net')
})

test('General has queue-scoped sender and receiver, API sender only', () => {
  assert.deepEqual(general.managedIdentityRoles, [
    { role: 'Azure Service Bus Data Receiver', queue: 'afa-general' },
    { role: 'Azure Service Bus Data Sender', queue: 'afa-general' },
  ])
  assert.deepEqual(api.managedIdentityRoles, [
    { role: 'Azure Service Bus Data Sender', queue: 'afa-general' },
  ])
})

test('one document, General command, resources, revision mode and grace are preserved', () => {
  const container = general.template.containers[0]
  assert.equal(general.template.containers.length, 1)
  assert.deepEqual(container.command, ['python'])
  assert.deepEqual(container.args, ['-m', 'app.worker_process', '--lane', 'general'])
  assert.deepEqual(container.resources, { cpu: 1, memory: '2Gi' })
  assert.equal(general.processConcurrency, 1)
  assert.equal(general.heartbeatThreads, 1)
  assert.equal(general.activeRevisionsMode, 'Single')
  assert.equal(general.template.terminationGracePeriodSeconds, 120)
  assert.equal(Object.hasOwn(general, 'terminationGracePeriodSeconds'), false)
})

test('Interactive is retained as inactive rollback, without an additional active consumer', () => {
  assert.deepEqual(plan.applicationPatches.map(x => x.name).sort(), [
    'ca-swiftpress-afa-api-stg', 'ca-swiftpress-afa-gen-stg',
  ])
  assert.equal(plan.inactiveRollbackApplication.name, 'ca-swiftpress-afa-int-stg')
  assert.equal(plan.inactiveRollbackApplication.retainAppAndRevisions, true)
})

test('resource totals distinguish minimum from maximum without a fixed-five claim', () => {
  assert.deepEqual(plan.generalPoolTotals, {
    minimumReplicas: 1, maximumReplicas: 5,
    minimumCpu: 1, maximumCpu: 5,
    minimumMemoryGiB: 2, maximumMemoryGiB: 10,
    uploadedSourceMaximumBytes: 50000000, perWorkerDocumentConcurrency: 1,
  })
})

test('unavailable live metric, scale-in and authorization checks remain explicitly unverified', () => {
  assert.deepEqual(plan.autoscalingVerification, {
    fiveReadyReplicas: false,
    lockedMessageMetric: false,
    activeWorkScaleIn: false,
    scalerQueueReadAuthorization: false,
    liveValidationRequired: true,
  })
})
