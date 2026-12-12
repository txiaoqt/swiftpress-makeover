'use client'
import {PhotoPreferencesForm} from '../order/photo-preferences-form'
import type {PhotoConfiguration} from '../../lib/order/registered-customer-photo-print'
import type {ManualCost} from '../../lib/staff/manual-contract'
import {saveManualConfigurationAction} from '../../app/staff/orders/create-manual/operational-actions'
export function ManualPhotoPreferences({configuration,onSaved,onPendingChange,onDirty}:{configuration:PhotoConfiguration;onSaved:(cost:ManualCost|null)=>void|Promise<void>;onPendingChange:(pending:boolean)=>void;onDirty:()=>void}){
  return <PhotoPreferencesForm configuration={configuration} showPricing={false} onDirty={onDirty} onPendingChange={onPendingChange} onSaved={async()=>{}} saveAction={async(id,input)=>{
    const r=await saveManualConfigurationAction(id,{expectedRevision:input.expectedRevision,mode:input.mode,option_code:input.optionCode,material:input.material,quantity:input.quantity,add_ons:input.addOns,name_to_display:input.nameToDisplay})
    if(!r.ok)return {status:'error',message:r.message}
    await onSaved(r.value)
    return {status:'success',reviewPath:'/staff/orders/create-manual/'+id}
  }}/>
}
