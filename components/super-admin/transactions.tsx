'use client'
import {useEffect,useState} from 'react'
import {createClient} from '@/lib/supabase/client'

type Row={id:string;reference:string;code:string|null;customer:string;branch:string;service:string;payment:string;stage:string|null;stamp:string;amount:number;method:string;kind:string;total:number;paid:number}
const currency=new Intl.NumberFormat('en-PH',{style:'currency',currency:'PHP'})
const date=new Intl.DateTimeFormat('en-PH',{dateStyle:'medium',timeStyle:'short',timeZone:'Asia/Manila'})
const control='min-h-11 min-w-0 rounded-lg border border-slate-300 bg-white px-3 text-sm disabled:opacity-50'
const empty={p_search:'',p_branch:'',p_day:'',p_status:'',p_page:0}
export function Transactions(){
 const [rows,setRows]=useState<Row[]>([])
 const [branches,setBranches]=useState<string[]>([])
 const [filters,setFilters]=useState(empty)
 const [query,setQuery]=useState(empty)
 const [enabled,setEnabled]=useState<boolean|null>(null)
 const [pending,setPending]=useState(false)
 const [notice,setNotice]=useState('Loading transactions...')
 useEffect(()=>{
   let current=true
   setNotice('Loading transactions...')
   const client=createClient()
   void Promise.all([client.rpc('admin_transaction_page',{...query,p_day:query.p_day||null}),client.rpc('gcash_simulation_mode')]).then(([page,mode])=>{
     if(!current)return
     if(page.error || !Array.isArray(page.data?.items) || mode.error || typeof mode.data!=='boolean')throw Error()
     setEnabled(mode.data)
     setRows(page.data.items)
     setBranches(page.data.branches||[])
     setNotice(page.data.items.length?'':'No transactions found.')
   }).catch(()=>{if(current){setRows([]);setEnabled(null);setNotice('Could not load transactions. Please refresh.')}})
   return ()=>{current=false}
 },[query])
 async function toggle(){
   if(enabled===null || pending || !window.confirm(enabled?'Disable simulation and switch to PayMongo for all customers?':'Enable simulated checkout for all registered customers? Successful payments create actual orders and affect sales and inventory.'))return
   setPending(true)
   try{
     const result=await createClient().rpc('gcash_simulation_mode',{p_enabled:!enabled})
     if(result.error || result.data!==!enabled)throw Error()
     setEnabled(result.data)
   }catch{setEnabled(null);setNotice('Could not verify payment mode. Refresh before trying again.')}
   finally{setPending(false)}
 }
 return <main className="mx-auto max-w-7xl space-y-5 p-4 text-slate-900 sm:p-8">
 <header className="flex flex-wrap items-center justify-between gap-3">
 <div><h1 className="text-2xl font-bold text-[#19285f] sm:text-4xl">Transactions</h1><p className="mt-1 text-sm text-slate-600">Payments across branches · Philippine time</p></div>
 <button className={control} disabled={enabled===null||pending} onClick={toggle}>{enabled===null?'Checking mode...':enabled?'Disable GCash simulator':'Enable GCash simulator'}</button></header>
 <form className="grid gap-2 sm:grid-cols-2 lg:grid-cols-5" onSubmit={e=>{e.preventDefault();setQuery({...filters})}}>
 <input className={control} aria-label="Search transactions" placeholder="Order, reference or name" value={filters.p_search} onChange={e=>setFilters({...filters,p_search:e.target.value})}/>
 <select className={control} aria-label="Branch" value={filters.p_branch} onChange={e=>setFilters({...filters,p_branch:e.target.value})}><option value="">All branches</option>{branches.map(b=><option key={b}>{b}</option>)}</select>
 <select className={control} aria-label="Payment status" value={filters.p_status} onChange={e=>setFilters({...filters,p_status:e.target.value})}><option value="">All payments</option>{['successful','pending','failed','expired'].map(s=><option key={s}>{s}</option>)}</select>
 <input className={control} aria-label="Transaction date" type="date" value={filters.p_day} onChange={e=>setFilters({...filters,p_day:e.target.value})}/>
 <div className="flex gap-2"><button className="min-h-11 flex-1 rounded-lg bg-blue-600 px-3 text-white">Apply</button><button type="button" className={control} onClick={()=>{setFilters(empty);setQuery({...empty})}}>Reset</button></div>
 </form>
 {notice?<p role="status">{notice}</p>:<div className="grid gap-3">{rows.slice(0,25).map(r=>
 <article key={r.id} className="grid gap-3 rounded-xl border border-slate-200 bg-white p-4 text-sm shadow-sm md:grid-cols-3">
 <div className="min-w-0"><strong>{r.code||'Checkout'}</strong><p>{r.customer} · {r.branch}</p><p className="break-all text-xs text-slate-500">{r.reference}</p></div>
 <div><strong className="capitalize">{r.service?.replaceAll('_',' ')} · {r.stage?.replaceAll('_',' ')||'Awaiting order'}</strong><p>{date.format(new Date(r.stamp))}</p><p className="capitalize">{r.method.replaceAll('_',' ')} · {r.kind} · {r.payment}</p></div>
 <div className="md:text-right"><strong className="text-base">{currency.format(r.amount)}</strong><p>Total {currency.format(r.total)} · Paid {currency.format(r.paid)}</p><p>Balance {currency.format(Math.max(0,r.total-r.paid))}</p></div>
 </article>)}</div>}
 <footer className="flex items-center justify-between"><button className={control} disabled={!query.p_page} onClick={()=>setQuery({...query,p_page:query.p_page-1})}>Previous</button>Page {query.p_page+1}<button className={control} disabled={rows.length<=25} onClick={()=>setQuery({...query,p_page:query.p_page+1})}>Next</button></footer>
 </main>
}
