'use client'

import { useState } from 'react'
import Image from 'next/image'

export function ClaimTokenCard({ token, qrDataUrl }: { token: string; qrDataUrl: string }) {
  const [visible, setVisible] = useState(false)
  return (
    <section className="rounded-2xl border border-[#d8def1] bg-[#edf0ff] p-5 sm:p-7" aria-labelledby="claim-token-heading">
      <h2 id="claim-token-heading" className="text-xl font-bold">Claim Token</h2>
      <div className="mt-5 flex flex-col items-center gap-5 sm:flex-row">
        {visible ? <Image src={qrDataUrl} alt="QR code for this order’s claim credential" width={144} height={144} unoptimized className="size-36 rounded-xl bg-white p-2" /> : <div className="flex size-36 items-center justify-center rounded-xl bg-slate-200 text-sm font-semibold text-slate-600">Token hidden</div>}
        <div>
          <p className="text-sm font-bold text-[#19285f]">PIN</p>
          <p className="mt-2 font-mono text-3xl font-bold tracking-[0.3em] text-[#19285f]">{visible ? token : '••••••'}</p>
          <button type="button" onClick={() => setVisible((current) => !current)} className="mt-4 min-h-11 rounded-lg border border-[#243b81] px-4 text-sm font-semibold text-[#243b81] hover:bg-white">{visible ? 'Hide Token' : 'Show Token'}</button>
        </div>
      </div>
      <p className="mt-5 text-sm text-slate-700">Show this QR code or PIN when picking up your order. It becomes invalid immediately after release.</p>
    </section>
  )
}
