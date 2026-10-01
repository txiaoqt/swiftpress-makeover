'use client'

import { useActionState, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import type { StaffManagement } from '../../lib/super-admin/staff-management'
import { activateExistingStaffAction, createStaffAction, deactivateStaffAction, type StaffActionState } from '../../app/super-admin/staff/actions'

const initial: StaffActionState = { status: 'idle', message: '' }
const field = 'mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 font-normal focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700'
const button = 'min-h-11 rounded-xl bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2'

function Message({ state }: { state: StaffActionState }) {
  if (!state.message) return null
  return <StatusNotice tone={state.status === 'error' ? 'error' : state.status === 'reconcile' ? 'warning' : 'success'} className="mt-3">{state.message}</StatusNotice>
}

function AssignmentFields({ branches, selected, onSelect, confirmed, onConfirm }: {
  branches: StaffManagement['branches']; selected: string; onSelect: (value: string) => void;
  confirmed: boolean; onConfirm: (value: boolean) => void
}) {
  const branch = branches.find(b => b.id === selected)
  const current = branch?.current_branch_admin_profile_id ?? null
  return <>
    <label className="block text-sm font-semibold text-slate-700">Target branch
      <select name="branchId" required value={selected} onChange={e => { onSelect(e.target.value); onConfirm(false) }} className={field}>
        <option value="">Select a branch</option>
        {branches.map(b => <option value={b.id} key={b.id}>{b.name} ({b.is_active ? 'active' : 'inactive'})</option>)}
      </select>
    </label>
    <input type="hidden" name="expectedCurrentAdminId" value={current ?? ''} />
    {branch && <div className="text-sm text-slate-600">
      {current ? <><p>This branch currently has an active administrator.</p>
        <p>Successful replacement immediately deactivates the previous administrator&apos;s SwiftPress authority. Their Auth account and history remain.</p>
        <label className="mt-2 flex min-h-11 items-center gap-2"><input type="checkbox" name="confirmation" value="replace" checked={confirmed} onChange={e => onConfirm(e.target.checked)} />Confirm replacement</label></>
        : <p>This assigns an administrator. The branch will not activate automatically.</p>}
    </div>}
  </>
}

function CreateForm({ management }: { management: StaffManagement }) {
  const [state, action, pending] = useActionState(createStaffAction, initial)
  const [selected, setSelected] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const branch = management.branches.find(b => b.id === selected)
  const current = management.staff.find(s => s.profile_id === branch?.current_branch_admin_profile_id)
  return <section aria-labelledby="create-staff-heading" className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
    <h2 id="create-staff-heading" className="text-lg font-bold text-[#17365d]">Create and assign Branch Admin</h2>
    <p className="mt-1 text-sm text-slate-600">A new account receives the established staff invitation.</p>
    <form action={action} className="mt-5 grid gap-4 sm:grid-cols-2">
      <AssignmentFields branches={management.branches} selected={selected} onSelect={setSelected} confirmed={confirmed} onConfirm={setConfirmed} />
      {current && <p className="text-sm font-semibold text-slate-800 sm:col-span-2">Replacing {current.full_name} ({current.email})</p>}
      <label className="block text-sm font-semibold text-slate-700">Full name<input name="fullName" required maxLength={200} className={field} /></label>
      <label className="block text-sm font-semibold text-slate-700">Email<input name="email" type="email" required maxLength={320} className={field} /></label>
      <div className="sm:col-span-2"><button disabled={pending || !selected || Boolean(branch?.current_branch_admin_profile_id && !confirmed)} className={button}>{pending ? 'Saving…' : branch?.current_branch_admin_profile_id ? 'Replace and invite' : 'Assign and invite'}</button><Message state={state} /></div>
    </form>
  </section>
}

function DeactivateForm({ profileId }: { profileId: string }) {
  const [state, action, pending] = useActionState(deactivateStaffAction, initial)
  const [confirmed, setConfirmed] = useState(false)
  return <form action={action} className="space-y-2">
    <input type="hidden" name="profileId" value={profileId} />
    <label className="flex min-h-11 items-center gap-2 text-sm text-slate-700"><input type="checkbox" name="confirmation" value="deactivate" checked={confirmed} onChange={e => setConfirmed(e.target.checked)} />Confirm deactivation</label>
    <button disabled={pending || !confirmed} className={button}>{pending ? 'Saving…' : 'Deactivate'}</button>
    <Message state={state} />
  </form>
}

function ReactivateForm({ profileId, management }: { profileId: string; management: StaffManagement }) {
  const [state, action, pending] = useActionState(activateExistingStaffAction, initial)
  const [selected, setSelected] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const branch = management.branches.find(b => b.id === selected)
  const current = management.staff.find(s => s.profile_id === branch?.current_branch_admin_profile_id)
  return <form action={action} className="mt-4 space-y-3 border-t border-slate-200 pt-4">
    <input type="hidden" name="profileId" value={profileId} />
    <AssignmentFields branches={management.branches} selected={selected} onSelect={setSelected} confirmed={confirmed} onConfirm={setConfirmed} />
    {current && <p className="text-sm font-semibold text-slate-800">Replacing {current.full_name} ({current.email})</p>}
    <button disabled={pending || !selected || Boolean(branch?.current_branch_admin_profile_id && !confirmed)} className={button}>{pending ? 'Saving…' : branch?.current_branch_admin_profile_id ? 'Replace administrator' : 'Activate and assign'}</button>
    <Message state={state} />
  </form>
}

export function StaffManagementWorkspace({ management }: { management: StaffManagement }) {
  const active = management.staff.filter(s => s.is_active)
  const inactive = management.staff.filter(s => !s.is_active)
  return <main className="mx-auto max-w-7xl space-y-8 p-5 sm:p-8">
    <header><h1 className="text-2xl font-bold text-[#17365d]">Staff Management</h1><p className="mt-2 text-slate-600">Staff records are Branch Admin accounts. Accounts are deactivated rather than deleted.</p></header>
    <section aria-label="Staff summary" className="grid gap-3 sm:grid-cols-3">{([['Total Branch Admins', management.counts.total], ['Active', management.counts.active], ['Inactive', management.counts.inactive]] as const).map(([label, value]) => <div key={label} className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"><p className="text-sm text-slate-600">{label}</p><p className="mt-1 text-2xl font-bold text-[#17365d]">{value}</p></div>)}</section>
    <CreateForm management={management} />
    <section aria-labelledby="active-staff-heading" className="rounded-2xl border border-slate-200 bg-white shadow-sm">
      <h2 id="active-staff-heading" className="border-b border-slate-200 p-5 text-lg font-bold text-[#17365d]">Active Branch Admins</h2>
      {active.length === 0 && <p className="p-5 text-slate-600">No active Branch Admins.</p>}
      <div className="divide-y divide-slate-200">{active.map(s => <article key={s.profile_id} className="grid gap-3 p-5 md:grid-cols-[1fr_auto] md:items-start">
        <div><h3 className="font-bold text-slate-900">{s.full_name}</h3><p className="text-sm text-slate-600">{s.email}</p><p className="mt-2 text-sm text-slate-700">Assigned branch: {s.branch_name} ({s.branch_is_active ? 'active' : 'inactive'})</p><p className="text-sm font-semibold text-teal-800">Staff active</p></div>
        {s.branch_is_active ? <p className="max-w-xs text-sm text-slate-600">Replace this administrator or deactivate the branch before deactivating this account.</p> : <DeactivateForm profileId={s.profile_id} />}
      </article>)}</div>
    </section>
    <section aria-labelledby="inactive-staff-heading" className="rounded-2xl border border-slate-200 bg-white shadow-sm">
      <h2 id="inactive-staff-heading" className="border-b border-slate-200 p-5 text-lg font-bold text-[#17365d]">Inactive Branch Admins</h2>
      {inactive.length === 0 && <p className="p-5 text-slate-600">No inactive Branch Admins.</p>}
      <div className="grid gap-4 p-5 lg:grid-cols-2">{inactive.map(s => <article key={s.profile_id} className="rounded-xl border border-slate-200 p-4">
        <h3 className="font-bold text-slate-900">{s.full_name}</h3><p className="text-sm text-slate-600">{s.email}</p><p className="mt-2 text-sm text-slate-700">Stored branch: {s.branch_name}</p><p className="text-sm font-semibold text-slate-600">Staff inactive</p>
        <ReactivateForm profileId={s.profile_id} management={management} />
      </article>)}</div>
    </section>
  </main>
}
