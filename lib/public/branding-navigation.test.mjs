import '../../app/order/draft/[submissionId]/active-order-cancellation.test.mjs'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const root = new URL('../../', import.meta.url)
const read = path => readFileSync(new URL(path, root), 'utf8')
const branding = { shop_name: 'JCM PRINTING' }
const Link = ({ children, ...props }) => React.createElement('a', props, children)
const Image = props => {
  const imageProps = { ...props }
  delete imageProps.priority
  return React.createElement('img', imageProps)
}
const Empty = () => null
function load(path, overrides = {}, source = read(path)) {
  const result = { exports: {} }
  const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText
  const deps = {
    '@/components/layout/link-progress': { LinkProgress: Empty },
    '@/components/layout/screen-preview': { ScreenCache: ({ children }) => children },
    '../components/session-change-boundary': {SessionChangeBoundary:({children})=>children},
    'next/link': { default: Link }, 'next/image': { default: Image },
    'next/navigation': { usePathname: () => '/dashboard' },
    'next/font/google': { Inter: () => ({ className: 'font' }) },
    react: { ...React, useActionState: () => [{ status: 'idle' }, () => {}, false] },
    '@/lib/public/shop-branding': { getPublicShopBranding: async () => branding },
    '../../lib/public/shop-branding': { getPublicShopBranding: async () => branding },
    '../../lib/presentation/customer-navigation': path.endsWith('customer-branding-header.tsx')
      ? load('lib/presentation/customer-navigation.ts') : {},
    './customer-header': { CustomerHeader: path.endsWith('customer-branding-header.tsx') ? load('components/layout/customer-header.tsx').CustomerHeader : Empty },
    '../notifications/notification-list': { NotificationBell: Empty },
    './customer-account-menu': { CustomerAccountMenu: Empty },
    './sign-out-form': { SignOutForm: Empty },
    '../../lib/auth/customer-sign-out': { signOutRegisteredCustomerAction: () => { throw new Error('Unexpected sign-out') } },
    '../../components/auth/google-auth-button': { GoogleAuthButton: Empty },
    '../../components/auth/password-input': { PasswordInput: Empty },
    '@/components/ui/action-link': { ActionLink: Link },
    ...overrides,
  }
  new Function('module', 'exports', 'require', code)(result, result.exports, name => {
    if (name === 'react/jsx-runtime') return require(name)
    assert.ok(name in deps, `Unmocked dependency ${name} in ${path}`)
    return deps[name]
  })
  return result.exports
}
const names = ['JCM PRINTING', 'SwiftPress', '印刷屋 — Café '.repeat(25), '<script>alert("shop")</script> & Printing']
const escaped = value => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#x27;')

test('customer default and dashboard brands use configured accessible names and /dashboard without logout', () => {
  const { CustomerHeader } = load('components/layout/customer-header.tsx')
  for (const shopName of names) for (const variant of ['default', 'dashboard']) {
    const html = renderToStaticMarkup(React.createElement(CustomerHeader, { shopName, variant }))
    assert.ok(html.includes(`aria-label="${escaped(shopName)} home"`))
    assert.ok(html.includes(escaped(shopName)))
    assert.match(html, /href="\/dashboard"/)
    assert.doesNotMatch(html, /href="\/"|<script>alert/)
  }
  const source = ts.createSourceFile('header.tsx', read('components/layout/customer-header.tsx'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
  function visit(node) {
    if (ts.isJsxElement(node) && node.openingElement.tagName.getText(source) === 'Link' && node.openingElement.attributes.getText(source).includes('shopName')) {
      assert.doesNotMatch(node.getText(source), /signOut|onClick|<form|cookie|selectedBranch/)
    }
    ts.forEachChild(node, visit)
  }
  visit(source)
})

test('active-order branding stays noninteractive', () => {
  const { CustomerHeader } = load('components/layout/customer-header.tsx')
  const html = renderToStaticMarkup(React.createElement(CustomerHeader, { shopName: branding.shop_name, variant: 'order' }))
  assert.match(html, /aria-label="JCM PRINTING"/)
  assert.doesNotMatch(html, /<a\b|<button\b|<form\b|<nav\b/)
})

test('server customer wrapper passes authoritative branding', async () => {
  const { CustomerHeader } = load('components/layout/customer-branding-header.tsx')
  assert.match(renderToStaticMarkup(await CustomerHeader({ variant: 'dashboard' })), /JCM PRINTING home/)
})

test('authentication forms and homepage steps render long, Unicode, and markup-looking names as text', () => {
  for (const [path, name] of [
    ['app/login/login-form.tsx', 'LoginForm'], ['app/register/register-form.tsx', 'RegisterForm'],
    ['app/forgot-password/forgot-password-form.tsx', 'ForgotPasswordForm'], ['app/reset-password/reset-password-form.tsx', 'ResetPasswordForm'],
    ['app/auth/staff-invite/setup/staff-invite-password-form.tsx', 'StaffInvitePasswordForm'], ['components/home/how-it-works-section.tsx', 'HowItWorksSection'],
  ]) {
    const Component = load(path, { './actions': {} })[name]
    for (const shopName of names) {
      const html = renderToStaticMarkup(React.createElement(Component, { shopName }))
      assert.ok(html.includes(escaped(shopName)), path)
      assert.doesNotMatch(html, /<script>alert/)
    }
  }
})

test('metadata uses configured shop name once and preserves recovery privacy metadata', async () => {
  const metadata = await load('app/layout.tsx', { './globals.css': {} }).generateMetadata()
  assert.equal(metadata.title.default, 'JCM PRINTING | Printing Made Easier')
  assert.equal(metadata.title.template, '%s | JCM PRINTING')
  assert.match(metadata.description, /^JCM PRINTING /)
  for (const path of ['app/auth/recovery/page.tsx', 'app/auth/staff-invite/page.tsx', 'app/auth/staff-invite/setup/page.tsx']) {
    assert.doesNotMatch(read(path), /\| SwiftPress/)
    assert.match(read(path), /index: false/)
    assert.match(read(path), /referrer: 'no-referrer'/)
  }
})

test('staff, super admin, public, and Guest brand destinations stay unchanged', () => {
  for (const [path, href] of [
    ['components/staff/branch-admin-shell.tsx', '/staff'], ['components/super-admin/super-admin-shell.tsx', '/super-admin'],
    ['components/layout/public-header.tsx', '/'], ['app/guest/layout.tsx', '/'],
  ]) {
    assert.ok(read(path).includes(`href="${href}"`), path)
    assert.match(read(path), /shopName/)
    assert.doesNotMatch(read(path), /aria-label="SwiftPress/)
  }
  const { PublicHeader } = load('components/layout/public-header.tsx')
  const html = renderToStaticMarkup(React.createElement(PublicHeader, { shopName: branding.shop_name }))
  assert.match(html, /href="\/"/)
  assert.match(html, /JCM PRINTING/)
})

test('client components perform no branding query; Shop Settings revalidates presentation layouts', () => {
  function walk(path) {
    for (const entry of readdirSync(new URL(path, root), { withFileTypes: true })) {
      const child = `${path}/${entry.name}`
      if (entry.isDirectory()) walk(child)
      else if (entry.name.endsWith('.tsx') && /^["']use client["']/.test(read(child))) {
        assert.doesNotMatch(read(child), /public_shop_branding|getPublicShopBranding|lib\/public\/shop-branding/, child)
      }
    }
  }
  walk('app'); walk('components')
  assert.match(read('app/super-admin/configuration/actions.ts'), /if \(read\(form, 'operation'\) === 'shop'\) \{\s*revalidatePath\('\/', 'layout'\)/)
})

test('branding preserves protected boundaries and the pre-MR-05 notification baseline', () => {
  const protectedPaths = ['lib/auth', 'lib/supabase/proxy.ts', 'proxy.ts', 'lib/payments']

  assert.equal(
    execFileSync('git', [
      'diff', '--name-only',
      '2f82f87089feb16f03862bd01eec9843be115d71',
      '7da78c749dda0df70a72e71ce729d1cdbab5dc5a',
      '--', ...protectedPaths
    ], { cwd: root, encoding: 'utf8' }),
    ''
  )

  assert.equal(
    execFileSync('git', [
      'diff', '--name-only',
      '2f82f87089feb16f03862bd01eec9843be115d71',
      '7da78c749dda0df70a72e71ce729d1cdbab5dc5a',
      '--', 'lib/notifications'
    ], { cwd: root, encoding: 'utf8' }),
    ''
  )

  const databaseChanges = execFileSync('git', ['diff', '--name-status', '2f82f87089feb16f03862bd01eec9843be115d71', '7da78c749dda0df70a72e71ce729d1cdbab5dc5a', '--',
    'supabase/migrations/20261006190000_defense_guest_print_read_reliability.sql',
    'supabase/migrations/20261006191000_defense_standard_workspace_read_reliability.sql',
    'supabase/tests/database/203_guest_print_read_reliability.test.sql',
    'supabase/tests/database/204_branch_admin_standard_read_reliability.test.sql'], { cwd: root, encoding: 'utf8' })
    .trim()
    .split(/\r?\n/)
    .filter(Boolean)
  assert.deepEqual(databaseChanges, [
    'A\tsupabase/migrations/20261006190000_defense_guest_print_read_reliability.sql',
    'A\tsupabase/migrations/20261006191000_defense_standard_workspace_read_reliability.sql',
    'A\tsupabase/tests/database/203_guest_print_read_reliability.test.sql',
    'A\tsupabase/tests/database/204_branch_admin_standard_read_reliability.test.sql',
  ])

  for (const path of ['app/error.tsx', 'app/global-error.tsx', 'components/brand/swiftpress-wordmark.tsx']) assert.doesNotMatch(read(path), /getPublicShopBranding/)
})


test('staff shell brands render configured accessible names in expanded and compact modes', () => {
  for (const [path, href, suffix] of [
    ['components/staff/branch-admin-shell.tsx', '/staff', 'Branch Dashboard'],
    ['components/super-admin/super-admin-shell.tsx', '/super-admin', 'Super Admin Dashboard'],
  ]) {
    const parsed = ts.createSourceFile(path, read(path), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
    const brand = parsed.statements.find(node => ts.isFunctionDeclaration(node) && node.name?.text === 'Brand')
    assert.ok(brand)
    const { Brand } = load(path, {}, `import Link from 'next/link'; import Image from 'next/image'; export ${brand.getText(parsed)}`)
    for (const shopName of names) for (const compact of [true, false]) {
      const html = renderToStaticMarkup(React.createElement(Brand, { shopName, compact }))
      assert.ok(html.includes(`aria-label="${escaped(shopName)} ${suffix}"`))
      assert.ok(html.includes(`href="${href}"`))
      assert.doesNotMatch(html, /<script>alert/)
    }
  }
})

test('Guest branding preserves open, anchored, and absent-session navigation', async () => {
  for (const session of [null, { status: 'open' }, { status: 'anchored' }]) {
    const Page = load('app/guest/layout.tsx', {
      '../../lib/auth/guest-session': { getGuestSession: async () => session },
      '../../lib/guest/anchored-order-recovery': { recoverAnchoredGuestOrder: async () => ({ orderId: 'existing-order' }) },
    }).default
    const html = renderToStaticMarkup(await Page({ children: null }))
    assert.match(html, /aria-label="JCM PRINTING home"/)
    assert.match(html, /href="\/"/)
    assert.equal(html.includes('href="/guest/order/new"'), session?.status === 'open')
    assert.equal(html.includes('href="/guest/order/existing-order"'), session?.status === 'anchored')
  }
})

test('authentication server boundaries pass branding into their client forms', async () => {
  for (const [route, form] of [['login', 'LoginForm'], ['register', 'RegisterForm'], ['forgot-password', 'ForgotPasswordForm']]) {
    const Form = ({ shopName }) => React.createElement('span', null, shopName)
    const Page = load(`app/${route}/page.tsx`, { [`./${route}-form`]: { [form]: Form } }).default
    assert.equal(renderToStaticMarkup(await Page()), '<span>JCM PRINTING</span>')
  }
})

test('metadata branding failures fail closed while error boundaries remain independently usable', async () => {
  const { generateMetadata } = load('app/layout.tsx', {
    './globals.css': {}, '@/lib/public/shop-branding': { getPublicShopBranding: async () => { throw new Error('Branding unavailable') } },
  })
  await assert.rejects(generateMetadata, /Branding unavailable/)
  for (const path of ['app/error.tsx', 'app/global-error.tsx', 'components/brand/swiftpress-wordmark.tsx']) {
    assert.doesNotMatch(read(path), /getPublicShopBranding|public_shop_branding/)
  }
})


test('print dialog titles retain established suggested PDF filenames', () => {
  assert.match(read('app/staff/reports/page.tsx'), /const documentTitle = `SwiftPress - /)
  assert.match(read('app/super-admin/reports/print/page.tsx'), /title=\{`SwiftPress Enterprise Management/)
})

test('password visibility changes only input type and preserves form field and disabled behavior', () => {
  let visible = false
  const { PasswordInput } = load('components/auth/password-input.tsx', {
    react: { ...React, useState: () => [visible, update => { visible = update(visible) }] },
  })
  const props = {
    id: 'password-test', name: 'password', required: true, minLength: 6,
    autoComplete: 'new-password', defaultValue: 'synthetic-test-value',
    'aria-describedby': 'password-help', visibilityLabel: 'password',
  }
  const field = disabled => PasswordInput({ ...props, disabled }).props.children
  const check = (input, button, type, label, disabled) => {
    assert.equal(input.type, 'input')
    assert.equal(input.props.type, type)
    for (const key of ['id', 'name', 'required', 'minLength', 'autoComplete', 'defaultValue', 'aria-describedby']) {
      assert.equal(input.props[key], props[key])
    }
    assert.equal(input.props.disabled, disabled)
    assert.equal(button.props.disabled, disabled)
    assert.equal(button.props.type, 'button')
    assert.equal(button.props['aria-label'], label)
    assert.equal(button.props['aria-pressed'], type === 'text')
  }
  let [input, button] = field(false)
  check(input, button, 'password', 'Show password', false)
  button.props.onClick()
  ;[input, button] = field(false)
  check(input, button, 'text', 'Hide password', false)
  button.props.onClick()
  ;[input, button] = field(true)
  check(input, button, 'password', 'Show password', true)
  const html = renderToStaticMarkup(PasswordInput({ ...props, disabled: true }))
  assert.equal((html.match(/disabled=""/g) ?? []).length, 2)
})
