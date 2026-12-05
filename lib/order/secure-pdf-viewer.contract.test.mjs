import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

const [viewerSource, contextSource, routeSource, previewSource] = await Promise.all([
  readFile(new URL('../../components/order/secure-pdf-viewer.tsx', import.meta.url), 'utf8'),
  readFile(new URL('./secure-pdf-viewer-context.ts', import.meta.url), 'utf8'),
  readFile(new URL('../../app/files/[fileId]/viewer/page.tsx', import.meta.url), 'utf8'),
  readFile(new URL('../../components/order/canonical-pdf-preview.tsx', import.meta.url), 'utf8'),
])

test('controlled viewer uses only the protected canonical endpoint as its PDF byte source', () => {
  assert.match(viewerSource, /url: sourceUrl \?\? `\/api\/files\/\$\{fileId\}\/canonical`/)
  assert.match(viewerSource, /const bytes = await pdf\.getData\(\)/)
  assert.doesNotMatch(viewerSource, /supabase|storage\.from|signedUrl/i)
})

test('download and print controls are capability-gated and no save action exists', () => {
  assert.match(viewerSource, /capabilities\.canDownload \? <button/)
  assert.match(viewerSource, /capabilities\.canPrint \? <button/)
  assert.doesNotMatch(viewerSource, />\s*Save(?: As)?\s*</i)
})

test('viewer authority is authenticated and server-derived without browser role inputs', () => {
  assert.match(contextSource, /auth\.getClaims\(\)/)
  assert.match(contextSource, /'current_user_role'/)
  assert.match(contextSource, /'can_view_canonical_artifact'/)
  assert.match(contextSource, /'get_canonical_artifact_for_secure_viewer'/)
  assert.doesNotMatch(contextSource, /searchParams|localStorage|sessionStorage|allowDownload/)
})

test('expanded route uses trusted context for both metadata and viewer props', () => {
  assert.match(routeSource, /getSecurePdfViewerContext\(fileId, undefined, orderId\)/)
  assert.match(routeSource, /title: viewer\?\.displayFileName/)
  assert.doesNotMatch(routeSource, /searchParams: Promise<\{[^}]*filename|canonical['"`]/i)
})

test('embedded preview no longer embeds the browser-native PDF renderer', () => {
  assert.match(previewSource, /<SecurePdfViewer/)
  assert.doesNotMatch(previewSource, /<iframe|target="_blank"/)
})
