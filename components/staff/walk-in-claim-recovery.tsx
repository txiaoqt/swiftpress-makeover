'use client'

import Image from '@/web/image'
import { useActionState, useRef, useState } from 'react'

import {
  regenerateWalkInClaimCredentialAction,
  type WalkInClaimRecoveryActionState,
} from '../../app/staff/orders/[orderId]/actions'

const initialState: WalkInClaimRecoveryActionState = { status: 'idle', message: '', credential: null }

export function WalkInClaimRecovery({
  orderId, orderReference, generationNumber,
}: { orderId: string; orderReference: string; generationNumber: number }) {
  const [confirming, setConfirming] = useState(false)
  const [confirmed, setConfirmed] = useState(false)
  const inFlight = useRef(false)
  const boundAction = regenerateWalkInClaimCredentialAction.bind(null, orderId, generationNumber)
  const [state, formAction, pending] = useActionState(boundAction, initialState)

  return <section className="rounded-2xl border border-amber-300 bg-white p-5 shadow-sm sm:p-6">
    <h2 className="text-lg font-extrabold text-[#123f5b]">Guest Claim Recovery</h2>
    <p className="mt-2 text-sm text-slate-700">Use this when a Walk-in customer can no longer access the original Guest order, such as after an expired session or closed private browser. Regeneration immediately invalidates the old PIN and QR.</p>
    {state.status === 'success' && state.credential ? <div className="mt-5 rounded-xl border border-emerald-300 bg-emerald-50 p-4" role="status">
      <h3 className="font-extrabold text-emerald-950">New Guest Claim Credential</h3>
      <p className="mt-2 text-sm">Order: <strong>{state.credential.orderReference}</strong></p>
      <p className="text-sm">Generation: <strong>{state.credential.generationNumber}</strong></p>
      <p className="mt-3 text-sm font-bold">PIN</p>
      <p className="select-all font-mono text-3xl font-extrabold tracking-widest text-[#19285f]">{state.credential.token}</p>
      {state.credential.qrDataUrl ? <Image src={state.credential.qrDataUrl} alt="New claim QR code" width={256} height={256} unoptimized className="mt-4 rounded-lg bg-white p-2" /> : <p className="mt-3 text-sm text-amber-900">QR is unavailable. Give the customer the PIN above.</p>}
      <p className="mt-3 text-sm text-emerald-950">The previous claim credential is now invalid. Give this new PIN or QR directly to the customer. Staff will verify it through normal Order Verification.</p>
    </div> : confirming ? <div className="mt-5 rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm">
      <p className="font-bold">Regenerate the claim credential for {orderReference}?</p>
      <p className="mt-1">Current generation: {generationNumber}. The old PIN and QR will stop working immediately.</p>
      <form action={async (formData) => {
        if (inFlight.current) return
        inFlight.current = true
        try { await formAction(formData) } finally { inFlight.current = false }
      }} aria-busy={pending} className="mt-4">
        <label className="flex items-start gap-3">
          <input type="checkbox" name="confirmed" value="yes" checked={confirmed} onChange={(event) => setConfirmed(event.target.checked)} className="mt-1 size-4" />
          <span>I confirmed that the Walk-in customer cannot access the original Guest order and presented the order reference/payment receipt or matching payment details.</span>
        </label>
        <div className="mt-4 flex flex-wrap gap-2">
          <button type="button" disabled={pending} onClick={() => setConfirming(false)} className="min-h-11 rounded-lg border border-slate-400 bg-white px-4 font-bold text-slate-700">Cancel</button>
          <button type="submit" disabled={pending || !confirmed} className="min-h-11 rounded-lg bg-[#315fdc] px-4 font-bold text-white disabled:opacity-60">{pending ? 'Regenerating…' : 'Confirm Regeneration'}</button>
        </div>
      </form>
      {state.status === 'error' ? <p role="alert" className="mt-3 rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-950">{state.message}</p> : null}
    </div> : <button type="button" onClick={() => setConfirming(true)} className="mt-4 min-h-11 rounded-lg bg-[#315fdc] px-4 font-bold text-white">Regenerate Claim Credential</button>}
  </section>
}
