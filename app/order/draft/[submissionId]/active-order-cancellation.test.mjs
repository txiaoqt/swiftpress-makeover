import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const read = (relative) => readFileSync(new URL(relative, import.meta.url), 'utf8').replace(/\r\n?/g, '\n')

test('MAIN, Choose a Service, and explicit CANCEL share the approved STAY / LEAVE dialog and server action', () => {
  const component = read('../../../../components/order/active-order-exit.tsx')
  assert.match(component, /cancelAction = cancelRegisteredCustomerActiveOrderAction/)
  assert.match(component, /Leave this order\?/)
  assert.match(component, /Your current order and analysis will be canceled\./)
  assert.match(component, />STAY</)
  assert.match(component, />LEAVE</)
  assert.match(component, /kind === 'main' \? 'Main' : kind === 'cancel' \? 'CANCEL' : 'Choose a Service'/)
  assert.match(component, /onClick=\{\(\) => dialogRef\.current\?\.close\(\)\}/)
  assert.match(component, /cancelAction\(submissionId\)/)
  assert.match(component, /consumeRegisteredCustomerAnalysisCycle\(submissionId\)/)
  assert.ok(
    component.indexOf('cancelAction(submissionId)') <
      component.indexOf('consumeRegisteredCustomerAnalysisCycle(submissionId)'),
  )
  assert.ok(
    component.indexOf('cancelAction(submissionId)') <
      component.indexOf("router.push(destination ?? (kind === 'choose-service' ? '/order/new' : '/dashboard'))"),
  )
  assert.match(component, /if \(result\.status === 'unavailable'\)[\s\S]*?return/)
  assert.doesNotMatch(component, /beforeunload|visibilitychange|pagehide/)
})

test('Upload intercepts Choose a Service while Analysis to Upload navigation preserves work', () => {
  const upload = read('./page.tsx')
  const analysis = read('./analysis/page.tsx')
  for (const source of [upload, analysis]) {
    assert.match(source, /ActiveOrderExit/)
    assert.match(source, /kind="main"/)
    assert.match(source, /kind="cancel"/)
  }
  const activeOrderBreadcrumb = upload.match(/<nav[\s\S]*?<\/nav>/)?.[0] ?? ''
  assert.match(activeOrderBreadcrumb, /kind="choose-service"/)
  assert.doesNotMatch(activeOrderBreadcrumb, /href="\/order\/new"/)
  assert.match(upload, /This order setup no longer accepts file uploads\.[\s\S]*?href="\/order\/new"/)
  assert.match(analysis, /registeredCustomerDraftPath\(submissionId\)/)
  assert.doesNotMatch(analysis, /cancelRegisteredCustomerActiveOrderAction/)
})

test('logout carries the active route identity into the same cancellation helper', () => {
  const header = read('../../../../components/layout/customer-header.tsx')
  const signOut = read('../../../../lib/auth/customer-sign-out.ts')
  assert.match(header, /<SignOutForm[^>]*activeSubmissionId=\{activeSubmissionId\}/)
  assert.match(read('../../../../components/layout/sign-out-form.tsx'), /name="activeSubmissionId" value=\{activeSubmissionId\}/)
  assert.match(signOut, /requestRegisteredCustomerActiveOrderCancellation/)
  assert.match(signOut, /supabase\.auth\.signOut/)
})

test('every active draft render path explicitly uses the branding-only order header', () => {
  const activeDraftSources = [
    read('./page.tsx'),
    read('./loading.tsx'),
    read('./analysis/page.tsx'),
    read('./configuration/page.tsx'),
    read('./configuration/tarpaulin-configuration.tsx'),
    read('./review/page.tsx'),
    read('./review/photo-review.tsx'),
    read('./review/tarpaulin-review.tsx'),
    read('./payment/page.tsx'),
  ]

  for (const source of activeDraftSources) {
    const headerRenders = source.match(/<CustomerHeader\b[^>]*\/>/g) ?? []
    assert.ok(headerRenders.length > 0)
    for (const headerRender of headerRenders) {
      assert.match(headerRender, /variant="order"/)
    }
  }
})

test('order header branding is not clickable and exposes no global customer navigation', () => {
  const header = read('../../../../components/layout/customer-header.tsx')
  const orderHeader = header.match(/if \(variant === 'order'\) \{([\s\S]*?)\n  \}\n\n  if \(variant === 'dashboard'\)/)?.[1] ?? ''

  assert.match(header, /variant\?: 'default' \| 'dashboard' \| 'order'/)
  assert.match(orderHeader, /aria-label=\{shopName\}/)
  assert.match(orderHeader, />\s*\{shopName\}\s*</)
  assert.doesNotMatch(orderHeader, /<Link\b|<nav\b|<form\b|<button\b/)
  assert.doesNotMatch(orderHeader, /href=|Upload|Home|Orders|Account|Sign out|Change branch/)
  assert.match(header, /if \(variant === 'dashboard'\)/)
  assert.doesNotMatch(header, /variant === 'dashboard' \|\| routeActiveItem === 'upload'/)
})

test('Tarpaulin locked Review has only same-submission Payment navigation while editable exits stay protected', () => {
  const review = read('./review/tarpaulin-review.tsx')

  assert.doesNotMatch(review, /href="\/dashboard"/)
  assert.match(review, /!cost\.is_locked \? <nav[\s\S]*?<ActiveOrderExit submissionId=\{submissionId\} kind="main"/)
  assert.match(review, /cost\.is_locked[\s\S]*?registeredCustomerPaymentPath\(submissionId\)[\s\S]*?'Back to Payment'/)
  assert.match(review, /cost\.is_locked[\s\S]*?registeredCustomerPaymentPath\(submissionId\)[\s\S]*?Continue to Payment/)
  assert.match(review, /<ActiveOrderExit submissionId=\{submissionId\} kind="cancel" label="Cancel"/)
  assert.doesNotMatch(review, /cancelRegisteredCustomerActiveOrderAction/)
})
