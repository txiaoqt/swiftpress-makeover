'use client'
import type { UnifiedPreferences } from '../../lib/order/unified-order-state'
import { useEffect,useRef,useState } from 'react'
import { FinishingSelection } from '../order/finishing-selection'
import { isPhysicalFinishing } from '../../lib/order/finishing-semantics'
import { isValidColoredStockSize,type ColoredPaperStock,type ColoredPaperSize } from '../../lib/order/registered-customer-colored-print'
import type { ManualConfiguration,ManualDocumentPage,ManualCost } from '../../lib/staff/manual-contract'
import { saveManualConfigurationAction } from '../../app/staff/orders/create-manual/operational-actions'

const control='mt-2 block min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal text-[#111C3C] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]'
export function ManualConfigurationForm({configuration:c,pages,initialPreferences={},onSaved,onPendingChange,onDirty}:{configuration:ManualConfiguration;pages:ManualDocumentPage[];initialPreferences?:UnifiedPreferences;onSaved:(cost:ManualCost)=>void|Promise<void>;onBack:()=>void;onPendingChange:(pending:boolean)=>void;onDirty:()=>void}) {
  const photo=c.service_code==='photo_print'?c:null,print=c.service_code==='bw_print'||c.service_code==='colored_print'?c:null,book=c.service_code==='book_binding'?c:null
  const [paper,setPaper]=useState(initialPreferences.paperSize??('paper_size'in c?c.paper_size??'':'')),[stock,setStock]=useState(initialPreferences.paperStock??(c.service_code==='colored_print'?c.paper_stock??'':'')),[quantity,setQuantity]=useState(initialPreferences.copies!==undefined?Number(initialPreferences.copies):c.quantity)
  const [finishing,setFinishing]=useState(print?.finishing_items[0]?.finishing_code??'none'),[finishingQuantity,setFinishingQuantity]=useState(String(print?.finishing_items.find(x=>x.finishing_code==='folder'||isPhysicalFinishing(x.finishing_code))?.quantity??1))
  const [lamination,setLamination]=useState<Record<string,number>>(()=>Object.fromEntries((print?.finishing_items??[]).filter(x=>x.finishing_code==='lamination').map(x=>[`${x.target_file_id}:${x.target_page_number}`,x.quantity])))
  const [titleLines,setTitleLines]=useState(initialPreferences.titleLines!==undefined?Number(initialPreferences.titleLines):book?.book_title_line_count??0),[names,setNames]=useState(initialPreferences.names!==undefined?Number(initialPreferences.names):book?.book_name_count??0)
  const initialPhoto=photo?.options.find(x=>x.code===photo.selected_option_code)
  const [option,setOption]=useState(initialPhoto?.code??''),[material,setMaterial]=useState(photo?.selected_material??'matte'),[addOns,setAddOns]=useState<string[]>(photo?.selected_add_ons??[]),[name,setName]=useState(photo?.name_to_display??'')
  const [busy,setBusy]=useState(false),[message,setMessage]=useState('');const inFlight=useRef(false)
  const formRef=useRef<HTMLFormElement|null>(null)
  const updateTimer=useRef<ReturnType<typeof setTimeout>|null>(null)
  useEffect(()=>()=>{if(updateTimer.current!==null)clearTimeout(updateTimer.current)},[])
  function dirty(){
    onDirty()
    if(updateTimer.current!==null)clearTimeout(updateTimer.current)
    // One quiet-period recalculation per valid edit, never a per-keystroke RPC.
    updateTimer.current=setTimeout(()=>{
      updateTimer.current=null
      const form=formRef.current
      if(!inFlight.current&&form?.checkValidity())form.requestSubmit()
    },1500)
  }
  useEffect(()=>{
    if(Object.keys(initialPreferences).length===0)return
    const timer=setTimeout(()=>{if(!inFlight.current&&formRef.current?.checkValidity())formRef.current.requestSubmit()},1500)
    return()=>clearTimeout(timer)
    // Initial staged values are consumed once; later edits use the existing quiet-period path.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  },[])
  const selectedPhoto=photo?.options.find(x=>x.code===option)
  async function save(event:React.FormEvent<HTMLFormElement>){
    event.preventDefault();if(inFlight.current)return
    if(!Number.isSafeInteger(quantity)||quantity<1){setMessage('Quantity must be a positive whole number.');return}
    if(c.service_code==='colored_print'&&!isValidColoredStockSize((stock||null)as ColoredPaperStock|null,paper as ColoredPaperSize)){setMessage('Choose a valid stock and paper-size combination.');return}
    const input:Record<string,unknown>={quantity}
    if(print){Object.assign(input,{paper_size:paper,paper_stock:stock||null,finishing_code:finishing,folder_quantity:finishing==='folder'||isPhysicalFinishing(finishing)?Number(finishingQuantity):null,lamination_targets:finishing==='lamination'?Object.entries(lamination).map(([key,n])=>{const [file_id,page_number]=key.split(':');return {file_id,page_number:Number(page_number),quantity:n}}):[]})}
    if(book)Object.assign(input,{paper_size:paper,book_title_line_count:titleLines,book_name_count:names})
    if(photo){if(!selectedPhoto){setMessage('Choose a current Photo option.');return}Object.assign(input,{mode:selectedPhoto.category,option_code:option,material:selectedPhoto.category==='package'?null:material,add_ons:selectedPhoto.category==='package'?addOns:[],name_to_display:selectedPhoto.category==='package'&&addOns.includes('with_name')?name:null})}
    inFlight.current=true;setBusy(true);onPendingChange(true);setMessage('')
    try{const r=await saveManualConfigurationAction(c.submission_id,input);if(!r.ok)throw new Error(r.message);await onSaved(r.value)}catch(e){setMessage(e instanceof Error?e.message:'Configuration could not be saved.')}finally{inFlight.current=false;setBusy(false);onPendingChange(false)}
  }
  return <form ref={formRef} onSubmit={save} onChange={dirty} onClickCapture={event=>{if((event.target as HTMLElement).closest('button')?.type==='button')dirty()}} className="space-y-5 rounded-lg border border-[#d8def1] bg-[#edf0ff] p-5"><div><h2 className="text-xl font-bold text-[#111C3C]">Service preferences</h2><p className="mt-1 text-sm text-[#767F90]">Configure printing options and update the itemized cost below. The cost updates automatically after valid edits; review the quote before proceeding to payment. Physical production begins only after confirmed payment in the Standard Queue.</p></div><fieldset disabled={busy} className="grid gap-5 sm:grid-cols-2"><legend className="sr-only">Service preferences</legend>
    {!photo&&<label className="text-sm font-semibold">Paper size<select required value={paper} onChange={e=>setPaper(e.target.value as typeof paper)} className={control}><option value="">Choose size</option>{['short','a4','long',...(c.service_code==='colored_print'?['a5']:[])].map(p=><option key={p} value={p}>{p.toUpperCase()}</option>)}</select></label>}
    {c.service_code==='colored_print'&&<label className="text-sm font-semibold">Paper stock<select value={stock} onChange={e=>setStock(e.target.value)} className={control}><option value="">Standard Bond</option><option value="c2s_glossy_120">C2S Glossy — 120 gsm</option><option value="c2s_glossy_150">C2S Glossy — 150 gsm</option><option value="c2s_matte_150">C2S Matte — 150 gsm</option></select></label>}
    <label className="text-sm font-semibold">{photo?selectedPhoto?.category==='package'?'Sets':'Pieces':'Copies'}<input type="number" min={1} max={2147483647} required value={Number.isFinite(quantity)?quantity:''} onChange={e=>setQuantity(e.target.valueAsNumber)} className={control}/></label>
    {book&&<><label className="text-sm font-semibold">Book title line count<input type="number" min={0} max={32767} required value={Number.isFinite(titleLines)?titleLines:''} onChange={e=>setTitleLines(e.target.valueAsNumber)} className={control}/></label><label className="text-sm font-semibold">Book name count<input type="number" min={0} max={32767} required value={Number.isFinite(names)?names:''} onChange={e=>setNames(e.target.valueAsNumber)} className={control}/></label></>}
    {print&&<FinishingSelection value={finishing} onChange={x=>setFinishing(x as typeof finishing)} availability={print.finishing_availability} quantity={finishingQuantity} onQuantityChange={setFinishingQuantity}/>}
    {photo&&<><label className="text-sm font-semibold">Photo option<select required value={option} onChange={e=>{setOption(e.target.value);setAddOns([])}} className={control}><option value="">Choose option</option>{photo.options.map(o=><option key={o.code} value={o.code}>{o.display_name}</option>)}</select></label>{selectedPhoto?.category==='loose_print'&&<label className="text-sm font-semibold">Photo paper<select value={material} onChange={e=>setMaterial(e.target.value as typeof material)} className={control}><option value="matte">Matte</option><option value="glossy">Glossy</option></select></label>}{selectedPhoto?.category==='package'&&<div className="space-y-3"><p className="text-sm">Matte Photo Paper and White Background follow this package’s protected configuration.</p>{Object.entries(selectedPhoto.configuration.add_ons).map(([code,v])=><label key={code} className="flex items-center gap-3 text-sm"><input type="checkbox" checked={addOns.includes(code)} onChange={()=>setAddOns(old=>old.includes(code)?old.filter(x=>x!==code):[...old.filter(x=>code==='formal_attire'?x!=='toga':code==='toga'?x!=='formal_attire':true),code])}/>{v?.display_name}</label>)}{addOns.includes('with_name')&&<label className="block text-sm font-semibold">Name to Display<input maxLength={120} required value={name} onChange={e=>setName(e.target.value)} className={control}/></label>}</div>}</>}
  </fieldset>
  {print&&finishing==='lamination'&&<fieldset disabled={busy} className="space-y-3 rounded-lg border p-4"><legend className="px-2 font-semibold">Printable pages for Lamination</legend>{pages.filter(p=>!p.is_blank).map(p=>{const key=`${p.file_id}:${p.page_number}`;return <label key={key} className="flex flex-wrap items-center gap-3 text-sm"><input type="checkbox" checked={Object.hasOwn(lamination,key)} onChange={e=>setLamination(old=>{const next={...old};if(e.target.checked)next[key]=1;else delete next[key];return next})}/>{print.files.find(f=>f.id===p.file_id)?.original_file_name} · page {p.page_number}{Object.hasOwn(lamination,key)&&<input aria-label={`Lamination copies for page ${p.page_number}`} type="number" min={1} max={Number.isFinite(quantity)?quantity:undefined} required value={Number.isFinite(lamination[key])?lamination[key]:''} onChange={e=>setLamination(old=>({...old,[key]:e.target.valueAsNumber}))} className="min-h-11 w-24 rounded-lg border px-3"/>}</label>})}</fieldset>}
  <div className="flex flex-wrap gap-3"><button disabled={busy} className="min-h-11 rounded-lg bg-blue-700 px-5 font-semibold text-white focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50">{busy?'Updating cost…':'Update Itemized Cost'}</button></div><p role="status" className="text-sm text-red-800">{message}</p>
  </form>
}
