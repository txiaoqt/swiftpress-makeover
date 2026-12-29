import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const root = new URL('../../', import.meta.url)
const initial = {
  scope: { role: 'branch_admin', profileId: 'profile-a', branchId: 'branch-a' },
  snapshot: { status: 'loaded', notifications: [], unreadCount: 1 },
}
const fresh = { status: 'loaded', notifications: [], unreadCount: 7 }

function loadShell(path) {
  const code = ts.transpileModule(readFileSync(new URL(path, root), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  const loadedModule = { exports: {} }
  const dependencies = {
    'react/jsx-runtime': require('react/jsx-runtime'),
    react: React,
    'next/link': { default: ({ children, ...props }) => {
      delete props.prefetch
      return React.createElement('a', props, children)
    } },
    'next/image': { default: (props) => {
      const imageProps = { ...props }
      delete imageProps.priority
      return React.createElement('img', imageProps)
    } },
    'next/navigation': { usePathname: () => '/staff' },
    '../layout/sidebar-link-icon': { SidebarLinkIcon: ({ children }) => children },
    '../layout/sign-out-form': { SignOutForm: () => null },
    '../notifications/notification-list': {
      NotificationBadge: ({ count }) => React.createElement('span', { 'data-notification-count': count }),
      NotificationList: () => null,
    },
    '../../lib/notifications/use-staff-notification-refresh': {
      useStaffNotificationRefresh(value) {
        assert.equal(value, initial)
        return { snapshot: fresh, loading: false, open() {}, close() {} }
      },
    },
  }
  new Function('module', 'exports', 'require', code)(loadedModule, loadedModule.exports, name => {
    assert.ok(name in dependencies, `Unexpected import ${name}`)
    return dependencies[name]
  })
  return loadedModule.exports
}

test('both existing staff shell callers render the scoped refreshed badge', () => {
  const { BranchAdminShell } = loadShell('components/staff/branch-admin-shell.tsx')
  const branchHtml = renderToStaticMarkup(React.createElement(BranchAdminShell, {
    shopName: 'SwiftPress', context: { displayName: 'Branch Admin', branch: { name: 'Branch', address: 'Address' } },
    notifications: initial, signOutAction: async () => {},
  }, null))
  assert.match(branchHtml, /data-notification-count="7"/)
  assert.match(branchHtml, /aria-controls="branch-admin-notifications"/)

  const { SuperAdminShell } = loadShell('components/super-admin/super-admin-shell.tsx')
  const superHtml = renderToStaticMarkup(React.createElement(SuperAdminShell, {
    shopName: 'SwiftPress', displayName: 'Super Admin',
    notifications: initial, signOutAction: async () => {},
  }, null))
  assert.match(superHtml, /data-notification-count="7"/)
  assert.match(superHtml, /aria-controls="super-admin-notifications"/)
})
