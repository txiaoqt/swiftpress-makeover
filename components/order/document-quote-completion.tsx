'use client'
import { useEffect, useLayoutEffect, useRef, useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'
/** One bounded calculation when verified analysis meets saved preferences. */
export function DocumentQuoteCompletion({scope,complete}:{scope:string;complete:()=>Promise<boolean>}) {
  const router=useRouter(),attempt=useRef<string|null>(null),inFlight=useRef<string|null>(null),current=useRef<string|null>(scope)
  useLayoutEffect(()=>{current.current=scope;return()=>{current.current=null}},[scope])
  const [failed,setFailed]=useState(false),[pending,start]=useTransition()
  function calculate(){if(inFlight.current===scope)return;inFlight.current=scope;const requested=scope;start(async()=>{try{const ok=await complete();if(current.current!==requested)return;if(ok){setFailed(false);router.refresh()}else setFailed(true)}catch{if(current.current===requested)setFailed(true)}finally{if(inFlight.current===requested)inFlight.current=null}})}
  useEffect(()=>{if(attempt.current===scope)return;attempt.current=scope;calculate()
    // A changed authoritative scope permits one new attempt; renders never loop.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[scope])
  return failed?<p role="status" className="mt-3 text-sm text-slate-600">The current cost could not be verified. <button type="button" disabled={pending} onClick={calculate} className="font-semibold text-blue-700 underline disabled:opacity-50">Retry cost calculation</button></p>:null
}
