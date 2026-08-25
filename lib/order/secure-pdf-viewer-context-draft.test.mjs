import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

import { buildSecurePdfViewerContext } from './secure-pdf-viewer-context-core.ts'

const fileId = '107a8716-c7ae-4928-8766-52bc42d42e3a'
const customerCapabilities = {
  canDownload: true,
  canExpand: true,
  canPrint: false,
}

const [contextSource, previewSource] = await Promise.all([
  readFile(new URL('./secure-pdf-viewer-context.ts', import.meta.url), 'utf8'),
  readFile(new URL('../../components/order/canonical-pdf-preview.tsx', import.meta.url), 'utf8'),
])

test('draft filename resolution stays behind protected server RPCs', () => {
  assert.match(contextSource, /'get_registered_customer_file_validation_context'/)
  assert.doesNotMatch(contextSource, /\.from\(['"]order_files['"]\)/)
  assert.match(previewSource, /getSecurePdfViewerContext\(fileId, fileName\)/)
})

test('authorized customer draft resolves its generated PDF with customer download', () => {
  const viewer = buildSecurePdfViewerContext({
    artifactSource: 'generated_pdf',
    authorized: true,
    capabilities: customerCapabilities,
    displayFileName: 'Chapters-1-3-Template.pdf',
    fileId,
    role: 'customer',
  })

  assert.equal(viewer?.displayFileName, 'Chapters-1-3-Template.pdf')
  assert.equal(viewer?.isDocx, true)
  assert.deepEqual(viewer?.capabilities, customerCapabilities)
})

test('another customer cannot resolve the draft viewer context', () => {
  assert.equal(buildSecurePdfViewerContext({
    artifactSource: 'generated_pdf',
    authorized: false,
    capabilities: customerCapabilities,
    displayFileName: 'Chapters-1-3-Template.pdf',
    fileId,
    role: 'customer',
  }), null)
})

test('staff context preserves print and expand without customer download', () => {
  assert.deepEqual(buildSecurePdfViewerContext({
    artifactSource: 'generated_pdf',
    authorized: true,
    capabilities: {
      canDownload: false,
      canExpand: true,
      canPrint: true,
    },
    displayFileName: 'Chapters-1-3-Template.pdf',
    fileId,
    role: 'branch_admin',
  })?.capabilities, {
    canDownload: false,
    canExpand: true,
    canPrint: true,
  })
})
