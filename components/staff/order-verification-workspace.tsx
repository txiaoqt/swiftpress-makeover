'use client'

import Link from 'next/link'
import { useCallback, useEffect, useRef, useState, useTransition } from 'react'

import { matchClaimOrderAction, verifyAndReleaseOrderAction, type ClaimInput, type ClaimMode, type MatchedClaimOrder } from '../../app/staff/order-verification/actions'

type BarcodeDetectorInstance = { detect(source: CanvasImageSource): Promise<Array<{ rawValue: string }>> }
type BarcodeDetectorConstructor = new (options?: { formats?: string[] }) => BarcodeDetectorInstance

function paymentMethod(value: string) {
  return value.split('_').map((part) => part.toUpperCase()).join(' ')
}
function money(value: number) {
  return new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' }).format(value)
}

export function OrderVerificationWorkspace({ branchName }: { branchName: string }) {
  const [mode, setMode] = useState<ClaimMode>('qr')
  const [qrPayload, setQrPayload] = useState('')
  const [orderReference, setOrderReference] = useState('')
  const [pin, setPin] = useState('')
  const [matched, setMatched] = useState<MatchedClaimOrder | null>(null)
  const [error, setError] = useState('')
  const [releasedReference, setReleasedReference] = useState('')
  const [cameraMessage, setCameraMessage] = useState('')
  const [cameraActive, setCameraActive] = useState(false)
  const [pending, startTransition] = useTransition()
  const videoRef = useRef<HTMLVideoElement>(null)
  const streamRef = useRef<MediaStream | null>(null)
  const frameRef = useRef<number | null>(null)
  const credentialRevisionRef = useRef(0)

  const invalidateMatch = useCallback(() => {
    credentialRevisionRef.current += 1
    setMatched(null)
    setError('')
  }, [])

  const stopCamera = useCallback(() => {
    if (frameRef.current !== null) cancelAnimationFrame(frameRef.current)
    frameRef.current = null
    streamRef.current?.getTracks().forEach((track) => track.stop())
    streamRef.current = null
    if (videoRef.current) videoRef.current.srcObject = null
    setCameraActive(false)
  }, [])

  useEffect(() => stopCamera, [stopCamera])

  const reset = useCallback(() => {
    stopCamera()
    setQrPayload(''); setOrderReference(''); setPin(''); invalidateMatch(); setReleasedReference(''); setCameraMessage('')
  }, [invalidateMatch, stopCamera])

  const switchMode = (next: ClaimMode) => {
    stopCamera(); setMode(next); setQrPayload(''); setOrderReference(''); setPin(''); invalidateMatch(); setCameraMessage('')
  }

  const currentInput = (): ClaimInput => mode === 'qr' ? { mode, qrPayload } : { mode, orderReference, pin }

  const match = () => {
    const input = currentInput()
    const credentialRevision = credentialRevisionRef.current
    setError('')
    startTransition(async () => {
      const result = await matchClaimOrderAction(input)
      if (credentialRevision !== credentialRevisionRef.current) return
      if (result.ok) { setMatched(result.order); stopCamera() } else { setMatched(null); setError(result.error) }
    })
  }

  const release = () => {
    setError('')
    startTransition(async () => {
      const result = await verifyAndReleaseOrderAction(currentInput())
      if (result.ok) {
        stopCamera(); setQrPayload(''); setPin(''); setOrderReference(''); setMatched(null); setReleasedReference(result.orderReference)
      } else setError(result.error)
    })
  }

  const startCamera = async () => {
    invalidateMatch(); setCameraMessage('')
    const Detector = (window as typeof window & { BarcodeDetector?: BarcodeDetectorConstructor }).BarcodeDetector
    if (!navigator.mediaDevices?.getUserMedia || !Detector) {
      setCameraMessage('Camera QR scanning is unavailable in this browser. Paste the QR payload below.')
      return
    }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false })
      streamRef.current = stream
      if (!videoRef.current) { stopCamera(); return }
      videoRef.current.srcObject = stream
      await videoRef.current.play()
      setCameraActive(true)
      const detector = new Detector({ formats: ['qr_code'] })
      const scan = async () => {
        if (!videoRef.current || !streamRef.current) return
        try {
          const codes = await detector.detect(videoRef.current)
          if (codes[0]?.rawValue) { setQrPayload(codes[0].rawValue); invalidateMatch(); stopCamera(); setCameraMessage('QR captured. Match the order to continue.'); return }
        } catch { setCameraMessage('The camera could not read a QR code. You can paste the payload below.'); stopCamera(); return }
        frameRef.current = requestAnimationFrame(scan)
      }
      frameRef.current = requestAnimationFrame(scan)
    } catch {
      setCameraMessage('Camera access was unavailable. Paste the QR payload below.')
      stopCamera()
    }
  }

  if (releasedReference) return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-12"><div className="mx-auto max-w-5xl">
    <Link href="/staff/orders" className="font-bold text-blue-600 hover:underline">← Return to Orders</Link>
    <section className="mt-8 rounded-2xl border border-emerald-200 bg-[#e7f7f2] px-6 py-12 text-center shadow-sm" aria-live="polite"><div className="mx-auto grid size-16 place-items-center rounded-full bg-emerald-700 text-4xl text-white">✓</div><h1 className="mt-5 text-3xl font-extrabold text-slate-950">Order Released!</h1><p className="mt-3 text-slate-700">{releasedReference} has been securely verified and released.</p><div className="mt-7 flex justify-center gap-3"><button onClick={reset} className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-bold text-white">Verify another order</button><Link href="/staff/release-records" className="inline-flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-5 font-bold">View Release Records</Link></div></section>
  </div></main>

  return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-6xl">
    <header><p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">{branchName}</p><h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Order Verification</h1><p className="mt-2 text-slate-600">Match a Ready order, then securely verify the customer’s claim credential.</p></header>
    <div className="mt-7 grid gap-6 lg:grid-cols-[minmax(0,1fr)_24rem]">
      <section className="rounded-2xl bg-slate-200 p-3 shadow-sm sm:p-5" aria-label="Claim verification method">
        <div className="grid grid-cols-2 rounded-lg bg-slate-100 p-1"><button onClick={() => switchMode('qr')} aria-pressed={mode === 'qr'} className={`min-h-11 rounded-md font-bold ${mode === 'qr' ? 'bg-white text-[#19285f] shadow-sm' : 'text-slate-600'}`}>Scan QR</button><button onClick={() => switchMode('pin')} aria-pressed={mode === 'pin'} className={`min-h-11 rounded-md font-bold ${mode === 'pin' ? 'bg-white text-[#19285f] shadow-sm' : 'text-slate-600'}`}>Enter PIN</button></div>
        {mode === 'qr' ? <div className="mt-5 rounded-xl bg-white p-5 sm:p-6"><div className="overflow-hidden rounded-xl border-2 border-dashed border-slate-300 bg-slate-950/5"><video ref={videoRef} muted playsInline className={`aspect-video w-full object-cover ${cameraActive ? '' : 'hidden'}`} />{!cameraActive ? <div className="grid aspect-video place-items-center px-6 text-center text-slate-500"><div><div className="text-5xl">▣</div><p className="mt-3 font-semibold">Start the camera when the customer presents their QR code.</p></div></div> : null}</div><button type="button" onClick={cameraActive ? stopCamera : startCamera} className="mt-4 min-h-11 rounded-lg bg-[#123f5b] px-5 font-bold text-white">{cameraActive ? 'Stop camera' : 'Start camera'}</button>{cameraMessage ? <p className="mt-3 text-sm text-slate-600" role="status">{cameraMessage}</p> : null}<label className="mt-5 block text-sm font-bold text-slate-800">QR payload<textarea value={qrPayload} onChange={(event) => { setQrPayload(event.target.value); invalidateMatch() }} maxLength={500} rows={3} autoComplete="off" placeholder="Paste the QR payload when camera scanning is unavailable" className="mt-2 w-full rounded-lg border border-slate-300 px-4 py-3 font-mono text-sm" /></label></div>
        : <div className="mt-5 space-y-5 rounded-xl bg-white p-5 sm:p-6"><label className="block text-sm font-bold text-slate-800">Order Reference<input value={orderReference} onChange={(event) => { setOrderReference(event.target.value); invalidateMatch() }} maxLength={100} autoComplete="off" placeholder="e.g. ORD-476-342" className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 px-4 font-mono" /></label><label className="block text-sm font-bold text-slate-800">6–8 digit PIN<input value={pin} onChange={(event) => { setPin(event.target.value.replace(/\D/g, '').slice(0, 8)); invalidateMatch() }} inputMode="numeric" pattern="[0-9]{6,8}" autoComplete="off" placeholder="Enter customer PIN" className="mt-2 min-h-12 w-full rounded-lg border border-slate-300 px-4 font-mono tracking-[0.2em]" /></label></div>}
        <div className="mt-5 flex flex-wrap gap-3"><button onClick={match} disabled={pending || (mode === 'qr' ? !qrPayload.trim() : !orderReference.trim() || pin.length < 6)} className="min-h-12 rounded-lg bg-[#315fdc] px-6 font-bold text-white disabled:cursor-not-allowed disabled:bg-slate-400">{pending ? 'Checking…' : 'Match Order'}</button><button onClick={reset} className="min-h-12 rounded-lg border border-slate-400 bg-white px-6 font-bold text-slate-700">Reset</button></div>
      </section>
      <aside className="self-start rounded-2xl border border-slate-300 bg-white p-5 shadow-sm" aria-labelledby="verification-result-heading"><h2 id="verification-result-heading" className="text-lg font-extrabold text-slate-950">Verification Result</h2>{error ? <div className="mt-4 rounded-xl border border-red-300 bg-red-50 p-4 text-red-700" role="alert"><p className="font-bold">Verification unsuccessful</p><p className="mt-1 text-sm">{error}</p></div> : matched ? <><div className="mt-4 rounded-xl border border-emerald-300 bg-emerald-50 p-4 text-emerald-800"><p className="font-bold">Order matched — ready for final verification.</p><p className="mt-1 text-sm">The credential has not been verified yet.</p></div><dl className="mt-5 divide-y divide-slate-200 border-y border-slate-200"><div className="py-3"><dt className="text-xs font-bold uppercase text-slate-500">Order Reference</dt><dd className="mt-1 font-extrabold">{matched.orderReference}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase text-slate-500">Customer</dt><dd className="mt-1 font-bold">{matched.customerDisplayName}</dd></div><div><dt className="text-xs font-bold uppercase text-slate-500">Type</dt><dd className="mt-1 font-bold">{matched.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</dd></div></div><div className="py-3"><dt className="text-xs font-bold uppercase text-slate-500">Service</dt><dd className="mt-1 font-bold">{matched.serviceDisplayName}</dd></div><div className="grid grid-cols-2 gap-4 py-3"><div><dt className="text-xs font-bold uppercase text-slate-500">Payment</dt><dd className="mt-1 font-bold text-emerald-700">Paid · {paymentMethod(matched.payment.method)}</dd></div><div><dt className="text-xs font-bold uppercase text-slate-500">Amount</dt><dd className="mt-1 font-bold">{money(matched.payment.amount)}</dd></div></div></dl><button onClick={release} disabled={pending} className="mt-5 min-h-12 w-full rounded-lg bg-[#315fdc] px-5 font-bold text-white disabled:bg-slate-400">{pending ? 'Verifying…' : 'Verify & Release Order'}</button></> : <div className="mt-4 rounded-xl bg-slate-50 p-5 text-sm text-slate-600">Enter the customer-provided claim information to match an assigned-branch Ready order.</div>}</aside>
    </div>
  </div></main>
}
