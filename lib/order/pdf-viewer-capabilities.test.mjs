import assert from 'node:assert/strict'
import test from 'node:test'

import { capabilitiesForViewerRole } from './pdf-viewer-capabilities.ts'

test('customer viewer capability is view/download/expand without added print', () => {
  assert.deepEqual(capabilitiesForViewerRole('customer'), {
    canDownload: true,
    canExpand: true,
    canPrint: false,
  })
})

test('Branch Admin viewer capability is print/expand without download or save', () => {
  assert.deepEqual(capabilitiesForViewerRole('branch_admin'), {
    canDownload: false,
    canExpand: true,
    canPrint: true,
  })
})

test('browser-like and unsupported role values cannot grant capabilities', () => {
  assert.equal(capabilitiesForViewerRole('super_admin'), null)
  assert.equal(capabilitiesForViewerRole({ role: 'customer' }), null)
  assert.equal(capabilitiesForViewerRole('?role=customer&allowDownload=true'), null)
})
