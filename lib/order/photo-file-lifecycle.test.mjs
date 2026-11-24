import test from 'node:test'
import assert from 'node:assert/strict'
import { parseRegisteredCustomerUploadContext } from './registered-customer-upload-context.ts'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { isUnifiedDocumentService } from './unified-order-state.ts'

const id='00000000-0000-4000-8000-000000000101'
const retired={id:'00000000-0000-4000-8000-000000000102',file_sequence:1,original_file_name:'A.png'}
const context={submission_id:id,branch_id:'00000000-0000-4000-8000-000000000103',service_code:'photo_print',branch_locked:true,maximum_files:1,maximum_file_size_bytes:100000,allowed_extensions:['png'],allowed_mime_types:['image/png'],file_count:0,can_upload_more:true,next_file_sequence:2,next_storage_object_name:`registered/00000000-0000-4000-8000-000000000104/${id}/2`,files:[],pending_removals:[retired],photo_lifecycle_version:1}
test('Photo replacement has a distinct generation while retired evidence remains',()=>{
 const parsed=parseRegisteredCustomerUploadContext(context,id)
 assert.equal(parsed?.next_file_sequence,2)
 assert.equal(parsed?.pending_removals[0].id,retired.id)
 assert.equal(parsed?.maximum_files,1)
})
test('legacy and non-Photo contracts cannot opt into replacement generation rules',()=>{
 const {photo_lifecycle_version,...legacy}=context
 assert.equal(photo_lifecycle_version,1)
 assert.equal(parseRegisteredCustomerUploadContext(legacy,id),null)
 assert.equal(parseRegisteredCustomerUploadContext({...context,service_code:'bw_print'},id),null)
 assert.equal(parseRegisteredCustomerUploadContext({...context,photo_lifecycle_version:2},id),null)
})
test('retired generation or malformed active limit cannot authorize another Photo slot',()=>{
 assert.equal(parseRegisteredCustomerUploadContext({...context,next_file_sequence:1,next_storage_object_name:context.next_storage_object_name.replace(/2$/,'1')},id),null)
 assert.equal(parseRegisteredCustomerUploadContext({...context,maximum_files:2},id),null)
})

// Exercise the actual uploader callback without a browser or a second implementation.
const uploaderSource=readFileSync(new URL('../../app/order/draft/[submissionId]/registered-customer-file-upload.tsx',import.meta.url),'utf8')
const uploaderAst=ts.createSourceFile('uploader.tsx',uploaderSource,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX)
let validationCallback
function visit(node){
 if(ts.isVariableDeclaration(node)&&node.name.getText(uploaderAst)==='validateRegisteredFile') validationCallback=node.initializer.arguments[0].getText(uploaderAst)
 ts.forEachChild(node,visit)
}
visit(uploaderAst)
for(const [photoLifecycle,unified] of [[true,true],[true,false],[false,true]]){
 test(`validation completion uses one refresh owner: Photo=${photoLifecycle}, unified=${unified}`,async()=>{
  const calls=[];let resolveValidation
  const validation=new Promise(resolve=>{resolveValidation=resolve})
  const environment={photoLifecycle,unified,context:{submission_id:id,service_code:photoLifecycle?'photo_print':'bw_print',files:[]},
   isUnifiedDocumentService,startDocumentAnalysisAfterValidationRef:{current:async()=>{calls.push(['dispatch'])}},
   validationAttemptsRef:{current:new Set()},operationInFlightRef:{current:true},
   clearInput(){},setErrorMessage(){},setStatusMessage(){},setOperationState(value){calls.push(['state',value])},
   isTarpaulinDirectImageFile:()=>false,showError(){},setReconciledTarpaulinImageIds(){},
   requestRegisteredCustomerFileValidation:()=>validation,
   notifyPhotoFileChange:event=>calls.push(['changed',event.submissionId,event.phase]),
   router:{refresh:()=>calls.push(['refresh'])}}
  const code=ts.transpileModule(`const callback=${validationCallback}; callback`,{compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText
  const callback=vm.runInNewContext(code,environment)
  const pending=callback(retired.id)
  assert.equal(calls.some(call=>['changed','refresh'].includes(call[0])),false,'no refresh while validation is unresolved')
  resolveValidation({status:'valid'});await pending
  assert.deepEqual(calls.filter(call=>['changed','refresh'].includes(call[0])),photoLifecycle&&unified?[['changed',id,'changed']]:[['refresh']])
  assert.equal(calls.filter(call=>call[0]==='dispatch').length,!photoLifecycle&&unified?1:0)
  if(!photoLifecycle&&unified)assert.ok(calls.findIndex(call=>call[0]==='dispatch')<calls.findIndex(call=>call[0]==='refresh'),'dispatch precedes refresh')
  assert.equal(environment.operationInFlightRef.current,false)
 })
}
