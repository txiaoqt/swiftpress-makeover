'use client'

import Link from '@/web/link'
import { useCallback, useEffect, useId, useRef, useState, useTransition } from 'react'
import type { Html5Qrcode } from 'html5-qrcode'

import { matchClaimOrderAction, verifyAndReleaseOrderAction, type ClaimInput, type ClaimMode, type MatchedClaimOrder } from '../../app/staff/order-verification/actions'

function paymentMethod(value: string) {
  return value.split('_').map((part) => part.toUpperCase()).join(' ')
}
function money(value: number) {
  return new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' }).format(value)
}

type CameraSession = { scanner: Html5Qrcode | null; task: Promise<void> | null; cancelled: boolean; captured: boolean }

export function OrderVerificationWorkspace({ branchName }: { branchName: string }) {
  const scannerElementId = `claim-scanner-${useId().replaceAll(':', '')}`
  const pinInputId = `claim-pin-${useId().replaceAll(':', '')}`
  const [mode, setMode] = useState<ClaimMode>('qr')
  const [qrPayload, setQrPayload] = useState('')
  const [pin, setPin] = useState('')
  const [matched, setMatched] = useState<MatchedClaimOrder | null>(null)
  const [error, setError] = useState('')
  const [inventoryHelp, setInventoryHelp] = useState(false)
  const [releasedReference, setReleasedReference] = useState('')
  const [cameraMessage, setCameraMessage] = useState('')
  const [cameraActive, setCameraActive] = useState(false)
  const [cameraStarting, setCameraStarting] = useState(false)
  const [pending, startTransition] = useTransition()
  const cameraSessionRef = useRef<CameraSession | null>(null)
  const cameraBusyRef = useRef(false)
  const cameraCleanupRef = useRef<Promise<void>>(Promise.resolve())
  const mountedRef = useRef(true)
  const credentialRevisionRef = useRef(0)

  const invalidateMatch = useCallback(() => {
    credentialRevisionRef.current += 1
    setMatched(null)
    setError('')
    setInventoryHelp(false)
  }, [])

  const stopCamera = useCallback(async () => {
    const session = cameraSessionRef.current
    cameraSessionRef.current = null
    if (session) session.cancelled = true
    cameraBusyRef.current = false
    setCameraActive(false)
    setCameraStarting(false)
    if (!session) return cameraCleanupRef.current
    const cleanup = cameraCleanupRef.current.then(async () => {
      try { await session.task } catch {}
      const scanner = session.scanner
      if (!scanner) return
      try {
        if (scanner.isScanning) await scanner.stop()
      } catch {
        // Resource cleanup remains best-effort after browser/device teardown.
      }
      try { scanner.clear() } catch {}
    })
    cameraCleanupRef.current = cleanup
    await cleanup
  }, [])

  useEffect(() => {
    mountedRef.current = true
    return () => { mountedRef.current = false; void stopCamera() }
  }, [stopCamera])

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
    if (cameraBusyRef.current || cameraSessionRef.current) return
    cameraBusyRef.current = true
    invalidateMatch()
    setCameraMessage('')
    setCameraStarting(true)
    if (!navigator.mediaDevices?.getUserMedia) {
      cameraBusyRef.current = false
      setCameraStarting(false)
      setCameraMessage('Camera access requires a supported browser and a secure connection (HTTPS or localhost). Enter the QR data manually below.')
      return
    }
    const session: CameraSession = { scanner: null, task: null, cancelled: false, captured: false }
    cameraSessionRef.current = session
    try {
      await cameraCleanupRef.current
      if (session.cancelled) return
      session.task = (async () => {
        const { Html5Qrcode, Html5QrcodeSupportedFormats } = await import('html5-qrcode')
        if (session.cancelled) return
        if (!document.getElementById(scannerElementId)) throw new Error('Scanner container unavailable')
        const scanner = new Html5Qrcode(scannerElementId, {
          formatsToSupport: [Html5QrcodeSupportedFormats.QR_CODE],
          useBarCodeDetectorIfSupported: true,
          verbose: false,
        })
        session.scanner = scanner
        await scanner.start(
          { facingMode: 'environment' },
          { fps: 10, qrbox: (width, height) => ({ width: Math.min(280, width * 0.7), height: Math.min(280, height * 0.7) }) },
          (decodedText) => {
            if (session.cancelled || session.captured || !mountedRef.current) return
            session.captured = true
            setQrPayload(decodedText)
            invalidateMatch()
            setCameraMessage('QR captured. Verify the claim to continue.')
            void stopCamera()
          },
          () => undefined,
        )
      })()
      await session.task
      if (session.cancelled || !mountedRef.current) return
      setCameraActive(true)
    } catch (cameraError) {
      if (!session.cancelled && mountedRef.current) {
        const message = cameraError instanceof Error ? `${cameraError.name} ${cameraError.message}`.toLowerCase() : String(cameraError).toLowerCase()
        setCameraMessage(message.includes('permission') || message.includes('notallowed') || message.includes('security')
          ? 'Camera permission was denied or blocked. Allow camera access and use HTTPS or localhost, or enter the QR data manually.'
          : message.includes('notfound') || message.includes('device not found')
            ? 'No camera was found. Connect a camera or enter the QR data manually.'
            : message.includes('notreadable') || message.includes('trackstart') || message.includes('in use')
              ? 'The camera is in use or unavailable. Close other camera apps or enter the QR data manually.'
              : 'The camera could not start. Enter the QR data manually below.')
        void stopCamera()
      }
    } finally {
      if (cameraSessionRef.current === session) {
        cameraBusyRef.current = false
        setCameraStarting(false)
      }
    }
  }

  if (releasedReference) return <main className="min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]"><div className="max-w-7xl">
    <Link href="/staff/orders" className="inline-flex min-h-10 items-center rounded-lg px-1 text-sm font-semibold text-blue-700 outline-none hover:underline focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">← Return to Orders</Link>
    <section className="mt-6 rounded-xl border border-emerald-200 bg-white px-6 py-10 text-center shadow-sm sm:px-8" aria-live="polite"><div className="mx-auto grid size-14 place-items-center rounded-full bg-emerald-700 text-3xl text-white">✓</div><h1 className="mt-4 text-3xl font-extrabold text-[#19285f]">Order Released!</h1><p className="mt-2 text-slate-600">{releasedReference} has been securely verified and released.</p><div className="mt-6 flex flex-wrap justify-center gap-3"><button type="button" onClick={reset} className="min-h-11 rounded-lg bg-[#315fdc] px-5 text-sm font-bold text-white outline-none transition hover:bg-[#2449b5] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Verify another order</button><Link href="/staff/release-records" className="inline-flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-5 text-sm font-semibold text-slate-700 outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">View Release Records</Link></div></section>
  </div></div></main>

  return <main aria-label={`${branchName} order verification`} className="min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Order Verification</h1><p className="mt-2 text-slate-600">Verify a customer claim credential before releasing a Ready order.</p></header>
    <div className="mt-6 grid min-w-0 gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(20rem,24rem)]">
      <section className="min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5" aria-label="Claim verification method">
        <div className="grid grid-cols-2 overflow-hidden rounded-lg border border-slate-200"><button type="button" onClick={() => switchMode('qr')} aria-pressed={mode === 'qr'} className={`inline-flex min-h-12 items-center justify-center gap-2 border-b-2 text-sm outline-none transition-colors focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-inset ${mode === 'qr' ? 'border-teal-600 bg-teal-50 font-semibold text-[#19285f]' : 'border-transparent bg-slate-50 font-normal text-slate-500 hover:bg-slate-100 hover:text-slate-700'}`}><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM15 14h2M20 14v3M14 20h3M20 20h.01"/></svg>Scan QR</button><button type="button" onClick={() => switchMode('pin')} aria-pressed={mode === 'pin'} className={`inline-flex min-h-12 items-center justify-center gap-2 border-b-2 border-l border-l-slate-200 text-sm outline-none transition-colors focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-inset ${mode === 'pin' ? 'border-b-teal-600 bg-teal-50 font-semibold text-[#19285f]' : 'border-b-transparent bg-slate-50 font-normal text-slate-500 hover:bg-slate-100 hover:text-slate-700'}`}><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><rect x="5" y="10" width="14" height="10" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3M12 14v2"/></svg>Claim PIN</button></div>
        {mode === 'qr' ? <div className="mt-4"><div className="relative min-h-52 overflow-hidden rounded-xl border border-dashed border-slate-300 bg-slate-50 sm:min-h-56"><div id={scannerElementId} className="min-h-52 w-full sm:min-h-56" />{!cameraActive && !cameraStarting && !qrPayload ? <div className="pointer-events-none absolute inset-0 grid place-items-center p-6 text-center"><span aria-hidden="true" className="absolute left-4 top-4 size-7 border-l-2 border-t-2 border-teal-600/70"/><span aria-hidden="true" className="absolute right-4 top-4 size-7 border-r-2 border-t-2 border-teal-600/70"/><span aria-hidden="true" className="absolute bottom-4 left-4 size-7 border-b-2 border-l-2 border-teal-600/70"/><span aria-hidden="true" className="absolute bottom-4 right-4 size-7 border-b-2 border-r-2 border-teal-600/70"/><div><svg aria-hidden="true" viewBox="0 0 24 24" className="mx-auto size-10 fill-none stroke-slate-400 stroke-[1.5]" strokeLinecap="round" strokeLinejoin="round"><path d="M14.5 7 16 4h3l2 4v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h3l1.5 1Z"/><circle cx="12" cy="13" r="4"/></svg><p className="mt-3 font-semibold text-[#19285f]">Camera feed will appear here</p><p className="mt-1 text-sm text-slate-500">Click the button below to start scanning.</p></div></div> : null}</div><button type="button" onClick={cameraActive || cameraStarting ? () => void stopCamera() : startCamera} className="mt-3 inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-lg bg-[#315fdc] px-5 text-sm font-semibold text-white outline-none transition hover:bg-[#2449b5] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M14.5 7 16 4h3l2 4v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h3l1.5 1Z"/><circle cx="12" cy="13" r="4"/></svg>{cameraActive || cameraStarting ? 'Stop camera' : 'Start camera'}</button>{cameraMessage ? <p className="mt-2.5 rounded-lg bg-slate-50 px-3 py-2 text-sm text-slate-600" role="status">{cameraMessage}</p> : null}<div className="my-4 flex items-center gap-3" aria-hidden="true"><span className="h-px flex-1 bg-slate-200"/><span className="text-xs font-medium text-slate-400">or</span><span className="h-px flex-1 bg-slate-200"/></div><details className="group overflow-hidden rounded-lg border border-teal-100 bg-teal-50/50"><summary className="flex min-h-11 cursor-pointer list-none items-center gap-2 px-3 text-sm font-semibold text-[#19285f] outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-inset [&::-webkit-details-marker]:hidden"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-[18px] shrink-0 fill-none stroke-teal-700 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM15 14h2M20 14v3M14 20h3M20 20h.01"/></svg><span>Can&apos;t scan? Enter QR data manually</span><svg aria-hidden="true" viewBox="0 0 16 16" className="ml-auto size-4 shrink-0 fill-none stroke-slate-500 stroke-[1.8] transition-transform group-open:rotate-180" strokeLinecap="round" strokeLinejoin="round"><path d="m4 6 4 4 4-4"/></svg></summary><div className="border-t border-teal-100 p-3"><textarea aria-label="QR data" value={qrPayload} onChange={(event) => { setQrPayload(event.target.value); invalidateMatch() }} maxLength={500} rows={4} autoComplete="off" placeholder="Enter QR data" className="h-24 w-full resize-none overflow-y-auto rounded-lg border border-slate-300 bg-white px-3 py-2.5 font-mono text-sm placeholder:text-slate-400 outline-none focus:border-teal-700 focus:ring-2 focus:ring-teal-700/15" /></div></details></div>
        : <div className="mt-5 rounded-xl border border-slate-200 bg-slate-50/50 p-4 sm:p-5"><label htmlFor={pinInputId} className="block text-sm font-semibold text-slate-700">Customer Claim PIN</label><input id={pinInputId} type="password" value={pin} onChange={(event) => { setPin(event.target.value.replace(/\D/g, '').slice(0, 8)); invalidateMatch() }} inputMode="numeric" pattern="[0-9]{6,8}" autoComplete="off" placeholder="6–8 numeric digits" className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 bg-white px-4 font-mono placeholder:text-slate-400 outline-none focus:border-blue-700 focus:ring-1 focus:ring-blue-700/20"/></div>}
        <div className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-center"><button type="button" onClick={verifyClaim} disabled={pending || (mode === 'qr' ? !qrPayload.trim() : pin.length < 6)} className="min-h-11 w-full rounded-lg bg-[#315fdc] px-6 text-sm font-bold text-white outline-none transition hover:bg-[#2449b5] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-400 sm:w-auto">{pending ? 'Checking…' : 'Verify Claim'}</button><button type="button" onClick={reset} className="min-h-11 w-full rounded-lg border border-slate-300 bg-white px-6 text-sm font-semibold text-slate-700 outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 sm:w-auto">Reset</button></div>
      </section>
      <aside className="min-w-0 self-start rounded-xl border border-slate-200 bg-white p-5 shadow-sm" aria-labelledby="verification-result-heading"><h2 id="verification-result-heading" className="text-lg font-extrabold text-[#19285f]">Verification Result</h2>{pending && !matched ? <div className="mt-4 flex items-center gap-3 rounded-lg bg-slate-50 p-4 text-sm font-medium text-slate-600" role="status"><span aria-hidden="true" className="size-4 animate-spin rounded-full border-2 border-slate-300 border-t-blue-700"/>Checking claim credential…</div> : error ? <div className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-red-700" role="alert"><p className="font-bold">Verification unsuccessful</p><p className="mt-1 text-sm">{error}</p>{inventoryHelp ? <Link href="/staff/inventory" className="mt-3 inline-flex min-h-10 items-center rounded-lg border border-red-300 bg-white px-4 text-sm font-semibold outline-none hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-700">Open Inventory</Link> : null}</div> : matched ? <><div className="mt-4 rounded-lg border border-emerald-200 bg-emerald-50 p-4 text-emerald-800"><p className="font-bold">Claim verified — confirm order release.</p></div><dl className="mt-4 divide-y divide-slate-200 border-y border-slate-200"><div className="py-3"><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Order Reference</dt><dd className="mt-1 break-all font-extrabold text-[#19285f]">{matched.orderReference}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Customer</dt><dd className="mt-1 break-words font-semibold text-slate-800">{matched.customerDisplayName}</dd></div><div><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Type</dt><dd className="mt-1 font-semibold text-slate-800">{matched.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</dd></div></div><div className="py-3"><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Service</dt><dd className="mt-1 font-semibold text-slate-800">{matched.serviceDisplayName}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Payment</dt><dd className="mt-1 font-semibold text-emerald-700">Paid · {paymentMethod(matched.payment.method)}</dd></div><div><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">Amount</dt><dd className="mt-1 font-semibold text-slate-800">{money(matched.payment.amount)}</dd></div></div></dl><button type="button" onClick={release} disabled={pending} className="mt-5 min-h-12 w-full rounded-lg bg-[#315fdc] px-5 text-sm font-bold text-white outline-none transition hover:bg-[#2449b5] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-400">{pending ? 'Verifying…' : 'Release Order'}</button></> : <div className="mt-4 flex items-center gap-3 rounded-lg border border-blue-100 bg-blue-50/60 px-4 py-3"><span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-full bg-white text-blue-700 ring-1 ring-blue-100"><svg viewBox="0 0 24 24" className="size-[18px] fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg></span><p className="text-left text-sm leading-6 text-slate-600">Enter the customer-provided claim credential to verify an assigned-branch Ready order.</p></div>}</aside>
    </div>
  </div></main>
}
