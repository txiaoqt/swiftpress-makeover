'use client'
import { useState } from 'react'
import type { FinancialState } from '../../lib/payments/mr08-financial-state'
import { FinancialSummary } from './financial-summary'
import { FinancialActions } from './financial-actions'

export function StaffFinancialPanel({state}: {state:FinancialState}) {
 const [recorded,setRecorded]=useState<{source:FinancialState;value:FinancialState}|null>(null)
 // A new server projection supersedes the action response on navigation/refresh.
 const current=recorded?.source===state?recorded.value:state
 return <><FinancialSummary state={current} routineStaff/><FinancialActions state={current} role="branch_admin" onState={value=>setRecorded({source:state,value})}/></>
}
