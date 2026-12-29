import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import test from 'node:test'

import type { staffB3Topics as TopicsFactory, sameB3Route as RouteFactory } from './b3-route-topics'
import type { authorizedPrivateTopics as AllowedFactory, PrivateBroadcastScope } from './private-broadcast'

const { staffB3Topics, sameB3Route, superB3Topics } = await import('./b3-route-topics' + '.ts') as {
  staffB3Topics: typeof TopicsFactory; sameB3Route: typeof RouteFactory; superB3Topics: (path: string, operationalOnly?: boolean) => string[]
}
const { authorizedPrivateTopics } = await import('./private-broadcast' + '.ts') as {
  authorizedPrivateTopics: typeof AllowedFactory
}
const account = '7654b6ad-967d-40a5-bcbf-8d369d7fa45b'
const branch = '00000000-0000-4000-8000-000000303010'
const otherBranch = '00000000-0000-4000-8000-000000304010'
const order = '00000000-0000-4000-8000-000000305010'

function scope(topics: string[], branchId = branch): PrivateBroadcastScope {
  return { accountId: account, authRole: 'authenticated', profileRole: 'branch_admin',
    profileActive: true, branchId, branchActive: true, topics }
}

test('dashboard, order list and order detail use only the assigned-branch topic', () => {
  for (const path of ['/staff', '/staff/orders', `/staff/orders/${order}`]) {
    const topics = staffB3Topics(path, branch)
    assert.deepEqual(topics, [`swiftpress:branch:${branch}`])
    assert.deepEqual(authorizedPrivateTopics(scope(topics)), topics)
    assert.deepEqual(authorizedPrivateTopics(scope(topics, otherBranch)), [])
  }
})

test('active production and queue routes join the approved configuration topic too', () => {
  for (const path of ['/staff/reports', '/staff/standard-operations', '/staff/tarpaulin', `/staff/tarpaulin/${order}`,
    '/staff/bw-print', '/staff/colored-print', '/staff/book-binding', '/staff/photo-print',
    '/staff/job-batches', `/staff/job-batches/${order}`]) {
    const topics = staffB3Topics(path, branch)
    assert.deepEqual(topics, [`swiftpress:branch:${branch}`, 'swiftpress:configuration'])
    assert.deepEqual(authorizedPrivateTopics(scope(topics)), topics)
  }
})

test('unrelated views, including notification bell and accepted B2 inventory, add no B3 channel', () => {
  for (const path of ['/staff/notifications', '/staff/reports/print', '/staff/inventory',
    '/staff/inventory/transfers', '/staff/account', '/staff/orders/invalid']) {
    assert.deepEqual(staffB3Topics(path, branch), [])
  }
})

test('a response for an old detail, filter or route cannot request a current-route refresh', () => {
  assert.equal(sameB3Route('/staff/orders', 'status=pending', '/staff/orders', '?status=pending'), true)
  assert.equal(sameB3Route('/staff/orders', 'status=pending', '/staff/orders', '?status=processing'), false)
  assert.equal(sameB3Route(`/staff/orders/${order}`, '', '/staff/orders', ''), false)
})

test('B3 boundaries are mounted at authorized layouts and configuration route only', () => {
  const staff = readFileSync(join(process.cwd(), 'app/staff/layout.tsx'), 'utf8')
  const config = readFileSync(join(process.cwd(), 'app/super-admin/configuration/page.tsx'), 'utf8')
  assert.match(staff, /B3BroadcastRoute accountId=\{claims\.claims\.sub\} branchId=\{branchId\} role="branch_admin"/)
  assert.match(config, /B3BroadcastRoute accountId=\{claims\.claims\.sub\} role="super_admin"/)
})

test('Super Admin operational views use existing role topics without duplicating configuration or inventory channels', () => {
  for (const path of ['/super-admin', '/super-admin/reports']) assert.deepEqual(superB3Topics(path, true), ['swiftpress:super', 'swiftpress:configuration'])
  for (const path of ['/super-admin/configuration', '/super-admin/inventory', '/super-admin/inventory/transfers', '/super-admin/reports/print']) assert.deepEqual(superB3Topics(path, true), [])
  assert.deepEqual(superB3Topics('/super-admin/configuration'), ['swiftpress:configuration'])
  const layout = readFileSync(join(process.cwd(), 'app/super-admin/layout.tsx'), 'utf8')
  assert.match(layout, /const \{ profileId \} = notifications\.scope/)
  assert.match(layout, /accountId=\{profileId\} role="super_admin" operationalOnly/)
})
