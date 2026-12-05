'use client'

import { useActionState, useRef, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import type { StaffManagement } from '../../lib/super-admin/staff-management'
import { activateExistingStaffAction, createStaffAction, deactivateStaffAction, reconcileStaffOnboardingAction, type StaffActionState } from '../../app/super-admin/staff/actions'
import { SUPER_ADMIN_STAT_CARD_SURFACE, SUPER_ADMIN_STAT_ICON } from './stat-card-styles'
import { StatusBadge as SharedStatusBadge } from './status-badge'

const initial: StaffActionState = { status: 'idle', message: '' }
const field = 'mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal text-slate-950 shadow-sm outline-none transition-colors focus:border-blue-500 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-500'

function SelectChevron() {
  return <span aria-hidden="true" className="pointer-events-none absolute inset-y-0 right-3 flex items-center text-slate-500"><svg viewBox="0 0 20 20" fill="currentColor" className="size-4"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd" /></svg></span>
}

function Message({ state, className = '' }: { state: StaffActionState; className?: string }) {
  if (!state.message) return null
  return <StatusNotice tone={state.status === 'error' ? 'error' : state.status === 'reconcile' ? 'warning' : 'success'} className={`text-xs font-semibold ${className}`}>{state.message}</StatusNotice>
}

function StatusBadge({ status, classification }: { status: StaffManagement['staff'][number]['operational_status']; classification?: StaffManagement['staff'][number]['onboarding_classification'] }) {
  const label = status === 'active' ? classification === 'completed' || classification === 'legacy_confirmed' ? 'Active' : 'Operational access' : status === 'inactive' ? 'Inactive' : status === 'pending_invitation' ? 'Pending Invitation' : status === 'pending_setup' ? 'Pending Setup' : 'Status unverified'
  return <SharedStatusBadge tone={status === 'active' && classification !== 'legacy_unresolved' ? 'teal' : 'slate'} dot>{classification === 'legacy_unresolved' && status === 'active' ? 'Onboarding unresolved' : label}</SharedStatusBadge>
}

function OnboardingReconciliation({ staff }: { staff: StaffManagement['staff'][number] }) {
  const [state, action, pending] = useActionState(reconcileStaffOnboardingAction, initial)
  const dialogRef = useRef<HTMLDialogElement>(null)
  const [open, setOpen] = useState(false)
  if (!staff.is_active || !['legacy_unresolved', 'pending_invitation', 'pending_setup'].includes(staff.onboarding_classification ?? '')) return null
  return <div className="min-w-0"><button type="button" className="min-h-9 rounded px-3 text-sm font-semibold text-teal-800 underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700" onClick={() => { setOpen(true); dialogRef.current?.showModal() }}>Review / recover onboarding</button>
    <dialog ref={dialogRef} aria-labelledby={`recover-staff-${staff.profile_id}`} onClose={() => setOpen(false)} onCancel={event => { if (pending) event.preventDefault() }} className="m-auto max-h-[calc(100dvh-2rem)] w-[min(32rem,calc(100%-2rem))] overflow-y-auto rounded-xl border-0 bg-white p-5 text-left shadow-2xl backdrop:bg-slate-950/60">
    {open ? <><h2 id={`recover-staff-${staff.profile_id}`} className="text-lg font-bold text-[#19285f]">Review onboarding: {staff.full_name}</h2>
    <p className="my-2 text-xs leading-5 text-slate-600">Recovery suspends access until onboarding finishes. Legacy confirmation requires historical evidence.</p>
    {state.recoveryLink ? <div><p className="text-xs font-semibold">Private one-use recovery link. Deliver only to this administrator; do not publish it.</p><textarea readOnly aria-label="Private staff recovery link" className={`${field} h-24`} value={state.recoveryLink}/></div> : <form action={action} className="space-y-3">
      <input type="hidden" name="profileId" value={staff.profile_id}/><input type="hidden" name="branchId" value={staff.branch_id}/><input type="hidden" name="expectedOnboarding" value={JSON.stringify(staff.onboarding_record)}/>
      <label className="block text-xs font-semibold">Action<select name="mode" className={`order-select ${field}`} disabled={pending}><option value="recover">Issue same-account recovery link</option>{staff.onboarding_classification === 'legacy_unresolved' ? <option value="confirm_legacy">Confirm established legacy access</option> : null}</select></label>
      <label className="block text-xs font-semibold">Historical evidence or recovery reason<textarea className={`${field} min-h-24 py-2`} name="evidence" maxLength={2000} required disabled={pending}/></label>
      <label className="flex gap-2 text-xs leading-5"><input type="checkbox" name="confirmation" value="yes" required disabled={pending}/>I verified this administrator and authorize this reconciliation.</label>
      <button disabled={pending || state.status === 'reconcile'} className="min-h-11 rounded-lg border border-teal-700 px-3 font-semibold text-teal-800 disabled:opacity-50">{pending ? 'Reconciling…' : 'Authorize reconciliation'}</button>
    </form>}<Message state={state}/>
    <button type="button" disabled={pending} onClick={() => dialogRef.current?.close()} className="mt-4 min-h-11 rounded-lg border border-slate-300 px-4 font-semibold disabled:opacity-50">Close</button></> : null}
  </dialog></div>
}

function MetricIcon({ kind }: { kind: 'total' | 'active' | 'inactive' | 'pending' }) {
  const paths = {
    total: <><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></>,
    active: <><circle cx="12" cy="12" r="9"/><path d="m8 12 2.5 2.5L16 9"/></>,
    pending: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
    inactive: <><circle cx="12" cy="12" r="9"/><path d="M8 12h8"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-6 fill-none stroke-current stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round">{paths[kind]}</svg>
}

function AssignmentFields({ branches, staff, selected, onSelect, confirmed, onConfirm, replacementTitle = 'This branch already has an administrator' }: {
  branches: StaffManagement['branches']; staff: StaffManagement['staff']; selected: string; onSelect: (value: string) => void;
  confirmed: boolean; onConfirm: (value: boolean) => void; replacementTitle?: string
}) {
  const branch = branches.find(b => b.id === selected)
  const current = branch?.current_branch_admin_profile_id ?? null
  const currentAdmin = staff.find(member => member.profile_id === current)
  return <>
    <label className="block text-sm font-semibold text-slate-700">Target branch<span className="relative mt-2 block"><select name="branchId" required value={selected} onChange={e => { onSelect(e.target.value); onConfirm(false) }} className={`${field} !mt-0 appearance-none pr-10`}><option value="">Select a branch</option>{branches.map(b => <option value={b.id} key={b.id}>{b.name} ({b.is_active ? 'active' : 'inactive'})</option>)}</select><SelectChevron /></span></label>
    <input type="hidden" name="expectedCurrentAdminId" value={current ?? ''}/>
    {branch ? <div className={`mt-3 w-full rounded-xl border px-4 py-3 text-sm ${current ? 'border-amber-200 bg-amber-50/70 text-amber-950' : 'border-blue-100 bg-blue-50 text-blue-900'}`}>{current ? <><div className="flex items-start gap-3"><svg aria-hidden="true" viewBox="0 0 24 24" className="mt-0.5 size-5 shrink-0 fill-none stroke-amber-700 stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="M10.3 3.7 2.2 18a2 2 0 0 0 1.7 3h16.2a2 2 0 0 0 1.7-3L13.7 3.7a2 2 0 0 0-3.4 0Z"/><path d="M12 9v4m0 4h.01"/></svg><div className="min-w-0"><p className="font-bold">{replacementTitle}</p>{currentAdmin ? <div className="mt-2.5"><p className="text-xs font-bold uppercase tracking-wider text-amber-800">Current administrator</p><p className="mt-1 font-semibold leading-5">{currentAdmin.full_name}</p><p className="break-all leading-5 text-amber-900">{currentAdmin.email}</p></div> : null}<p className="mt-2.5 max-w-2xl leading-6 text-amber-900">Assigning someone new will remove this administrator&apos;s access, but their account and history will remain.</p><label className="mt-2.5 flex cursor-pointer items-start gap-3 font-semibold leading-5"><input type="checkbox" name="confirmation" value="replace" checked={confirmed} onChange={e => onConfirm(e.target.checked)} className="mt-0.5 size-4 shrink-0 rounded border-amber-400 accent-amber-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-amber-700 focus-visible:ring-offset-2"/><span>I understand and want to replace the current administrator</span></label></div></div></> : <p>This assigns an administrator. The branch will not activate automatically.</p>}</div> : null}
  </>
}

function CreateForm({ management, open, state, action, pending, selected, setSelected, confirmed, setConfirmed, formRef }: {
  management: StaffManagement; open: boolean; state: StaffActionState; action: (payload: FormData) => void; pending: boolean;
  selected: string; setSelected: (value: string) => void; confirmed: boolean; setConfirmed: (value: boolean) => void;
  formRef: React.RefObject<HTMLFormElement | null>
}) {
  const branch = management.branches.find(b => b.id === selected)
  return <section id="assign-admin-panel" aria-labelledby="create-staff-heading" hidden={!open} className="rounded-xl border border-slate-200 bg-white shadow-sm"><div className="px-5 pb-2 pt-5 sm:px-6"><h2 id="create-staff-heading" className="text-xl font-extrabold text-[#19285f]">Create and assign Branch Admin</h2><p className="mt-1 text-sm leading-6 text-slate-500">Create an account and assign the administrator to a branch.</p></div><form ref={formRef} action={action} className="grid gap-x-5 gap-y-4 px-5 pb-5 pt-3 sm:grid-cols-2 sm:px-6 sm:pb-6"><div className="sm:col-span-2"><AssignmentFields branches={management.branches} staff={management.staff} selected={selected} onSelect={setSelected} confirmed={confirmed} onConfirm={setConfirmed}/></div><h3 className="pt-1 text-sm font-bold text-[#19285f] sm:col-span-2">Administrator details</h3><label className="block text-sm font-semibold text-slate-700">Full name<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg><input name="fullName" required maxLength={200} autoComplete="name" placeholder="Enter full name" className={`${field} mt-0 pl-10 font-normal placeholder:font-normal placeholder:text-slate-400`}/></span></label><label className="block text-sm font-semibold text-slate-700">Email address<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m4 7 8 6 8-6"/></svg><input name="email" type="email" required maxLength={320} autoComplete="email" placeholder="Enter email address" className={`${field} mt-0 pl-10 font-normal placeholder:font-normal placeholder:text-slate-400`}/></span></label><Message state={state} className="sm:col-span-2"/><div className="flex flex-col gap-4 pt-1 sm:col-span-2 sm:flex-row sm:flex-wrap sm:items-center"><p className="inline-flex w-fit max-w-full items-start gap-2 rounded-lg border border-blue-100 bg-blue-50 px-3 py-2 text-sm font-normal leading-5 text-slate-700 sm:whitespace-nowrap"><svg aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-blue-700" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.75"><circle cx="12" cy="12" r="9"/><path strokeLinecap="round" d="M12 11v5m0-8h.01"/></svg><span>An invitation will be sent to the administrator&apos;s email address.</span></p><button disabled={pending || !selected || Boolean(branch?.current_branch_admin_profile_id && !confirmed)} className="min-h-11 self-start rounded-lg bg-teal-700 px-5 font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600 sm:ml-auto sm:self-auto">{pending ? 'Saving…' : 'Assign & invite'}</button></div></form></section>
}

function DeactivateForm({ profileId, staffName, branchIsActive }: { profileId: string; staffName: string; branchIsActive: boolean }) {
  const [state, action, pending] = useActionState(deactivateStaffAction, initial)
  const dialogRef = useRef<HTMLDialogElement>(null)
  return <div className="min-w-0"><button type="button" onClick={() => dialogRef.current?.showModal()} disabled={pending} className="min-h-9 rounded-lg border border-red-200 bg-white px-3 text-sm font-semibold text-red-700 outline-none transition-colors hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 disabled:opacity-50">{pending ? 'Saving…' : 'Deactivate'}</button><dialog ref={dialogRef} aria-labelledby={`deactivate-staff-${profileId}`} className="m-auto w-[min(26rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-6"><h2 id={`deactivate-staff-${profileId}`} className="text-center text-lg font-extrabold text-slate-950">Deactivate {staffName}?</h2><p className="mt-2 text-center text-sm leading-6 text-slate-600">{branchIsActive ? 'Replace this administrator or deactivate their branch in Branch Management first.' : 'Their staff authority will be deactivated. Their Auth account and history remain.'}</p></div><div className="grid grid-cols-2 border-t border-slate-200"><form method="dialog" className="border-r border-slate-200"><button className="min-h-14 w-full font-semibold text-slate-600 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-700">Cancel</button></form>{!branchIsActive ? <form action={action} onSubmit={() => dialogRef.current?.close()}><input type="hidden" name="profileId" value={profileId}/><input type="hidden" name="confirmation" value="deactivate"/><button disabled={pending} className="min-h-14 w-full font-semibold text-red-700 outline-none hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-red-700 disabled:opacity-50">Deactivate admin</button></form> : null}</div></dialog><Message state={state}/></div>
}

function ReactivateForm({ staff, management }: { staff: StaffManagement['staff'][number]; management: StaffManagement }) {
  const [state, action, pending] = useActionState(activateExistingStaffAction, initial)
  const [selected, setSelected] = useState('')
  const [confirmed, setConfirmed] = useState(false)
  const dialogRef = useRef<HTMLDialogElement>(null)
  const branch = management.branches.find(b => b.id === selected)
  return <div><button type="button" onClick={() => dialogRef.current?.showModal()} disabled={pending} className="min-h-10 rounded-lg border border-blue-200 bg-white px-4 text-sm font-semibold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-50">{pending ? 'Saving…' : 'Activate / Assign'}</button><dialog ref={dialogRef} aria-labelledby={`activate-staff-${staff.profile_id}`} className="m-auto w-[min(32rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="border-b border-slate-200 p-5"><h2 id={`activate-staff-${staff.profile_id}`} className="text-xl font-extrabold text-[#19285f]">Activate and assign {staff.full_name}</h2><p className="mt-1 text-sm leading-6 text-slate-500">Choose the branch this existing administrator should serve.</p></div><form action={action} className="space-y-4 p-5"><input type="hidden" name="profileId" value={staff.profile_id}/><AssignmentFields branches={management.branches} staff={management.staff} selected={selected} onSelect={setSelected} confirmed={confirmed} onConfirm={setConfirmed} replacementTitle="Administrator replacement required"/><Message state={state}/><div className="flex flex-col-reverse gap-3 border-t border-slate-200 pt-4 sm:flex-row sm:justify-end"><button type="button" onClick={() => dialogRef.current?.close()} className="min-h-11 rounded-lg border border-slate-300 bg-white px-4 font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700">Cancel</button><button disabled={pending || !selected || Boolean(branch?.current_branch_admin_profile_id && !confirmed)} className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white outline-none hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-50">{pending ? 'Saving…' : branch?.current_branch_admin_profile_id ? 'Replace administrator' : 'Activate and assign'}</button></div></form></dialog></div>
}

export function StaffManagementWorkspace({ management, shopName }: { shopName: string; management: StaffManagement }) {
  const [createState, createAction, createPending] = useActionState(createStaffAction, initial)
  const [assignOpen, setAssignOpen] = useState(false)
  const [selectedBranch, setSelectedBranch] = useState('')
  const [replacementConfirmed, setReplacementConfirmed] = useState(false)
  const assignFormRef = useRef<HTMLFormElement>(null)
  const toggleAssignForm = () => {
    if (assignOpen) {
      if (createPending) return
      assignFormRef.current?.reset()
      setSelectedBranch('')
      setReplacementConfirmed(false)
    }
    setAssignOpen(open => !open)
  }
  const metrics = [
    { label: 'Total Branch Admins', value: management.counts.total, kind: 'total' as const, rail: 'bg-blue-600', icon: 'bg-blue-50 text-blue-700 ring-blue-100 group-hover:bg-blue-100 group-hover:ring-blue-200' },
    { label: 'Operational access', value: management.counts.active, kind: 'active' as const, rail: 'bg-emerald-600', icon: 'bg-emerald-50 text-emerald-700 ring-emerald-100 group-hover:bg-emerald-100 group-hover:ring-emerald-200' },
    ...(management.counts.pending === undefined ? [] : [{ label: 'Pending / unverified', value: management.counts.pending, kind: 'pending' as const, rail: 'bg-amber-500', icon: 'bg-amber-50 text-amber-700 ring-amber-100' }]),
    ...(management.staff.some(staff => staff.onboarding_classification !== undefined) ? [{ label: 'Legacy onboarding review', value: management.staff.filter(staff => staff.onboarding_classification === 'legacy_unresolved').length, kind: 'pending' as const, rail: 'bg-amber-500', icon: 'bg-amber-50 text-amber-700 ring-amber-100' }] : []),
    { label: 'Inactive', value: management.counts.inactive, kind: 'inactive' as const, rail: 'bg-slate-400', icon: 'bg-slate-100 text-slate-600 ring-slate-200 group-hover:bg-slate-200 group-hover:ring-slate-300' },
  ]
  return <main className="px-4 py-6 sm:px-6 lg:px-8 lg:py-8"><div className="mx-auto max-w-[90rem] space-y-5"><header className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Staff Management</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Manage Branch Admin accounts and their {shopName} branch assignments.</p></div><button type="button" onClick={toggleAssignForm} disabled={assignOpen && createPending} aria-expanded={assignOpen} aria-controls="assign-admin-panel" className={`inline-flex min-h-11 shrink-0 items-center justify-center gap-2 self-start rounded-lg border px-5 text-sm font-bold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:self-auto ${assignOpen ? 'border-blue-200 bg-white text-[#1f3177] hover:bg-blue-50' : 'border-transparent bg-[#315fdc] text-white hover:bg-[#284fc0]'}`}><svg aria-hidden="true" viewBox="0 0 20 20" className="size-4 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round">{assignOpen ? <path d="m5 5 10 10M15 5 5 15"/> : <path d="M10 4v12M4 10h12"/>}</svg>{assignOpen ? 'Close form' : 'Assign Admin'}</button></header>
    <section aria-label="Staff summary" className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{metrics.map(metric => <div key={metric.label} className={`${SUPER_ADMIN_STAT_CARD_SURFACE} min-h-32 px-5 py-4`}><div className="flex items-start justify-between gap-3"><div className="flex min-w-0 items-center gap-2.5"><span aria-hidden="true" className={`h-6 w-1 shrink-0 rounded-full ${metric.rail}`}/><span className="text-sm font-semibold text-slate-600">{metric.label}</span></div><span aria-hidden="true" className={`grid size-11 place-items-center rounded-xl ${SUPER_ADMIN_STAT_ICON} ${metric.icon}`}><MetricIcon kind={metric.kind}/></span></div><span className="mt-3 block text-3xl font-extrabold tabular-nums text-[#1f3177]">{metric.value}</span></div>)}</section>
    <CreateForm management={management} open={assignOpen} state={createState} action={createAction} pending={createPending} selected={selectedBranch} setSelected={setSelectedBranch} confirmed={replacementConfirmed} setConfirmed={setReplacementConfirmed} formRef={assignFormRef}/>
    <section aria-labelledby="staff-heading" className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="border-b border-slate-200 px-5 py-4"><h2 id="staff-heading" className="text-xl font-extrabold text-[#19285f]">Branch Admins</h2><p className="mt-1 text-sm leading-6 text-slate-500">Current Branch Admin accounts, assignments, and account status.</p></div>{management.staff.length ? <div className="overflow-x-auto"><table className="w-full min-w-[60rem] text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-600"><tr><th scope="col" className="px-5 py-3 font-bold">Admin</th><th scope="col" className="px-5 py-3 font-bold">Branch</th><th scope="col" className="px-5 py-3 font-bold">Status</th><th scope="col" className="px-5 py-3 text-right font-bold">Action</th></tr></thead><tbody className="divide-y divide-slate-200">{management.staff.map(staff => <tr key={staff.profile_id} className="align-top transition-colors hover:bg-slate-50/60"><th scope="row" className="px-5 py-4"><span className="block font-extrabold text-[#19285f]">{staff.full_name}</span><span className="mt-1 block font-normal text-slate-500">{staff.email ?? 'Identity temporarily unavailable'}</span></th><td className="px-5 py-4"><span className="block font-semibold text-slate-700">{staff.branch_name}</span><span className="mt-1 block text-xs text-slate-500">Branch {staff.branch_is_active ? 'active' : 'inactive'}</span></td><td className="px-5 py-4"><StatusBadge status={staff.operational_status} classification={staff.onboarding_classification}/></td><td className="px-5 py-4 text-right"><div className="inline-flex max-w-sm flex-nowrap items-center justify-end gap-x-2 gap-y-1 whitespace-nowrap text-right">{staff.is_active ? <DeactivateForm profileId={staff.profile_id} staffName={staff.full_name} branchIsActive={staff.branch_is_active}/> : <ReactivateForm staff={staff} management={management}/>}<OnboardingReconciliation staff={staff}/></div></td></tr>)}</tbody></table></div> : <div className="grid min-h-52 place-items-center px-5 py-10 text-center"><div><span aria-hidden="true" className="mx-auto grid size-12 place-items-center rounded-xl bg-blue-50 text-blue-700"><MetricIcon kind="total"/></span><p className="mt-3 font-semibold text-slate-700">No Branch Admin accounts yet.</p><p className="mt-1 text-sm text-slate-500">Use Assign Admin to create and assign the first administrator.</p></div></div>}</section>
  </div></main>
}
