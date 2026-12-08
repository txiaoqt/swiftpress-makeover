'use client'
import type { PhotoAddOnCode } from '../../lib/order/registered-customer-photo-print'
import { useConfigurationSave } from '../order/configuration-save-state'
import { bookSelection, printSelection, configurationSelectionKey } from '../../lib/order/configuration-save'
import { manualSavedSelection, manualSelectionScope } from '../../lib/staff/manual-configuration-selection'
import { unifiedPhotoSelectionKey } from '../../lib/order/unified-order-state'
import type { UnifiedPreferences } from '../../lib/order/unified-order-state'
import { useRef,useState } from 'react'
import { OrderProcessingStatus } from '../order/order-processing-status'
import { FinishingSelection } from '../order/finishing-selection'
import { isPhysicalFinishing } from '../../lib/order/finishing-semantics'
import { isValidColoredStockSize,type ColoredPaperStock,type ColoredPaperSize } from '../../lib/order/registered-customer-colored-print'
import type { ManualConfiguration,ManualDocumentPage,ManualCost } from '../../lib/staff/manual-contract'
import { saveManualConfigurationAction, readManualConfigurationAction, readManualCostAction } from '../../app/staff/orders/create-manual/operational-actions'

const control='mt-2 block min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal text-[#111C3C] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]'
export function ManualConfigurationForm({configuration:c,pages,initialPreferences={},onStage,onSaved,onPendingChange,onDirty,hasSavedConfiguration=false,quoteCurrent=false}:{hasSavedConfiguration?:boolean;quoteCurrent?:boolean;configuration:ManualConfiguration;pages:ManualDocumentPage[];initialPreferences?:UnifiedPreferences;onStage?:(preferences:UnifiedPreferences)=>void;onSaved:(cost:ManualCost)=>void|Promise<void>;onBack:()=>void;onPendingChange:(pending:boolean)=>void;onDirty:()=>void}) {
  const photo=c.service_code==='photo_print'?c:null,print=c.service_code==='bw_print'||c.service_code==='colored_print'?c:null,book=c.service_code==='book_binding'?c:null
  const [paper,setPaper]=useState(initialPreferences.paperSize??('paper_size'in c?c.paper_size??'':'')),[stock,setStock]=useState(initialPreferences.paperStock!==undefined?initialPreferences.paperStock??'':(c.service_code==='colored_print'?c.paper_stock??'':'')),[quantity,setQuantity]=useState(initialPreferences.copies!==undefined?(initialPreferences.copies===''?NaN:Number(initialPreferences.copies)):c.quantity)
  const [finishing,setFinishing]=useState(print?.finishing_items[0]?.finishing_code??'none'),[finishingQuantity,setFinishingQuantity]=useState(String(print?.finishing_items.find(x=>x.finishing_code==='folder'||isPhysicalFinishing(x.finishing_code))?.quantity??1))
  const [lamination,setLamination]=useState<Record<string,number>>(()=>Object.fromEntries((print?.finishing_items??[]).filter(x=>x.finishing_code==='lamination').map(x=>[`${x.target_file_id}:${x.target_page_number}`,x.quantity])))
  const [titleLines,setTitleLines]=useState(initialPreferences.titleLines!==undefined?(initialPreferences.titleLines===''?NaN:Number(initialPreferences.titleLines)):book?.book_title_line_count??0),[names,setNames]=useState(initialPreferences.names!==undefined?(initialPreferences.names===''?NaN:Number(initialPreferences.names)):book?.book_name_count??0)
  const initialPhoto=photo?.options.find(x=>x.code===photo.selected_option_code)
  const [option,setOption]=useState(initialPhoto?.code??''),[material,setMaterial]=useState(photo?.selected_material??'matte'),[addOns,setAddOns]=useState<string[]>(photo?.selected_add_ons??[]),[name,setName]=useState(photo?.name_to_display??'')
  const [busy,setBusy]=useState(false),[message,setMessage]=useState('');const inFlight=useRef(false)
  const selection = book ? bookSelection(paper || null, quantity, titleLines, names)
    : print ? printSelection(paper || null, c.service_code === 'colored_print' ? stock || null : null, quantity, finishing, finishingQuantity, lamination)
      : unifiedPhotoSelectionKey({ submissionId: c.submission_id, fileId: photo?.file?.id ?? null,
        mode: photo?.options.find(item => item.code === option)?.category ?? 'package', optionCode: option,
        material: photo?.options.find(item => item.code === option)?.category === 'package' ? null : material,
        quantity, addOns: photo?.options.find(item => item.code === option)?.category === 'package' ? addOns as PhotoAddOnCode[] : [], nameToDisplay: name })
  const saveState = useConfigurationSave(manualSelectionScope(c, pages), selection, manualSavedSelection(c), {
    initiallySaved: hasSavedConfiguration, confirmedCurrent: quoteCurrent, invalidate: quoteCurrent ? onDirty : undefined, reconcile: !busy && !quoteCurrent ? () => { void restoreQuote() } : undefined,
  })
  async function restoreQuote() {
    if (inFlight.current) return
    inFlight.current = true; setBusy(true); onPendingChange(true)
    try {
      const [configuration, cost] = await Promise.all([readManualConfigurationAction(c.submission_id), readManualCostAction(c.submission_id)])
      if (!configuration.ok || !cost.ok || manualSelectionScope(configuration.value.configuration, configuration.value.pages) !== manualSelectionScope(c, pages) || configurationSelectionKey(manualSavedSelection(configuration.value.configuration)) !== saveState.key) {
        throw new Error('The saved configuration needs to be checked again. Save your preferences to refresh the cost.')
      }
      await onSaved(cost.value)
    } catch (error) {
      saveState.requireSave()
      setMessage(error instanceof Error ? error.message : 'The current cost could not be verified. Please save again.')
    } finally { inFlight.current = false; setBusy(false); onPendingChange(false) }
  }
  // Keep edits local and invalidate the quote until Save is explicitly submitted.
  function dirty(){onDirty();setMessage('')}
  const selectedPhoto=photo?.options.find(x=>x.code===option)
  async function save(event:React.FormEvent<HTMLFormElement>){
    event.preventDefault();if(inFlight.current||!saveState.needsSave)return
    if(!photo&&!['short','a4','long',...(c.service_code==='colored_print'?['a5']:[])].includes(paper)){setMessage('Choose a paper size.');return}
    if(!Number.isSafeInteger(quantity)||quantity<1||quantity>2147483647){setMessage('Quantity must be a positive whole number.');return}
    if(c.service_code==='colored_print'&&!isValidColoredStockSize((stock||null)as ColoredPaperStock|null,paper as ColoredPaperSize)){setMessage('Choose a valid stock and paper-size combination.');return}
    const input:Record<string,unknown>={quantity}
    if(print){Object.assign(input,{paper_size:paper,paper_stock:stock||null,finishing_code:finishing,folder_quantity:finishing==='folder'||isPhysicalFinishing(finishing)?Number(finishingQuantity):null,lamination_targets:finishing==='lamination'?Object.entries(lamination).map(([key,n])=>{const [file_id,page_number]=key.split(':');return {file_id,page_number:Number(page_number),quantity:n}}):[]})}
    if(book)Object.assign(input,{paper_size:paper,book_title_line_count:titleLines,book_name_count:names})
    if(photo){if(!selectedPhoto){setMessage('Choose a current Photo option.');return}Object.assign(input,{mode:selectedPhoto.category,option_code:option,material:selectedPhoto.category==='package'?null:material,add_ons:selectedPhoto.category==='package'?addOns:[],name_to_display:selectedPhoto.category==='package'&&addOns.includes('with_name')?name:null})}
    inFlight.current=true;onDirty();setBusy(true);onPendingChange(true);setMessage('')
    try{const r=await saveManualConfigurationAction(c.submission_id,input);if(!r.ok)throw new Error(r.message);await onSaved(r.value);saveState.markSaved()}catch(e){setMessage(e instanceof Error?e.message:'Configuration could not be saved.')}finally{inFlight.current=false;setBusy(false);onPendingChange(false)}
  }
  return <form onSubmit={save} onChange={dirty} onClickCapture={event=>{if((event.target as HTMLElement).closest('button')?.type==='button')dirty()}} className="space-y-5 rounded-lg border border-[#d8def1] bg-[#edf0ff] p-5"><fieldset disabled={busy} className="grid gap-6 sm:grid-cols-2"><legend className="sr-only">Service preferences</legend>
    {!photo&&<fieldset><legend className="text-sm font-semibold">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{(['short','a4','long',...(c.service_code==='colored_print'?['a5'] as const:[])] as const).map(p=><button key={p} type="button" disabled={c.service_code==='colored_print'&&!isValidColoredStockSize((stock||null) as ColoredPaperStock|null,p)} aria-pressed={paper===p} onClick={()=>{setPaper(p);onStage?.({paperSize:p,...(c.service_code==='colored_print'?{paperStock:(stock||null) as ColoredPaperStock|null}:{})})}} className={'min-h-11 rounded-lg border px-3 font-semibold focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-40 '+(paper===p?'border-[#315fdc] bg-[#315fdc] text-white':'border-slate-300 bg-white text-slate-700')}>{p==='a4'||p==='a5'?p.toUpperCase():p==='short'?'Short':'Long'}</button>)}</div></fieldset>}
    <div><label htmlFor="manual-print-quantity" className="text-sm font-semibold">{photo?selectedPhoto?.category==='package'?'Sets':'Pieces':'Copies'}</label><div className="mt-3 flex max-w-56"><button type="button" disabled={!Number.isFinite(quantity)||quantity<=1} onClick={()=>{const next=Math.max(1,quantity-1);setQuantity(next);onStage?.({copies:String(next)})}} aria-label="Decrease copies" className="size-11 shrink-0 rounded-l-lg border border-slate-300 bg-white text-xl text-[#315fdc] disabled:opacity-40">&#8722;</button><input id="manual-print-quantity" type="number" min={1} max={2147483647} required value={Number.isFinite(quantity)?quantity:''} onChange={e=>{setQuantity(e.target.valueAsNumber);onStage?.({copies:e.target.value})}} className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center"/><button type="button" disabled={quantity>=2147483647} onClick={()=>{const next=Math.min(2147483647,Math.max(1,(Number.isFinite(quantity)?quantity:0)+1));setQuantity(next);onStage?.({copies:String(next)})}} aria-label="Increase copies" className="size-11 shrink-0 rounded-r-lg border border-slate-300 bg-white text-xl text-[#315fdc] disabled:opacity-40">+</button></div></div>
    {book&&<><label className="text-sm font-semibold">Title Lines on Cover<input type="number" min={0} max={32767} required value={Number.isFinite(titleLines)?titleLines:''} onChange={e=>{setTitleLines(e.target.valueAsNumber);onStage?.({titleLines:e.target.value})}} className={control}/></label><label className="text-sm font-semibold">Names on Cover<input type="number" min={0} max={32767} required value={Number.isFinite(names)?names:''} onChange={e=>{setNames(e.target.valueAsNumber);onStage?.({names:e.target.value})}} className={control}/></label></>}
    {c.service_code==='colored_print'&&<label className="text-sm font-semibold sm:col-span-2">Optional Paper<select value={stock} onChange={e=>{const next=e.target.value;setStock(next);const nextPaper=paper&&!isValidColoredStockSize((next||null) as ColoredPaperStock|null,paper as ColoredPaperSize)?'a4':paper;if(nextPaper!==paper)setPaper(nextPaper);onStage?.({paperStock:(next||null) as ColoredPaperStock|null,...(nextPaper?{paperSize:nextPaper as ColoredPaperSize}:{})})}} className={`order-select ${control}`}><option value="">Standard Bond</option><option value="c2s_glossy_120">C2S Glossy — 120 gsm</option><option value="c2s_glossy_150">C2S Glossy — 150 gsm</option><option value="c2s_matte_150">C2S Matte — 150 gsm</option></select></label>}
    {print&&<div className="sm:col-span-2"><FinishingSelection value={finishing} onChange={x=>setFinishing(x as typeof finishing)} availability={print.finishing_availability} quantity={finishingQuantity} onQuantityChange={setFinishingQuantity}/></div>}
    {photo&&<><label className="text-sm font-semibold">Photo option<select required value={option} onChange={e=>{setOption(e.target.value);setAddOns([])}} className={`order-select ${control}`}><option value="">Choose option</option>{photo.options.map(o=><option key={o.code} value={o.code}>{o.display_name}</option>)}</select></label>{selectedPhoto?.category==='loose_print'&&<label className="text-sm font-semibold">Photo paper<select value={material} onChange={e=>setMaterial(e.target.value as typeof material)} className={`order-select ${control}`}><option value="matte">Matte</option><option value="glossy">Glossy</option></select></label>}{selectedPhoto?.category==='package'&&<div className="space-y-3"><p className="text-sm">Matte Photo Paper and White Background follow this package’s protected configuration.</p>{Object.entries(selectedPhoto.configuration.add_ons).map(([code,v])=><label key={code} className="flex items-center gap-3 text-sm"><input type="checkbox" checked={addOns.includes(code)} onChange={()=>setAddOns(old=>old.includes(code)?old.filter(x=>x!==code):[...old.filter(x=>code==='formal_attire'?x!=='toga':code==='toga'?x!=='formal_attire':true),code])}/>{v?.display_name}</label>)}{addOns.includes('with_name')&&<label className="block text-sm font-semibold">Name to Display<input maxLength={120} required value={name} onChange={e=>setName(e.target.value)} className={control}/></label>}</div>}</>}
  </fieldset>
  {print&&finishing==='lamination'&&<fieldset disabled={busy} className="space-y-3 rounded-lg border p-4"><legend className="px-2 font-semibold">Printable pages for Lamination</legend>{pages.filter(p=>!p.is_blank).map(p=>{const key=`${p.file_id}:${p.page_number}`;return <label key={key} className="flex flex-wrap items-center gap-3 text-sm"><input type="checkbox" checked={Object.hasOwn(lamination,key)} onChange={e=>setLamination(old=>{const next={...old};if(e.target.checked)next[key]=1;else delete next[key];return next})}/>{print.files.find(f=>f.id===p.file_id)?.original_file_name} · page {p.page_number}{Object.hasOwn(lamination,key)&&<input aria-label={`Lamination copies for page ${p.page_number}`} type="number" min={1} max={Number.isFinite(quantity)?quantity:undefined} required value={Number.isFinite(lamination[key])?lamination[key]:''} onChange={e=>setLamination(old=>({...old,[key]:e.target.valueAsNumber}))} className="min-h-11 w-24 rounded-lg border px-3"/>}</label>})}</fieldset>}
  <button type="submit" disabled={busy||!saveState.needsSave} aria-busy={busy} className="ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10">{busy ? 'Saving…' : 'Save'}</button>{busy&&<OrderProcessingStatus label="Saving" />}{message&&<p role="alert" className="text-sm text-red-800">{message}</p>}
  </form>
}
