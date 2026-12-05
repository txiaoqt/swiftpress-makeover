import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import {isTarpaulinDirectImageFile} from './registered-customer-upload-context.ts'
import {isUnifiedDocumentService} from './unified-order-state.ts'
const source=readFileSync(new URL('../../app/order/draft/[submissionId]/registered-customer-file-upload.tsx',import.meta.url),'utf8')
const ast=ts.createSourceFile('uploader.tsx',source,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX)
let callbackSource
function visit(node){if(ts.isVariableDeclaration(node)&&node.name.getText(ast)==='validateRegisteredFile')callbackSource=node.initializer.arguments[0].getText(ast);ts.forEachChild(node,visit)}
visit(ast);assert.ok(callbackSource)
const submissionId='00000000-0000-4000-8000-000000000101',fileId='00000000-0000-4000-8000-000000000102'
for(const input of [{files:0,status:'valid',unified:true},{files:1,status:'valid',unified:true},{files:0,status:'invalid',unified:true},{files:0,status:'unavailable',unified:true},{files:1,status:'unavailable',unified:true},{files:0,status:'valid',unified:false},{files:0,throws:true,unified:true}])test('first verified artwork navigation preserves existing edits and unverified uploads '+JSON.stringify(input),async()=>{
 const calls=[];let complete,reject;const validation=new Promise((resolve,fail)=>{complete=resolve;reject=fail})
 const environment={photoLifecycle:false,unified:input.unified,context:{submission_id:submissionId,service_code:'tarpaulin_printing',files:input.files?[{id:fileId,extension:'jpg',mime_type:'image/jpeg',validation_status:'valid'}]:[]},
  isUnifiedDocumentService,isTarpaulinDirectImageFile,validationAttemptsRef:{current:new Set()},operationInFlightRef:{current:true},startDocumentAnalysisAfterValidationRef:{current:()=>assert.fail('Tarpaulin cannot dispatch document analysis')},
  clearInput(){},setErrorMessage(){},setStatusMessage:value=>calls.push(['status',value]),setOperationState:value=>calls.push(['state',value]),showError(){},setReconciledTarpaulinImageIds:update=>update(new Set()),
  requestRegisteredCustomerFileValidation:(submission,file)=>{assert.equal(submission,submissionId);assert.equal(file,fileId);calls.push(['validate']);return validation},
  notifyPhotoFileChange:()=>assert.fail('Tarpaulin cannot emit Photo events'),router:{refresh:()=>calls.push(['refresh'])},window:{location:{replace:path=>calls.push(['navigate',path])}}}
 const code=ts.transpileModule(`const callback=${callbackSource}; callback`,{compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText
 const callback=vm.runInNewContext(code,environment),pending=callback(fileId)
 assert.equal(calls.some(c=>['navigate','refresh'].includes(c[0])),false,'no navigation while validation is unresolved')
 if(input.throws){reject(new Error('Controlled unavailable response'));await pending}else{complete({status:input.status});await pending}
 const unavailable=input.status==='unavailable'||input.throws
 const navigate=input.unified&&input.files===0&&input.status==='valid'&&!input.throws
 assert.deepEqual(calls.filter(c=>['navigate','refresh'].includes(c[0])),unavailable?[]:navigate?[['navigate','/order/draft/'+submissionId]]:[['refresh']])
 assert.equal(calls.filter(c=>c[0]==='validate').length,1,'no mutation or validation replay')
 assert.equal(environment.operationInFlightRef.current,false)
 assert.equal(calls.filter(c=>c[0]==='status').at(-1)[1],'','completed validation cannot retain a progress label')
 assert.equal(calls.some(c=>c[0]==='state'&&c[1]==='halted'),!!unavailable)
})
