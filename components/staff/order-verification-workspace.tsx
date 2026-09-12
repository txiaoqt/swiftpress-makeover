'use client'

import Link from 'next/link'
import { useCallback, useEffect, useId, useRef, useState, useTransition } from 'react'
import type { Html5Qrcode } from 'html5-qrcode'

import { matchClaimOrderAction, verifyAndReleaseOrderAction, type ClaimInput, type ClaimMode, type MatchedClaimOrder } from '../../app/staff/order-verification/actions'

function paymentMethod(value: string) {
  return value.split('_').map((part) => part.toUpperCase()).join(' ')
}
function money(value: number) {
  return new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' }).format(value)
}

export function OrderVerificationWorkspace({ branchName }: { branchName: string }) {
  const scannerElementId = `claim-scanner-${useId().replaceAll(':', '')}`
  const [mode, setMode] = useState<ClaimMode>('qr')
  const [qrPayload, setQrPayload] = useState('')
  const [pin, setPin] = useState('')
  const [matched, setMatched] = useState<MatchedClaimOrder | null>(null)
  const [error, setError] = useState('')
  const [inventoryHelp, setInventoryHelp] = useState(false)
  const [releasedReference, setReleasedReference] = useState('')
  const [cameraMessage, setCameraMessage] = useState('')
  const [cameraActive, setCameraActive] = useState(false)
  const [pending, startTransition] = useTransition()
  const scannerRef = useRef<Html5Qrcode | null>(null)
  const credentialRevisionRef = useRef(0)

  const invalidateMatch = useCallback(() => {
    credentialRevisionRef.current += 1
    setMatched(null)
    setError('')
    setInventoryHelp(false)
  }, [])

  const stopCamera = useCallback(async () => {
    const scanner = scannerRef.current
    scannerRef.current = null
    if (scanner) {
      try {
        if (scanner.isScanning) await scanner.stop()
      } catch {
        // Resource cleanup remains best-effort after browser/device teardown.
      }
      try { scanner.clear() } catch {}
    }
    setCameraActive(false)
  }, [])

  useEffect(() => () => { void stopCamera() }, [stopCamera])

  const reset = useCallback(() => {
    void stopCamera()
    setQrPayload('')
    setPin('')
    invalidateMatch()
    setReleasedReference('')
    setCameraMessage('')
  }, [invalidateMatch, stopCamera])

  const switchMode = (next: ClaimMode) => {
    void stopCamera()
    setMode(next)
    setQrPayload('')
    setPin('')
    invalidateMatch()
    setCameraMessage('')
  }

  const currentInput = (): ClaimInput => mode === 'qr' ? { mode, qrPayload } : { mode, pin }

  const verifyClaim = () => {
    const input = currentInput()
    const revision = credentialRevisionRef.current
    setError('')
    setInventoryHelp(false)
    startTransition(async () => {
      const result = await matchClaimOrderAction(input)
      if (revision !== credentialRevisionRef.current) return
      if (result.ok) {
        setMatched(result.order)
        await stopCamera()
      } else {
        setMatched(null)
        setError(result.error)
      }
    })
  }

  const release = () => {
    if (!matched) return
    const input = currentInput()
    const expectedOrderId = matched.id
    const revision = credentialRevisionRef.current
    setError('')
    setInventoryHelp(false)
    startTransition(async () => {
      const result = await verifyAndReleaseOrderAction(input, expectedOrderId)
      if (revision !== credentialRevisionRef.current) return
      if (result.ok) {
        await stopCamera()
        setQrPayload('')
        setPin('')
        setMatched(null)
        setReleasedReference(result.orderReference)
      } else {
        setError(result.error)
        setInventoryHelp(result.inventoryHelp === true)
      }
    })
  }

  const startCamera = async () => {
    invalidateMatch()
    setCameraMessage('')
    await stopCamera()
    if (!navigator.mediaDevices?.getUserMedia) {
      setCameraMessage('A camera is unavailable in this browser. Enter the QR data manually below.')
      return
    }
    try {
      const { Html5Qrcode, Html5QrcodeSupportedFormats } = await import('html5-qrcode')
      const scanner = new Html5Qrcode(scannerElementId, {
        formatsToSupport: [Html5QrcodeSupportedFormats.QR_CODE],
        useBarCodeDetectorIfSupported: true,
        verbose: false,
      })
      scannerRef.current = scanner
      await scanner.start(
        { facingMode: { ideal: 'environment' } },
        { fps: 10, qrbox: (width, height) => ({ width: Math.min(280, width * 0.7), height: Math.min(280, height * 0.7) }) },
        (decodedText) => {
          setQrPayload(decodedText)
          invalidateMatch()
          setCameraMessage('QR captured. Verify the claim to continue.')
          void stopCamera()
        },
        () => undefined,
      )
      setCameraActive(true)
    } catch (cameraError) {
      await stopCamera()
      const message = cameraError instanceof Error ? cameraError.message.toLowerCase() : String(cameraError).toLowerCase()
      setCameraMessage(message.includes('permission') || message.includes('notallowed')
        ? 'Camera permission was denied. Allow camera access or enter the QR data manually.'
        : 'The camera is unavailable. Check that it is connected and not being used by another app, or enter the QR data manually.')
    }
  }

  if (releasedReference) return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-12"><div className="mx-auto max-w-5xl">
    <Link href="/staff/orders" className="font-bold text-blue-600 hover:underline">← Return to Orders</Link>
    <section className="mt-8 rounded-2xl border border-emerald-200 bg-[#e7f7f2] px-6 py-12 text-center shadow-sm" aria-live="polite"><div className="mx-auto grid size-16 place-items-center rounded-full bg-emerald-700 text-4xl text-white">✓</div><h1 className="mt-5 text-3xl font-extrabold text-slate-950">Order Released!</h1><p className="mt-3 text-slate-700">{releasedReference} has been securely verified and released.</p><div className="mt-7 flex flex-wrap justify-center gap-3"><button onClick={reset} className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-bold text-white">Verify another order</button><Link href="/staff/release-records" className="inline-flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-5 font-bold">View Release Records</Link></div></section>
  </div></main>

  return <main className="min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-6xl">
    <header><p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">{branchName}</p><h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Order Verification</h1><p className="mt-2 text-slate-600">Verify a customer claim credential before releasing a Ready order.</p></header>
    <div className="mt-7 grid min-w-0 gap-6 lg:grid-cols-[minmax(0,1fr)_24rem]">
      <section className="min-w-0 rounded-2xl bg-slate-200 p-3 shadow-sm sm:p-5" aria-label="Claim verification method">
        <div className="grid grid-cols-2 rounded-lg bg-slate-100 p-1"><button type="button" onClick={() => switchMode('qr')} aria-pressed={mode === 'qr'} className={`min-h-11 rounded-md font-bold focus-visible:ring-2 focus-visible:ring-blue-500 ${mode === 'qr' ? 'bg-white text-[#19285f] shadow-sm' : 'text-slate-600'}`}>Scan QR</button><button type="button" onClick={() => switchMode('pin')} aria-pressed={mode === 'pin'} className={`min-h-11 rounded-md font-bold focus-visible:ring-2 focus-visible:ring-blue-500 ${mode === 'pin' ? 'bg-white text-[#19285f] shadow-sm' : 'text-slate-600'}`}>Claim PIN</button></div>
        {mode === 'qr' ? <div className="mt-5 rounded-xl bg-white p-5 sm:p-6"><div id={scannerElementId} className="min-h-64 w-full overflow-hidden rounded-xl border-2 border-dashed border-slate-300 bg-slate-950/5" /><button type="button" onClick={cameraActive ? () => void stopCamera() : startCamera} className="mt-4 min-h-11 rounded-lg bg-[#123f5b] px-5 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-500">{cameraActive ? 'Stop camera' : 'Start camera'}</button>{cameraMessage ? <p className="mt-3 text-sm text-slate-600" role="status">{cameraMessage}</p> : null}<details className="mt-5 rounded-lg border border-slate-200 p-3"><summary className="cursor-pointer font-semibold text-blue-700">Can’t scan? Enter QR data manually</summary><label className="mt-4 block text-sm font-bold text-slate-800">QR data<textarea value={qrPayload} onChange={(event) => { setQrPayload(event.target.value); invalidateMatch() }} maxLength={500} rows={3} autoComplete="off" className="mt-2 w-full rounded-lg border border-slate-300 px-4 py-3 font-mono text-sm focus:ring-2 focus:ring-blue-500" /></label></details></div>
        : <div className="mt-5 rounded-xl bg-white p-5 sm:p-6"><label className="block text-sm font-bold text-slate-800">Customer Claim PIN<input value={pin} onChange={(event) => { setPin(event.target.value.replace(/\D/g, '').slice(0, 8)); invalidateMatch() }} inputMode="numeric" pattern="[0-9]{6,8}" autoComplete="off" placeholder="6–8 numeric digits" className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 px-4 font-mono tracking-[0.2em] focus:ring-2 focus:ring-blue-500" /></label></div>}
        <div className="mt-5 flex flex-wrap gap-3"><button type="button" onClick={verifyClaim} disabled={pending || (mode === 'qr' ? !qrPayload.trim() : pin.length < 6)} className="min-h-12 rounded-lg bg-[#315fdc] px-6 font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-400">{pending ? 'Checking…' : 'Verify Claim'}</button><button type="button" onClick={reset} className="min-h-12 rounded-lg border border-slate-400 bg-white px-6 font-bold text-slate-700">Reset</button></div>
      </section>
      <aside className="min-w-0 self-start rounded-2xl border border-slate-300 bg-white p-5 shadow-sm" aria-labelledby="verification-result-heading"><h2 id="verification-result-heading" className="text-lg font-extrabold text-slate-950">Verification Result</h2>{error ? <div className="mt-4 rounded-xl border border-red-300 bg-red-50 p-4 text-red-700" role="alert"><p className="font-bold">Verification unsuccessful</p><p className="mt-1 text-sm">{error}</p>{inventoryHelp ? <Link href="/staff/inventory" className="mt-3 inline-flex min-h-11 items-center rounded-lg border border-red-400 bg-white px-4 font-bold">Open Inventory</Link> : null}</div> : matched ? <><div className="mt-4 rounded-xl border border-emerald-300 bg-emerald-50 p-4 text-emerald-800"><p className="font-bold">Claim verified — confirm order release.</p></div><dl className="mt-5 divide-y divide-slate-200 border-y border-slate-200"><div className="py-3"><dt className="text-xs font-bold uppercase text-slate-500">Order Reference</dt><dd className="mt-1 break-all font-extrabold">{matched.orderReference}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase text-slate-500">Customer</dt><dd className="mt-1 break-words font-bold">{matched.customerDisplayName}</dd></div><div><dt className="text-xs font-bold uppercase text-slate-500">Type</dt><dd className="mt-1 font-bold">{matched.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</dd></div></div><div className="py-3"><dt className="text-xs font-bold uppercase text-slate-500">Service</dt><dd className="mt-1 font-bold">{matched.serviceDisplayName}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase text-slate-500">Payment</dt><dd className="mt-1 font-bold text-emerald-700">Paid · {paymentMethod(matched.payment.method)}</dd></div><div><dt className="text-xs font-bold uppercase text-slate-500">Amount</dt><dd className="mt-1 font-bold">{money(matched.payment.amount)}</dd></div></div></dl><button type="button" onClick={release} disabled={pending} className="mt-5 min-h-12 w-full rounded-lg bg-[#315fdc] px-5 font-bold text-white disabled:bg-slate-400">{pending ? 'Verifying…' : 'Release Order'}</button></> : <div className="mt-4 rounded-xl bg-slate-50 p-5 text-sm text-slate-600">Enter the customer-provided claim credential to verify an assigned-branch Ready order.</div>}</aside>
    </div>
  </div></main>
}
