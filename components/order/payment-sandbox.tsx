'use client'
import { useEffect, useRef, useState } from 'react'
import { createClient } from '@/lib/supabase/client'
import { simulateGcash } from '../../app/order/draft/[submissionId]/payment/actions'
import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'

export function useSimulationMode() {
  const [mode,setMode]=useState<boolean|null>(null)
  useEffect(()=>{
    let active=true
    void createClient().rpc('gcash_simulation_mode').then(({data,error})=>{
      if(active && !error && typeof data==='boolean') setMode(data)
    })
    return ()=>{active=false}
  },[])
  return mode
}

export function PaymentSandbox({submissionId,amount,kind,disabled,label}:{
  submissionId:string;amount:number;kind:'deposit'|'full'|'balance';disabled:boolean;label:string
}) {
  const dialog=useRef<HTMLDialogElement>(null)
  const lock=useRef(false)
  const [busy,setBusy]=useState(false)
  const [message,setMessage]=useState('')
  async function settle(){
    if(lock.current || disabled) return
    lock.current=true
    setBusy(true)
    try {
      const order=await simulateGcash(submissionId,amount,kind)
      if(order){
        window.location.replace('/orders/'+order+'?confirmed=1')
        return
      }
    } catch { /* A lost response may still have committed. */ }
    setMessage('Could not verify payment. Check Orders before retrying or refresh this page.')
    dialog.current?.close()
    lock.current=false
    setBusy(false)
  }
  return <>
    <button type="button" disabled={disabled||busy} onClick={()=>{setMessage('');dialog.current?.showModal()}}
      className="mt-4 min-h-12 w-full rounded-xl bg-blue-600 px-4 py-3 font-semibold text-white disabled:opacity-50">{label}</button>
    <dialog aria-label="GCash simulator" ref={dialog} onCancel={e=>{if(busy)e.preventDefault()}}
      className="fixed inset-0 m-auto w-[min(92vw,24rem)] rounded-2xl bg-white p-6 text-center text-slate-900 shadow-xl backdrop:bg-slate-900/50">
      <h2 className="text-xl font-bold">GCash simulator</h2>
      <p className="my-3 text-sm">No money will be transferred. Success {kind==='balance'?'settles the balance':'sends this order to the branch for processing'}.</p>
      <p className="mb-5 text-3xl font-bold">{formatPhp(amount/100)}</p>
      <button type="button" disabled={busy} onClick={settle} className="min-h-12 w-full rounded-xl bg-blue-600 font-semibold text-white">{busy?'Confirming...':'Simulate success'}</button>
      <div className="mt-2 flex flex-wrap justify-center gap-2">
        {['Failed','Expired','Cancel'].map(x=><button type="button" key={x} disabled={busy} className="min-h-11 rounded-lg border px-3 text-sm" onClick={()=>{
          dialog.current?.close()
          setMessage(x==='Cancel'?'Checkout cancelled.':'Payment '+x.toLowerCase()+'. You can try again.')
        }}>{x}</button>)}
      </div>
    </dialog>
    {message && <p className="mt-3 text-sm" role="status">{message}</p>}
  </>
}
