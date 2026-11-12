import type { ManualLockedReview } from '../../lib/staff/manual-contract'

export function ManualLockedConfigurationReview({review}:{review:ManualLockedReview|null}) {
  if(!review)return <p role="status" className="rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">Locked configuration review is unavailable. The saved selections could not be verified from the protected quote.</p>
  const c=review.configuration
  const rows:[string,string][]=[['Service',c.serviceCode.replaceAll('_',' ')],['Quantity',String(c.quantity)]]
  if(c.serviceCode==='bw_print'||c.serviceCode==='colored_print'){
    rows.push(['Paper size',c.paperSize.toUpperCase()])
    if(c.serviceCode==='colored_print')rows.push(['Paper stock',c.paperStock?.replaceAll('_',' ')??'Standard Bond'])
    rows.push(['Finishing',c.finishingItems.length?c.finishingItems.map(item=>`${item.code.replaceAll('_',' ')} × ${item.quantity}${item.targetFileId&&item.targetPageNumber?` · file ${item.targetFileId}, page ${item.targetPageNumber}`:''}`).join('; '):'None'])
  }else if(c.serviceCode==='book_binding'){
    rows.push(['Paper size',c.paperSize.toUpperCase()],['Title lines',String(c.titleLines)],['Names',String(c.names)])
  }else{
    rows.push(['Photo option',c.optionName],['Mode',c.mode.replaceAll('_',' ')],['Material',c.material],['Add-ons',c.addOns.length?c.addOns.map(a=>a.replaceAll('_',' ')).join(', '):'None'])
    if(c.nameToDisplay)rows.push(['Name to display',c.nameToDisplay])
  }
  return <section aria-label="Verified locked configuration" className="rounded-xl border border-slate-200 p-5"><h2 className="text-xl font-bold text-[#19285f]">Saved configuration</h2><dl className="mt-4 grid gap-4 sm:grid-cols-2">{rows.map(([label,value])=><div key={label}><dt className="text-sm text-slate-500">{label}</dt><dd className="break-words font-semibold">{value}</dd></div>)}</dl></section>
}
