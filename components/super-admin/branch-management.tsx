'use client'

import { useActionState, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import type { BranchManagement } from '../../lib/super-admin/branch-management'
import { activateBranchAction, createBranchAction, deactivateBranchAction, type BranchActionState } from '../../app/super-admin/branches/actions'

const initial: BranchActionState = { status: 'idle', message: '' }

function branchNoticeTone(status: BranchActionState['status']): 'error' | 'warning' | 'success' {
  if (status === 'error') return 'error'
  if (status === 'reconcile') return 'warning'
  return 'success'
}

function StatusForm({ branchId, active }: { branchId: string; active: boolean }) {
  const [state, action, pending] = useActionState(active ? deactivateBranchAction : activateBranchAction, initial)
  const [confirmed, setConfirmed] = useState(false)
  return <form action={action} className="space-y-2">
    <input type="hidden" name="branchId" value={branchId} />
    {active && <label className="flex items-center gap-2 text-xs text-slate-600"><input type="checkbox" name="confirmation" value="deactivate" checked={confirmed} onChange={(event) => setConfirmed(event.target.checked)} />Confirm deactivation</label>}
    <button disabled={pending || (active && !confirmed)} className="min-h-11 rounded-lg border border-blue-700 px-4 text-sm font-semibold text-blue-800 hover:bg-blue-50 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">{pending ? 'Saving…' : active ? 'Deactivate' : 'Activate'}</button>
    {state.message && <StatusNotice tone={branchNoticeTone(state.status)} className="text-xs">{state.message}</StatusNotice>}
  </form>
}

export function BranchManagementWorkspace({ management }: { management: BranchManagement }) {
  const [state, action, pending] = useActionState(createBranchAction, initial)
  return <main className="mx-auto max-w-7xl space-y-8 p-5 sm:p-8">
    <div><h1 className="text-2xl font-bold text-[#17365d]">Branch Management</h1><p className="mt-2 text-slate-600">{management.counts.total} branches · {management.counts.active} active · {management.counts.inactive} inactive</p></div>
    <section aria-labelledby="create-heading" className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
      <h2 id="create-heading" className="text-lg font-bold text-[#17365d]">Create branch</h2>
      <p className="mt-1 text-sm text-slate-600">New branches remain inactive until you activate them. The initial Branch Admin receives an email invitation.</p>
      <form action={action} className="mt-5 grid gap-4 sm:grid-cols-2">
        {([['name', 'Branch name', 'text'], ['address', 'Branch address', 'text'], ['fullName', 'Initial Branch Admin full name', 'text'], ['email', 'Initial Branch Admin email', 'email']] as const).map(([name, label, type]) =>
          <label key={name} className="block text-sm font-semibold text-slate-700">{label}<input name={name} type={type} required maxLength={name === 'address' ? 1000 : name === 'email' ? 320 : 200} className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 font-normal focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700" /></label>)}
        <div className="sm:col-span-2"><button disabled={pending} className="min-h-11 rounded-xl bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">{pending ? 'Creating…' : 'Create branch and invite admin'}</button>
          {state.message && <StatusNotice tone={branchNoticeTone(state.status)} className="mt-3">{state.message}</StatusNotice>}</div>
      </form>
    </section>
    <section aria-labelledby="branches-heading" className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-sm">
      <h2 id="branches-heading" className="border-b border-slate-200 p-5 text-lg font-bold text-[#17365d]">All branches</h2>
      <div className="divide-y divide-slate-200">
        {management.branches.length === 0 && <p className="p-5 text-slate-600">No branches yet.</p>}
        {management.branches.map((branch) => <article key={branch.id} className="grid gap-3 p-5 md:grid-cols-[1fr_auto] md:items-center">
          <div><h3 className="font-bold text-slate-900">{branch.name}</h3><p className="text-sm text-slate-600">{branch.address}</p><p className="mt-2 text-sm">Status: <span className={branch.is_active ? 'font-semibold text-teal-800' : 'font-semibold text-slate-600'}>{branch.is_active ? 'Active' : 'Inactive'}</span></p><p className="text-sm text-slate-600">Branch Admin: {branch.branch_admin?.full_name ?? 'No active Branch Admin'}</p></div>
          <StatusForm branchId={branch.id} active={branch.is_active} />
        </article>)}
      </div>
    </section>
  </main>
}
