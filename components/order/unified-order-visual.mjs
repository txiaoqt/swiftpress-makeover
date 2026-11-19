// Generate isolated SSR pages from the production components for local browser screenshots.
// Effects and mutations never run; protected readers receive only explicit synthetic fixtures.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import postcss from 'postcss'
import tailwind from '@tailwindcss/postcss'
import { fixture, fixtureLoader, id, renderDraft, resolveAsync, root } from './unified-order-fixtures.mjs'

globalThis.fetch = () => { throw new Error('Network is prohibited in visual fixtures') }
const directory = resolve(root, 'node_modules/.cache/unified-order-continuation/visual')
mkdirSync(directory, { recursive: true })
const css = await postcss([tailwind({ base: root })]).process(readFileSync(resolve(root, 'app/globals.css'), 'utf8'), { from: resolve(root, 'app/globals.css') })
writeFileSync(resolve(directory, 'site.css'), css.css)
const logo = `data:image/png;base64,${readFileSync(resolve(root, 'public/branding/swiftpress-logo.png')).toString('base64')}`
function save(name, html) {
  html = html.replaceAll('src="/branding/swiftpress-logo.png"', `src="${logo}"`)
  writeFileSync(resolve(directory, `${name}.html`), `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Isolated SwiftPress QA fixture</title><link rel="stylesheet" href="site.css"><style>body{font-family:Inter,"Segoe UI",Arial,sans-serif}</style><body>${html}<script>addEventListener('load',()=>{document.documentElement.dataset.overflow=String(document.documentElement.scrollWidth>innerWidth);document.documentElement.dataset.pageHeight=String(document.documentElement.scrollHeight)})</script></body></html>`)
}
const pendingData = fixture('bw_print', 'processing')
pendingData.context.files.push({ ...pendingData.context.files[0], id: id(5), file_sequence: 2, original_file_name: 'Assignment.pdf' })
pendingData.context.file_count = 2
pendingData.context.next_file_sequence = 3
pendingData.context.next_storage_object_name = `registered/${id(4)}/${id(1)}/3`
pendingData.analysis.files.push({ ...pendingData.analysis.files[0], file_id: id(5), file_sequence: 2 })
pendingData.analysis.files[0] = { ...pendingData.analysis.files[0], analysis: { status: 'completed' } }
save('registered-pending', (await renderDraft('registered', pendingData)).html)
save('registered-ready', (await renderDraft('registered', fixture('bw_print'))).html)

const guestData = fixture('colored_print')
const guest = await renderDraft('guest', guestData)
const guestLoader = fixtureLoader(guestData)
const guestShell = await guestLoader.load('app/guest/layout.tsx').default({ children: React.createElement('div', { dangerouslySetInnerHTML: { __html: guest.html } }) })
save('guest-ready', renderToStaticMarkup(await resolveAsync(guestShell)))

const manualData = fixture('bw_print')
const files = [{ id: id(2), name: 'Walkin_Document.pdf', validationStatus: 'valid', analysisStatus: 'completed', totalPages: 1, message: null }]
const cost = { locked: false, total: 24, items: [{ id: 'fixture-line', description: 'Synthetic authoritative line', quantity: 2, amount: 24 }] }
const config = { configuration: { ...manualData.configuration, finishing_availability: null }, pages: [{ file_id: id(2), page_number: 1, is_blank: false }] }
const draft = { id: id(1), serviceCode: 'bw_print', status: 'draft', createdAt: '2026-11-14T00:00:00Z', initiatingBranchAdminId: id(4), configurationLockedAt: null }
const harness = fixtureLoader(manualData, {
  pathname: `/staff/orders/create-manual/${id(1)}`,
  reactFile: 'manual-operational-workspace.tsx',
  react: { ...React, useState: initial => React.useState(initial === null ? config : initial && typeof initial === 'object' && 'fileKey' in initial ? { ...initial, value: cost } : initial) },
  modules: {
    [resolve(root, 'lib/staff/manual-drafts.ts')]: { isManualDraftId: () => true, getManualDraft: async () => ({ available: true, draft }) },
    [resolve(root, 'lib/staff/manual-operations.ts')]: { readManualFiles: async () => files, ManualContractUnavailable: class extends Error {} },
    [resolve(root, 'lib/staff/branch-admin-workspace.ts')]: { getBranchOrderDetail: async () => null },
    [resolve(root, 'lib/notifications/use-staff-notification-refresh.ts')]: { useStaffNotificationRefresh: () => ({ snapshot: { unreadCount: 0 }, close() {}, open() {} }) },
  },
})
const ManualPage = harness.load('app/staff/orders/create-manual/[submissionId]/page.tsx').default
const manual = await resolveAsync(await ManualPage({ params: Promise.resolve({ submissionId: id(1) }) }))
const Shell = harness.load('components/staff/branch-admin-shell.tsx').BranchAdminShell
save('manual-ready', renderToStaticMarkup(React.createElement(Shell, { shopName: 'SwiftPress', context: { branch: { name: 'Synthetic Branch', address: 'Local QA only' }, displayName: 'Synthetic Staff' }, notifications: {}, signOutAction() {} }, manual)))
console.log(`Isolated visual fixtures: ${directory}`)
