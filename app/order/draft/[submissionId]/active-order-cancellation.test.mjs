import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const read = (relative) => readFileSync(new URL(relative, import.meta.url), 'utf8')

test('MAIN, Choose a Service, and explicit CANCEL share the approved STAY / LEAVE dialog and server action', () => {
  const component = read('../../../../components/order/active-order-exit.tsx')
  assert.match(component, /Leave this order\?/)
  assert.match(component, /Your current order and analysis will be canceled\./)
  assert.match(component, />STAY</)
  assert.match(component, />LEAVE</)
  assert.match(component, /kind === 'main' \? 'Main' : kind === 'cancel' \? 'CANCEL' : 'Choose a Service'/)
  assert.match(component, /onClick=\{\(\) => dialogRef\.current\?\.close\(\)\}/)
  assert.match(component, /cancelRegisteredCustomerActiveOrderAction\(submissionId\)/)
  assert.match(component, /consumeRegisteredCustomerAnalysisCycle\(submissionId\)/)
  assert.ok(
    component.indexOf('cancelRegisteredCustomerActiveOrderAction(submissionId)') <
      component.indexOf('consumeRegisteredCustomerAnalysisCycle(submissionId)'),
  )
  assert.ok(
    component.indexOf('cancelRegisteredCustomerActiveOrderAction(submissionId)') <
      component.indexOf("router.push(kind === 'choose-service' ? '/order/new' : '/dashboard')"),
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
  assert.match(header, /name="activeSubmissionId"/)
  assert.match(signOut, /requestRegisteredCustomerActiveOrderCancellation/)
  assert.match(signOut, /supabase\.auth\.signOut/)
})
