import type { ManualConfiguration } from '../../lib/staff/manual-contract'

/** Display persisted configuration only. No pricing, analysis or production calculation. */
export function ManualConfigurationReview({configuration:c}:{configuration:ManualConfiguration}){
  const rows:[string,string][]=[['Service',c.service_code.replaceAll('_',' ')],['Quantity',String(c.quantity)]]
  if('paper_size'in c)rows.push(['Paper size',c.paper_size?.toUpperCase()??'Not selected'])
  if(c.service_code==='colored_print')rows.push(['Paper stock',c.paper_stock?.replaceAll('_',' ')??'Standard Bond'])
  if(c.service_code==='book_binding')rows.push(['Title lines',String(c.book_title_line_count)],['Names',String(c.book_name_count)])
  if(c.service_code==='bw_print'||c.service_code==='colored_print')rows.push(['Finishing',c.finishing_items.length?c.finishing_items.map(x=>`${x.finishing_code.replaceAll('_',' ')} × ${x.quantity}`).join(', '):'None'])
  if(c.service_code==='photo_print'){
    rows.push(['Photo option',c.options.find(x=>x.code===c.selected_option_code)?.display_name??'Not selected'],['Material',c.selected_material??'Package configuration'],['Add-ons',c.selected_add_ons?.map(x=>x.replaceAll('_',' ')).join(', ')||'None'])
    if(c.name_to_display)rows.push(['Name to display',c.name_to_display])
  }
  return <section aria-labelledby="manual-review-heading" className="mb-5 rounded-xl border border-slate-200 p-5"><h2 id="manual-review-heading" className="text-xl font-bold text-[#19285f]">Review configuration</h2><dl className="mt-4 grid gap-4 sm:grid-cols-2">{rows.map(([label,value])=><div key={label}><dt className="text-sm text-slate-500">{label}</dt><dd className="break-words font-semibold">{value}</dd></div>)}</dl></section>
}
