import { bulkEligible } from '../../lib/payments/mr08-financial-state'
export function BulkOrderBadge({eligible,type,service,quantity}: {eligible?: boolean;type?:string;service?:string;quantity?:number}) {
 if (!(eligible ?? bulkEligible(type ?? '',service ?? '',quantity ?? 0))) return null
 return <span className="inline-flex rounded-full bg-indigo-100 px-3 py-1 text-xs font-bold tracking-wide text-indigo-950 ring-1 ring-inset ring-indigo-300">BULK ORDER</span>
}
