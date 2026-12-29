'use client'

import { useState } from 'react'
import Image from '@/web/image'

export function ClaimTokenCard({ token, qrDataUrl }: { token: string; qrDataUrl: string }) {
  const [visible, setVisible] = useState(false)
  return (
    <section className="min-w-0 rounded-2xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7" aria-labelledby="claim-token-heading">
      <h2 id="claim-token-heading" className="text-xl font-bold">Claim Token</h2>
      <div className="mt-5 flex min-w-0 flex-col items-center gap-5">
        {visible ? <Image src={qrDataUrl} alt="QR code for this order’s claim credential" width={144} height={144} unoptimized className="size-36 shrink-0 rounded-xl bg-white p-2" /> : <div className="flex size-36 shrink-0 items-center justify-center rounded-xl bg-slate-200 text-sm font-semibold text-slate-600">Token hidden</div>}
        <div className="w-full min-w-0 text-center">
          <p className="text-sm font-bold text-[#19285f]">PIN</p>
          <p className="mt-2 break-all font-mono text-2xl font-bold tracking-[0.2em] text-[#19285f] sm:text-3xl">{visible ? token : '••••••'}</p>
          <button type="button" onClick={() => setVisible((current) => !current)} className="mt-4 min-h-11 rounded-lg border border-[#243b81] px-4 text-sm font-semibold text-[#243b81] hover:bg-white">{visible ? 'Hide Token' : 'Show Token'}</button>
        </div>
      </div>
      <p className="mt-5 text-sm text-slate-700">Show this QR code or PIN when picking up your order. It becomes invalid immediately after release.</p>
    </section>
  )
}
