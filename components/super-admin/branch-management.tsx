'use client'

import { useActionState, useRef, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import type { BranchManagement } from '../../lib/super-admin/branch-management'
import { activateBranchAction, createBranchAction, deactivateBranchAction, type BranchActionState } from '../../app/super-admin/branches/actions'
import { StatusBadge as SharedStatusBadge } from './status-badge'

const initial: BranchActionState = { status: 'idle', message: '' }

function branchNoticeTone(status: BranchActionState['status']): 'error' | 'warning' | 'success' {
  if (status === 'error') return 'error'
  if (status === 'reconcile') return 'warning'
  return 'success'
}
const field = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 pl-10 font-normal text-slate-950 shadow-sm outline-none transition-colors placeholder:font-normal placeholder:text-slate-400 focus:border-blue-500 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-500'

function StatusBadge({ active }: { active: boolean }) {
  return <SharedStatusBadge tone={active ? 'teal' : 'slate'} dot>{active ? 'Active' : 'Inactive'}</SharedStatusBadge>
}

function StatusForm({ branchId, branchName, active }: { branchId: string; branchName: string; active: boolean }) {
  const [state, action, pending] = useActionState(active ? deactivateBranchAction : activateBranchAction, initial)
  const dialogRef = useRef<HTMLDialogElement>(null)
  return <div className="space-y-2">
    {active ? <>
      <button type="button" onClick={() => dialogRef.current?.showModal()} disabled={pending} className="min-h-10 rounded-lg border border-red-200 bg-white px-4 text-sm font-semibold text-red-700 outline-none transition-colors hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 disabled:opacity-50">{pending ? 'Saving…' : 'Deactivate'}</button>
      <dialog ref={dialogRef} aria-labelledby={`deactivate-title-${branchId}`} className="m-auto w-[min(26rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
        <div className="p-6"><span aria-hidden="true" className="mx-auto grid size-11 place-items-center rounded-full bg-red-50 text-red-700"><svg viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M12 9v4M12 17h.01"/><path d="M10.3 3.8 2.4 18a2 2 0 0 0 1.75 3h15.7a2 2 0 0 0 1.75-3L13.7 3.8a2 2 0 0 0-3.4 0Z"/></svg></span><h2 id={`deactivate-title-${branchId}`} className="mt-4 text-center text-lg font-extrabold text-slate-950">Deactivate {branchName}?</h2><p className="mt-2 text-center text-sm leading-6 text-slate-600">This branch will become inactive. You can activate it again using the existing branch action.</p></div>
        <div className="grid grid-cols-2 border-t border-slate-200"><form method="dialog" className="border-r border-slate-200"><button className="min-h-14 w-full font-semibold text-slate-600 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-700">Cancel</button></form><form action={action} onSubmit={() => dialogRef.current?.close()}><input type="hidden" name="branchId" value={branchId}/><input type="hidden" name="confirmation" value="deactivate"/><button disabled={pending} className="min-h-14 w-full font-semibold text-red-700 outline-none hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-red-700 disabled:opacity-50">Deactivate branch</button></form></div>
      </dialog>
    </> : <form action={action}><input type="hidden" name="branchId" value={branchId}/><button disabled={pending} className="min-h-10 rounded-lg border border-blue-200 bg-white px-4 text-sm font-semibold text-blue-700 outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-50">{pending ? 'Saving…' : 'Activate'}</button></form>}
    {state.message ? <StatusNotice tone={branchNoticeTone(state.status)} className="max-w-44 text-xs">{state.message}</StatusNotice> : null}
  </div>
}

export function BranchManagementWorkspace({ management, shopName }: { shopName: string; management: BranchManagement }) {
  const [state, action, pending] = useActionState(createBranchAction, initial)
  const [createOpen, setCreateOpen] = useState(false)
  const createFormRef = useRef<HTMLFormElement>(null)
  const toggleCreateForm = () => {
    if (createOpen) {
      if (pending) return
      createFormRef.current?.reset()
    }
    setCreateOpen(open => !open)
  }
  return <main className="px-4 py-6 sm:px-6 lg:px-8 lg:py-8"><div className="mx-auto max-w-[90rem] space-y-5">
    <header className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"><div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Branch Management</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Manage {shopName} branch locations and their activation status.</p><p className="mt-2 text-sm font-semibold text-slate-500"><span className="tabular-nums text-slate-700">{management.counts.total}</span> branches <span aria-hidden="true">·</span> <span className="tabular-nums text-teal-700">{management.counts.active}</span> active <span aria-hidden="true">·</span> <span className="tabular-nums text-slate-700">{management.counts.inactive}</span> inactive</p></div><button type="button" onClick={toggleCreateForm} disabled={createOpen && pending} aria-expanded={createOpen} aria-controls="create-branch-panel" className={`inline-flex min-h-11 shrink-0 items-center justify-center gap-2 self-start rounded-lg border px-5 text-sm font-bold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:self-auto ${createOpen ? 'border-blue-200 bg-white text-[#1f3177] hover:bg-blue-50' : 'border-transparent bg-[#315fdc] text-white hover:bg-[#284fc0]'}`}><svg aria-hidden="true" viewBox="0 0 20 20" className="size-4 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round">{createOpen ? <path d="m5 5 10 10M15 5 5 15"/> : <path d="M10 4v12M4 10h12"/>}</svg>{createOpen ? 'Close form' : 'Create branch'}</button></header>
    <section id="create-branch-panel" aria-labelledby="create-heading" hidden={!createOpen} className="rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="px-5 pb-2 pt-5 sm:px-6"><h2 id="create-heading" className="text-xl font-extrabold text-[#19285f]">Create branch</h2><p className="mt-1 text-sm leading-6 text-slate-500">Add a new branch and assign its initial Branch Admin.</p></div>
      <form ref={createFormRef} action={action} className="space-y-5 px-5 pb-5 pt-3 sm:px-6 sm:pb-6">
        <div className="grid gap-4 sm:grid-cols-2"><label className="block text-sm font-semibold text-slate-700">Branch name<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><path d="M3 21h18M5 21V8l7-5 7 5v13M9 21v-6h6v6"/><path d="M9 10h.01M15 10h.01"/></svg><input name="name" type="text" required maxLength={200} placeholder="Enter branch name" className={field}/></span></label><label className="block text-sm font-semibold text-slate-700">Branch address<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><path d="M20 10c0 5-8 11-8 11S4 15 4 10a8 8 0 1 1 16 0Z"/><circle cx="12" cy="10" r="2.5"/></svg><input name="address" type="text" required maxLength={1000} placeholder="Enter branch address" className={field}/></span></label></div>
        <fieldset><legend className="text-sm font-extrabold text-[#19285f]">Initial Branch Admin</legend><p className="mt-1 text-sm leading-6 text-slate-500">The administrator will receive an email invitation.</p><div className="mt-3 grid gap-4 sm:grid-cols-2"><label className="block text-sm font-semibold text-slate-700">Full name<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg><input name="fullName" type="text" required maxLength={200} autoComplete="name" placeholder="Enter full name" className={field}/></span></label><label className="block text-sm font-semibold text-slate-700">Email address<span className="relative mt-2 block"><svg aria-hidden="true" viewBox="0 0 24 24" className="pointer-events-none absolute left-3 top-1/2 size-5 -translate-y-1/2 fill-none stroke-slate-400 stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m4 7 8 6 8-6"/></svg><input name="email" type="email" required maxLength={320} autoComplete="email" placeholder="Enter email address" className={field}/></span></label></div></fieldset>
        {state.message ? <StatusNotice tone={branchNoticeTone(state.status)} className="font-semibold">{state.message}</StatusNotice> : null}
        <div className="flex flex-col gap-4 pt-1 sm:flex-row sm:flex-wrap sm:items-center"><p className="inline-flex w-fit max-w-full items-start gap-2 rounded-lg border border-blue-100 bg-blue-50 px-3 py-2 text-sm font-normal leading-5 text-slate-700"><svg aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-blue-700" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.75"><circle cx="12" cy="12" r="9"/><path strokeLinecap="round" d="M12 11v5m0-8h.01"/></svg><span>New branches remain inactive until activated.</span></p><button disabled={pending} className="min-h-11 self-start rounded-lg bg-teal-700 px-5 font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600 sm:ml-auto sm:self-auto">{pending ? 'Creating…' : 'Create branch'}</button></div>
      </form>
    </section>
    <section aria-labelledby="branches-heading" className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="border-b border-slate-200 px-5 py-4"><h2 id="branches-heading" className="text-xl font-extrabold text-[#19285f]">All branches</h2><p className="mt-1 text-sm leading-6 text-slate-500">Current {shopName} locations, assigned administrators, and activation status.</p></div>
      {management.branches.length ? <div className="overflow-x-auto"><table className="w-full min-w-[58rem] text-left text-sm"><thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-600"><tr><th scope="col" className="px-5 py-3 font-bold">Branch</th><th scope="col" className="px-5 py-3 font-bold">Address</th><th scope="col" className="px-5 py-3 font-bold">Branch Admin</th><th scope="col" className="px-5 py-3 font-bold">Status</th><th scope="col" className="px-5 py-3 text-right font-bold">Action</th></tr></thead><tbody className="divide-y divide-slate-200">{management.branches.map((branch) => <tr key={branch.id} className="align-top transition-colors hover:bg-slate-50/60"><th scope="row" className="px-5 py-4 font-extrabold text-[#19285f]">{branch.name}</th><td className="max-w-md px-5 py-4 leading-6 text-slate-600">{branch.address}</td><td className={`px-5 py-4 ${branch.branch_admin ? 'font-semibold text-slate-700' : 'text-slate-500'}`}>{branch.branch_admin?.full_name ?? 'No active Branch Admin'}</td><td className="px-5 py-4"><StatusBadge active={branch.is_active}/></td><td className="px-5 py-4 text-right"><div className="inline-block text-left"><StatusForm branchId={branch.id} branchName={branch.name} active={branch.is_active}/></div></td></tr>)}</tbody></table></div> : <div className="grid min-h-52 place-items-center px-5 py-10 text-center"><div><span aria-hidden="true" className="mx-auto grid size-12 place-items-center rounded-xl bg-blue-50 text-blue-700"><svg viewBox="0 0 24 24" className="size-6 fill-none stroke-current stroke-[1.7]" strokeLinecap="round" strokeLinejoin="round"><path d="M3 21h18M5 21V8l7-5 7 5v13M9 21v-6h6v6"/><path d="M9 10h.01M15 10h.01"/></svg></span><p className="mt-3 font-semibold text-slate-700">No branches yet.</p><p className="mt-1 text-sm text-slate-500">Use Create branch to add the first {shopName} location.</p></div></div>}
    </section>
  </div>
  </main>
}
